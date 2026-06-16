import Foundation

/// Data model representing an authenticated Android/peer device saved in local storage.
public struct TrustedDevice: Codable, Identifiable, Equatable {
    public var id: String { deviceId }
    
    /// Unique identifier of the device.
    public let deviceId: String
    
    /// User-friendly name of the device.
    public let name: String
    
    /// Verified Ed25519 Public Key of the peer.
    public let publicKeyEd25519: String
    
    /// Stable advertising identifier UUID.
    public let advertisingIdentifier: String
    
    /// Last resolved local IP address of the peer device.
    public let ipAddress: String
    
    /// Timestamp when the pairing relation was established.
    public let pairingDate: Date
    
    public init(deviceId: String, name: String, publicKeyEd25519: String, advertisingIdentifier: String, ipAddress: String, pairingDate: Date) {
        self.deviceId = deviceId
        self.name = name
        self.publicKeyEd25519 = publicKeyEd25519
        self.advertisingIdentifier = advertisingIdentifier
        self.ipAddress = ipAddress
        self.pairingDate = pairingDate
    }
}
