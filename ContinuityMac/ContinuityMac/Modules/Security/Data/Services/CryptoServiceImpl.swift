import Foundation
import CryptoKit

/// Production implementation of CryptoService using CryptoKit and SecureStorage Keychain access.
@MainActor
public final class CryptoServiceImpl: CryptoService {
    @Inject private var secureStorage: SecureStorage
    
    private let longTermPrivateKeyTag = "com.ecosystem.ContinuityMac.identityPrivateKey"
    private var activeEphemeralPrivateKey: Curve25519.KeyAgreement.PrivateKey?
    public var activeSessionKey: SessionKeys?
    
    public init() {}
    
    public func getOrCreateLongTermPublicKey() throws -> String {
        if let rawData = try secureStorage.getData(forKey: longTermPrivateKeyTag) {
            let privateKey = try Curve25519.Signing.PrivateKey(rawRepresentation: rawData)
            return privateKey.publicKey.rawRepresentation.base64EncodedString()
        }
        
        // Key does not exist, generate and persist one
        let privateKey = Curve25519.Signing.PrivateKey()
        try secureStorage.saveData(privateKey.rawRepresentation, forKey: longTermPrivateKeyTag)
        return privateKey.publicKey.rawRepresentation.base64EncodedString()
    }
    
    public func signChallenge(_ challenge: Data) throws -> String {
        guard let rawData = try secureStorage.getData(forKey: longTermPrivateKeyTag) else {
            throw CryptoError.missingIdentityKey
        }
        let privateKey = try Curve25519.Signing.PrivateKey(rawRepresentation: rawData)
        let signature = try privateKey.signature(for: challenge)
        return signature.base64EncodedString()
    }
    
    public func verifyEd25519Signature(on challenge: Data, signatureBase64: String, publicKeyEd25519Base64: String) -> Bool {
        guard let publicKeyData = Data(base64Encoded: publicKeyEd25519Base64),
              let signatureData = Data(base64Encoded: signatureBase64) else {
            return false
        }
        
        do {
            let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: publicKeyData)
            return publicKey.isValidSignature(signatureData, for: challenge)
        } catch {
            return false
        }
    }
    
    public func generateEphemeralKeyPair() throws -> String {
        let privateKey = Curve25519.KeyAgreement.PrivateKey()
        self.activeEphemeralPrivateKey = privateKey
        return privateKey.publicKey.rawRepresentation.base64EncodedString()
    }
    
    public func agreeSessionKey(peerEphemeralPublicKeyBase64: String) throws -> SessionKeys {
        guard let peerKeyData = Data(base64Encoded: peerEphemeralPublicKeyBase64) else {
            throw CryptoError.invalidPublicKey
        }
        
        guard let localPrivateKey = self.activeEphemeralPrivateKey else {
            throw CryptoError.missingEphemeralKey
        }
        
        let peerPublicKey = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: peerKeyData)
        let sharedSecret = try localPrivateKey.sharedSecretFromKeyAgreement(with: peerPublicKey)
        
        // Derive session key using HKDF SHA256 as defined in specs
        let sessionKey = sharedSecret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data(),
            sharedInfo: Data(),
            outputByteCount: 32
        )
        
        // Clear activeEphemeralPrivateKey to prevent memory leaks of ephemeral key material
        self.activeEphemeralPrivateKey = nil
        
        let symmetricKeyData = sessionKey.withUnsafeBytes { Data($0) }
        return SessionKeys(sessionKeyData: symmetricKeyData)
    }
    
    public func calculateHmacProof(for challenge: Data, using sessionKey: SessionKeys) throws -> String {
        let key = SymmetricKey(data: sessionKey.sessionKeyData)
        let hmac = HMAC<SHA256>.authenticationCode(for: challenge, using: key)
        return Data(hmac).base64EncodedString()
    }
    
    public func generateRandomChallenge() -> Data {
        var bytes = [UInt8](repeating: 0, count: 16)
        let result = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard result == errSecSuccess else {
            // Fallback in case SecRandom fails
            return Data((0..<16).map { _ in UInt8.random(in: 0...255) })
        }
        return Data(bytes)
    }
}

// MARK: - Crypto Errors
public enum CryptoError: Error, LocalizedError {
    case missingIdentityKey
    case invalidPublicKey
    case missingEphemeralKey
    
    public var errorDescription: String? {
        switch self {
        case .missingIdentityKey:
            return "Long-term identity key is missing in Keychain."
        case .invalidPublicKey:
            return "Peer public key data is invalid."
        case .missingEphemeralKey:
            return "Active ephemeral private key was not generated."
        }
    }
}
