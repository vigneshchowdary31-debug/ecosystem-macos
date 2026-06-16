import Foundation

/// Structured pairing model extracted from scanned QR code data.
/// Matches the updated Android CSV format: `identity_continuity:<deviceId>,<name>,<advertisingIdentifier>,<publicKeyEd25519>`
public struct QrPairingPayload: Equatable {
    public let deviceId: String
    public let name: String
    public let advertisingIdentifier: String
    public let publicKeyEd25519: String
    
    public init(deviceId: String, name: String, advertisingIdentifier: String, publicKeyEd25519: String) {
        self.deviceId = deviceId
        self.name = name
        self.advertisingIdentifier = advertisingIdentifier
        self.publicKeyEd25519 = publicKeyEd25519
    }
}
