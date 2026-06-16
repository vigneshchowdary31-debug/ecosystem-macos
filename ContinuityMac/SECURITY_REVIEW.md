# Security Review — Continuity macOS

This document audits the cryptographic security, key persistence, and session agreement implementations in the macOS Sprint 1 codebase.

---

## 1. Cryptographic Assessment

### Ed25519 Signing Identity Keys
- **Implementation**: Utilizes Apple's native `CryptoKit` framework with `Curve25519.Signing` algorithms.
- **Strength**: High. Curve25519 provides 128-bit security and is highly resistant to side-channel attacks.
- **Key Generation**: Initiated via `Curve25519.Signing.PrivateKey()`, which utilizes secure system entropy.
- **Signature Execution**: Challenge verification uses `isValidSignature(_:for:)`. Challenge signing uses `signature(for:)` which outputs standard 64-byte Ed25519 signatures.

### X25519 Ephemeral Key Agreements
- **Implementation**: Utilizes `Curve25519.KeyAgreement.PrivateKey()` for X25519 key negotiation.
- **Strength**: High. Matches standard Diffie-Hellman implementations.
- **Session Key Derivation**: Uses HKDF (HMAC-based Key Derivation Function) with SHA-256:
  - Salt: Empty (`Data()`)
  - Info: Empty (`Data()`)
  - Key Length: 32 bytes (SymmetricKey)
  - **Risk**: While cryptographically secure, using empty salt and info parameters reduces entropy refinement. If the Android companion client uses non-empty parameters, key agreements will mismatch.

### HMAC Session Proofs
- **Implementation**: Uses `HMAC<SHA256>` over the agreed 32-byte session key.
- **Strength**: High. Prevents MitM (Man-in-the-Middle) replay attacks over the Bluetooth connection.

---

## 2. Key Persistence & Lifecycle Protection

### Keychain Persistence
- **Storage API**: `KeychainSecureStorage` wraps Apple's Security framework `SecItemAdd` and `SecItemCopyMatching` methods.
- **Accessibility Attribute**: Set to `kSecAttrAccessibleAfterFirstUnlock`. This ensures keys are protected and encrypted on disk, and unavailable to background services before the user unlocks the system.
- **Semantic Classification**: Currently stores private keys as `kSecClassGenericPassword`. While functional, storing keys as `kSecClassKey` is the standard cryptographic best practice on Apple platforms.

### Ephemeral Key Lifecycle Vulnerability (CRITICAL)
- **Vulnerability**: Ephemeral keys are stored directly as an instance variable on the `CryptoServiceImpl` singleton:
  ```swift
  private var activeEphemeralPrivateKey: Curve25519.KeyAgreement.PrivateKey?
  ```
- **Risk**: 
  1. **Memory Persistence**: The private key remains resident in heap memory indefinitely until a new pairing session is initiated or the app is killed. This increases the window of exposure to memory dumping attacks.
  2. **Race Conditions**: If two handshakes run concurrently, one will overwrite the private key, breaking the agreement sequence for the other client.
- **Recommendation**: Refactor `generateEphemeralKeyPair()` to return the private key object directly, and pass it as a parameter into `agreeSessionKey(peerEphemeralPublicKeyBase64:localPrivateKey:)`. Once the session key is agreed, zero/deallocate the private key reference immediately.
