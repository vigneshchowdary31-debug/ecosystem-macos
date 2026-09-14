import Foundation
import CryptoKit

public final class PairingSession {
    public enum State: Equatable {
        case waitM1
        case waitM3
        case waitM5
        case done
        case failed(String)
    }
    
    public let centralId: UUID
    public private(set) var state: State
    public var lastActivity: Date
    
    // Cryptographic Session Variables
    public var ephemeralPrivateKey: Curve25519.KeyAgreement.PrivateKey?
    public var ephemeralPublicKeyM: Data?
    public var nonceM: Data?
    
    public var ephemeralPublicKeyA: Data?
    public var nonceA: Data?
    
    public var keyExchangeData: Data?
    public var transcriptHash: Data?
    public var sessionMacKey: SymmetricKey?
    
    // Peer Identity attributes from M3
    public var peerDeviceId: UUID?
    public var peerIdentityPublicKey: Data?
    public var peerDeviceName: String?
    public var peerIpAddress: String?
    
    public init(centralId: UUID) {
        self.centralId = centralId
        self.state = .waitM1
        self.lastActivity = Date()
    }
    
    public func transition(to newState: State) {
        self.state = newState
        self.lastActivity = Date()
    }
    
    public func wipe() {
        self.ephemeralPrivateKey = nil
        self.sessionMacKey = nil
        self.ephemeralPublicKeyM = nil
        self.nonceM = nil
        self.ephemeralPublicKeyA = nil
        self.nonceA = nil
        self.keyExchangeData = nil
        self.transcriptHash = nil
    }
    
    deinit {
        wipe()
    }
}
