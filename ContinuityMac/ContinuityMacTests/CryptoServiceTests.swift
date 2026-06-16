import Testing
import Foundation
import CryptoKit
@testable import ContinuityMac

// MARK: - Mock Secure Storage
@MainActor
private final class MockSecureStorage: SecureStorage {
    private var storage = [String: Any]()
    
    func saveString(_ value: String, forKey key: String) throws {
        storage[key] = value
    }
    
    func getString(forKey key: String) throws -> String? {
        return storage[key] as? String
    }
    
    func saveData(_ data: Data, forKey key: String) throws {
        storage[key] = data
    }
    
    func getData(forKey key: String) throws -> Data? {
        return storage[key] as? Data
    }
    
    func delete(forKey key: String) throws {
        storage.removeValue(forKey: key)
    }
}

// MARK: - Test Suite
@Suite("CryptoService Tests")
@MainActor
struct CryptoServiceTests {
    private let mockStorage: MockSecureStorage
    
    init() {
        let storage = MockSecureStorage()
        self.mockStorage = storage
        
        DependencyContainer.shared.register(SecureStorage.self) {
            storage
        }
        DependencyContainer.shared.register(CryptoService.self) {
            CryptoServiceImpl()
        }
        DependencyContainer.shared.clearCache()
    }
    
    @Test("Generates and persists Ed25519 long-term identity keys")
    func testGetOrCreateLongTermPublicKey() async throws {
        let service = DependencyContainer.shared.resolve(CryptoService.self)
        
        let pubKeyBase64 = try service.getOrCreateLongTermPublicKey()
        #expect(!pubKeyBase64.isEmpty)
        
        // Verify key was saved to storage
        let savedKeyData = try mockStorage.getData(forKey: "com.ecosystem.ContinuityMac.identityPrivateKey")
        #expect(savedKeyData != nil)
        
        // Subsequent calls should return the same public key
        let secondPubKeyBase64 = try service.getOrCreateLongTermPublicKey()
        #expect(pubKeyBase64 == secondPubKeyBase64)
    }
    
    @Test("Signs and verifies challenge data")
    func testSignAndVerifyChallenge() async throws {
        let service = DependencyContainer.shared.resolve(CryptoService.self)
        
        let pubKey = try service.getOrCreateLongTermPublicKey()
        let challenge = "SecureRandomChallengeBytes".data(using: .utf8)!
        
        let signature = try service.signChallenge(challenge)
        #expect(!signature.isEmpty)
        
        // Verify locally using the service method
        let isValid = service.verifyEd25519Signature(
            on: challenge,
            signatureBase64: signature,
            publicKeyEd25519Base64: pubKey
        )
        #expect(isValid)
        
        // Verify using invalid key fails
        let anotherKeyPair = Curve25519.Signing.PrivateKey()
        let invalidKey = anotherKeyPair.publicKey.rawRepresentation.base64EncodedString()
        let isInvalidValid = service.verifyEd25519Signature(
            on: challenge,
            signatureBase64: signature,
            publicKeyEd25519Base64: invalidKey
        )
        #expect(!isInvalidValid)
    }
    
    @Test("X25519 ephemeral key generation and ECDH session agreement")
    func testEphemeralKeyAgreementAndHkdf() async throws {
        let service = DependencyContainer.shared.resolve(CryptoService.self)
        
        // 1. Generate local ephemeral public key
        let localPubKeyBase64 = try service.generateEphemeralKeyPair()
        #expect(!localPubKeyBase64.isEmpty)
        
        // 2. Generate a mock peer ephemeral key pair
        let peerPrivateKey = Curve25519.KeyAgreement.PrivateKey()
        let peerPubKeyBase64 = peerPrivateKey.publicKey.rawRepresentation.base64EncodedString()
        
        // 3. Perform agreement on local service
        let localSessionKeys = try service.agreeSessionKey(peerEphemeralPublicKeyBase64: peerPubKeyBase64)
        #expect(localSessionKeys.sessionKeyData.count == 32)
        
        // 4. Perform agreement on peer side (manual verification)
        let localPubKeyData = Data(base64Encoded: localPubKeyBase64)!
        let localPubKey = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: localPubKeyData)
        let peerSharedSecret = try peerPrivateKey.sharedSecretFromKeyAgreement(with: localPubKey)
        let peerSessionKey = peerSharedSecret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data(),
            sharedInfo: Data(),
            outputByteCount: 32
        )
        let peerSessionKeyData = peerSessionKey.withUnsafeBytes { Data($0) }
        
        // Both session keys must be identical
        #expect(localSessionKeys.sessionKeyData == peerSessionKeyData)
    }
    
    @Test("HMAC-SHA256 proof calculation")
    func testHmacProofCalculation() async throws {
        let service = DependencyContainer.shared.resolve(CryptoService.self)
        
        let sessionKeyData = Data(repeating: 0x42, count: 32)
        let sessionKeys = SessionKeys(sessionKeyData: sessionKeyData)
        let challenge = Data(repeating: 0x99, count: 16)
        
        let proof = try service.calculateHmacProof(for: challenge, using: sessionKeys)
        #expect(!proof.isEmpty)
        
        // Manual verification of HMAC
        let key = SymmetricKey(data: sessionKeyData)
        let expectedHmac = HMAC<SHA256>.authenticationCode(for: challenge, using: key)
        let expectedProof = Data(expectedHmac).base64EncodedString()
        
        #expect(proof == expectedProof)
    }
    
    @Test("Generates 16-byte random challenge")
    func testRandomChallenge() async throws {
        let service = DependencyContainer.shared.resolve(CryptoService.self)
        
        let first = service.generateRandomChallenge()
        let second = service.generateRandomChallenge()
        
        #expect(first.count == 16)
        #expect(second.count == 16)
        #expect(first != second) // extremely high probability of being different
    }
}
