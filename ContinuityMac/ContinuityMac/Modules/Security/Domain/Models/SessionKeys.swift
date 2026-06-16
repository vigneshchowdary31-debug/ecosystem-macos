import Foundation

/// Container representing session key pairs agreed via Curve25519 ECDH.
public struct SessionKeys: Equatable {
    /// Derived 32-byte session key (represented as raw Data) used for secure actions.
    public let sessionKeyData: Data
    
    /// String representation (e.g., Base64 encoded) of the derived key.
    public var base64SessionKey: String {
        sessionKeyData.base64EncodedString()
    }
    
    public init(sessionKeyData: Data) {
        self.sessionKeyData = sessionKeyData
    }
}
