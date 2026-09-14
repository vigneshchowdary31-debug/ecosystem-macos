import Testing
import Foundation
import CryptoKit
@testable import ContinuityMac

// MARK: - Mock Secure Storage
private final class MockSecureStorage: SecureStorage, @unchecked Sendable {
    private var storage = [String: Any]()
    private let lock = NSLock()
    
    func saveString(_ value: String, forKey key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[key] = value
    }
    
    func getString(forKey key: String) throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return storage[key] as? String
    }
    
    func saveData(_ data: Data, forKey key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[key] = data
    }
    
    func getData(forKey key: String) throws -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return storage[key] as? Data
    }
    
    func delete(forKey key: String) throws {
        lock.lock()
        defer { lock.unlock() }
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
        
        let rawKey = try service.getOrCreateLongTermPublicKeyRaw()
        #expect(rawKey.count == 32)
        
        // Verify key was saved to storage
        let savedKeyData = try mockStorage.getData(forKey: "com.ecosystem.ContinuityMac.identityPrivateKey")
        #expect(savedKeyData != nil)
        
        // Subsequent calls should return identical public key
        let secondPubKeyBase64 = try service.getOrCreateLongTermPublicKey()
        #expect(pubKeyBase64 == secondPubKeyBase64)
    }
    
    @Test("Signs and verifies signature data using Ed25519")
    func testSignAndVerify() async throws {
        let service = DependencyContainer.shared.resolve(CryptoService.self)
        
        let rawKey = try service.getOrCreateLongTermPublicKeyRaw()
        let testData = "ProtocolV2TranscriptDataToSign".data(using: .utf8)!
        
        let signature = try service.sign(data: testData)
        #expect(signature.count == 64)
        
        let isValid = service.verify(signature: signature, for: testData, publicKey: rawKey)
        #expect(isValid)
        
        // Verify using wrong key fails
        let invalidKey = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation
        let isInvalidValid = service.verify(signature: signature, for: testData, publicKey: invalidKey)
        #expect(!isInvalidValid)
    }
    
    @Test("X25519 ephemeral key generation and ECDH session agreement")
    func testEphemeralKeyAgreementAndHkdf() async throws {
        let service = DependencyContainer.shared.resolve(CryptoService.self)
        
        // 1. Generate local ephemeral keypair
        let localKeyPair = try service.generateEphemeralKeyPair()
        #expect(localKeyPair.publicKey.count == 32)
        
        // 2. Generate peer (Android) ephemeral keypair
        let peerPrivateKey = Curve25519.KeyAgreement.PrivateKey()
        let peerPublicKeyData = peerPrivateKey.publicKey.rawRepresentation
        
        let hkdfInfo = "connectflow-v2-pairing-session-key".data(using: .utf8)!
        
        // 3. Local agreement
        let localSessionKey = try service.agreeSessionKey(
            privateKey: localKeyPair.privateKey,
            peerPublicKey: peerPublicKeyData,
            hkdfInfo: hkdfInfo
        )
        let localSessionKeyBytes = localSessionKey.withUnsafeBytes { Data($0) }
        #expect(localSessionKeyBytes.count == 32)
        
        // 4. Peer agreement
        let peerSharedSecret = try peerPrivateKey.sharedSecretFromKeyAgreement(
            with: Curve25519.KeyAgreement.PublicKey(rawRepresentation: localKeyPair.publicKey)
        )
        let peerSessionKey = peerSharedSecret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data(),
            sharedInfo: hkdfInfo,
            outputByteCount: 32
        )
        let peerSessionKeyBytes = peerSessionKey.withUnsafeBytes { Data($0) }
        
        #expect(localSessionKeyBytes == peerSessionKeyBytes)
    }
    
    @Test("HMAC-SHA256 calculation and constant time comparison")
    func testHmacCalculationAndConstantTimeEquals() async throws {
        let service = DependencyContainer.shared.resolve(CryptoService.self)
        
        let keyData = Data(repeating: 0x42, count: 32)
        let key = SymmetricKey(data: keyData)
        let inputData = "AuthInputData".data(using: .utf8)!
        
        let hmac = service.hmacSha256(key: key, data: inputData)
        #expect(hmac.count == 32)
        
        // Verify with CryptoKit directly
        let expectedCode = HMAC<SHA256>.authenticationCode(for: inputData, using: key)
        #expect(hmac == Data(expectedCode))
        
        #expect(service.constantTimeEquals(hmac, Data(expectedCode)))
        #expect(!service.constantTimeEquals(hmac, Data(repeating: 0x00, count: 32)))
    }
    
    @Test("Generates 32-byte random nonce")
    func testGenerateNonce() async throws {
        let service = DependencyContainer.shared.resolve(CryptoService.self)
        
        let first = service.generateNonce()
        let second = service.generateNonce()
        
        #expect(first.count == 32)
        #expect(second.count == 32)
        #expect(first != second)
    }
}
