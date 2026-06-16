import Foundation

/// Cryptographic operations interface using CryptoKit, isolated to @MainActor.
@MainActor
public protocol CryptoService {
    /// Cached agreed session key for the active pairing session.
    var activeSessionKey: SessionKeys? { get set }
    
    /// Retrieves or generates the long-term Ed25519 identity public key as a Base64-encoded string.
    func getOrCreateLongTermPublicKey() throws -> String
    
    /// Signs a challenge data using the long-term Ed25519 private key.
    /// - Parameter challenge: Challenge bytes (usually 16 bytes).
    /// - Returns: Base64-encoded signature.
    func signChallenge(_ challenge: Data) throws -> String
    
    /// Verifies peer's Ed25519 signature on a challenge using their Ed25519 public key.
    /// - Parameters:
    ///   - challenge: Original challenge.
    ///   - signatureBase64: Base64 signature to verify.
    ///   - publicKeyEd25519Base64: Peer's Ed25519 public key Base64 encoded string.
    /// - Returns: True if valid.
    func verifyEd25519Signature(on challenge: Data, signatureBase64: String, publicKeyEd25519Base64: String) -> Bool
    
    /// Generates a transient X25519 key pair for ECDH key agreement.
    /// - Returns: Ephemeral public key as a Base64-encoded string.
    func generateEphemeralKeyPair() throws -> String
    
    /// Performs Curve25519 agreement and HKDF session key derivation using the generated ephemeral private key.
    /// - Parameter peerEphemeralPublicKeyBase64: Peer's ephemeral X25519 public key Base64 encoded string.
    /// - Returns: Derived session key structure.
    func agreeSessionKey(peerEphemeralPublicKeyBase64: String) throws -> SessionKeys
    
    /// Computes an HMAC-SHA256 over challenge bytes using the derived session key.
    /// - Parameters:
    ///   - challenge: Challenge bytes.
    ///   - sessionKey: The agreed session key.
    /// - Returns: Base64 session proof.
    func calculateHmacProof(for challenge: Data, using sessionKey: SessionKeys) throws -> String
    
    /// Generates 16 random bytes for authentication challenge.
    func generateRandomChallenge() -> Data
}
