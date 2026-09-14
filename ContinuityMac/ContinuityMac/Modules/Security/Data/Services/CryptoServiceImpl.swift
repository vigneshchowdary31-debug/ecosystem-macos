import Foundation
import CryptoKit

/// Production implementation of CryptoService using CryptoKit and SecureStorage Keychain access.
public final class CryptoServiceImpl: CryptoService, @unchecked Sendable {
    @Inject private var secureStorage: SecureStorage
    
    private let longTermPrivateKeyTag = "com.ecosystem.ContinuityMac.identityPrivateKey"
    private let lock = NSLock()
    
    public init() {}
    
    public func getOrCreateLongTermPrivateKey() throws -> Curve25519.Signing.PrivateKey {
        lock.lock()
        defer { lock.unlock() }
        
        if let rawData = try secureStorage.getData(forKey: longTermPrivateKeyTag) {
            return try Curve25519.Signing.PrivateKey(rawRepresentation: rawData)
        }
        
        let newKey = Curve25519.Signing.PrivateKey()
        try secureStorage.saveData(newKey.rawRepresentation, forKey: longTermPrivateKeyTag)
        return newKey
    }
    
    public func getOrCreateLongTermPublicKey() throws -> String {
        let privateKey = try getOrCreateLongTermPrivateKey()
        return privateKey.publicKey.rawRepresentation.base64EncodedString()
    }
    
    public func getOrCreateLongTermPublicKeyRaw() throws -> Data {
        let privateKey = try getOrCreateLongTermPrivateKey()
        return privateKey.publicKey.rawRepresentation
    }
    
    public func generateEphemeralKeyPair() throws -> (privateKey: Curve25519.KeyAgreement.PrivateKey, publicKey: Data) {
        let privateKey = Curve25519.KeyAgreement.PrivateKey()
        return (privateKey, privateKey.publicKey.rawRepresentation)
    }
    
    public func generateNonce() -> Data {
        var bytes = [UInt8](repeating: 0, count: ProtocolConstants.nonceSize)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status != errSecSuccess {
            return Data((0..<ProtocolConstants.nonceSize).map { _ in UInt8.random(in: 0...255) })
        }
        return Data(bytes)
    }
    
    public func agreeSessionKey(
        privateKey: Curve25519.KeyAgreement.PrivateKey,
        peerPublicKey: Data,
        hkdfInfo: Data
    ) throws -> SymmetricKey {
        guard peerPublicKey.count == ProtocolConstants.x25519KeySize else {
            throw ProtocolError.invalidPeerKey
        }
        
        let peerKey = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: peerPublicKey)
        let sharedSecret = try privateKey.sharedSecretFromKeyAgreement(with: peerKey)
        
        // Reject if all zeros
        let isAllZeros = sharedSecret.withUnsafeBytes { rawBuffer -> Bool in
            for byte in rawBuffer {
                if byte != 0 { return false }
            }
            return true
        }
        if isAllZeros {
            throw ProtocolError.invalidPeerKey
        }
        
        return sharedSecret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data(),
            sharedInfo: hkdfInfo,
            outputByteCount: ProtocolConstants.sessionKeySize
        )
    }
    
    public func sign(data: Data) throws -> Data {
        let privateKey = try getOrCreateLongTermPrivateKey()
        return try privateKey.signature(for: data)
    }
    
    public func verify(signature: Data, for data: Data, publicKey: Data) -> Bool {
        guard publicKey.count == ProtocolConstants.ed25519PublicKeySize,
              signature.count == ProtocolConstants.ed25519SignatureSize else {
            return false
        }
        do {
            let key = try Curve25519.Signing.PublicKey(rawRepresentation: publicKey)
            return key.isValidSignature(signature, for: data)
        } catch {
            return false
        }
    }
    
    public func hmacSha256(key: SymmetricKey, data: Data) -> Data {
        let code = HMAC<SHA256>.authenticationCode(for: data, using: key)
        return Data(code)
    }
    
    public func constantTimeEquals(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var result: UInt8 = 0
        for (x, y) in zip(a, b) {
            result |= x ^ y
        }
        return result == 0
    }
    
    // Legacy support methods
    public func signChallenge(_ challenge: Data) throws -> String {
        let sigData = try sign(data: challenge)
        return sigData.base64EncodedString()
    }
    
    public func verifyEd25519Signature(on challenge: Data, signatureBase64: String, publicKeyEd25519Base64: String) -> Bool {
        guard let sig = Data(base64Encoded: signatureBase64),
              let pk = Data(base64Encoded: publicKeyEd25519Base64) else {
            return false
        }
        return verify(signature: sig, for: challenge, publicKey: pk)
    }
}
