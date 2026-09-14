import Foundation
import CryptoKit

/// Cryptographic operations interface using CryptoKit conforming to Protocol V2.
public protocol CryptoService: Sendable {
    /// Retrieves or generates the long-term Ed25519 identity public key as a Base64-encoded string.
    func getOrCreateLongTermPublicKey() throws -> String
    
    /// Retrieves or generates the raw 32-byte Ed25519 identity public key.
    func getOrCreateLongTermPublicKeyRaw() throws -> Data
    
    /// Generates a transient X25519 key pair for ECDH key agreement.
    func generateEphemeralKeyPair() throws -> (privateKey: Curve25519.KeyAgreement.PrivateKey, publicKey: Data)
    
    /// Generates 32 cryptographically secure random bytes for handshake nonce.
    func generateNonce() -> Data
    
    /// Performs X25519 agreement and HKDF-SHA256 derivation with specified info.
    func agreeSessionKey(
        privateKey: Curve25519.KeyAgreement.PrivateKey,
        peerPublicKey: Data,
        hkdfInfo: Data
    ) throws -> SymmetricKey
    
    /// Signs arbitrary data using the long-term Ed25519 private key, returning 64-byte raw signature.
    func sign(data: Data) throws -> Data
    
    /// Verifies Ed25519 signature on data using raw 32-byte public key.
    func verify(signature: Data, for data: Data, publicKey: Data) -> Bool
    
    /// Computes HMAC-SHA256 authentication code over data using symmetric key.
    func hmacSha256(key: SymmetricKey, data: Data) -> Data
    
    /// Constant-time byte comparison to prevent timing side-channels.
    func constantTimeEquals(_ a: Data, _ b: Data) -> Bool
    
    // Legacy support methods for test migration
    func signChallenge(_ challenge: Data) throws -> String
    func verifyEd25519Signature(on challenge: Data, signatureBase64: String, publicKeyEd25519Base64: String) -> Bool
}
