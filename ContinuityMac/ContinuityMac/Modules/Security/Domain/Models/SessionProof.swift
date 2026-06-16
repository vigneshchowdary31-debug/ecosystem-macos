import Foundation

/// Data structure representing challenge and verification proofs during pairing.
public struct SessionProof: Equatable {
    /// 16-byte random challenge generated.
    public let challengeBytes: Data
    
    /// Expected HMAC-SHA256 signature calculated over challenge.
    public let signatureProof: String
    
    public init(challengeBytes: Data, signatureProof: String) {
        self.challengeBytes = challengeBytes
        self.signatureProof = signatureProof
    }
}
