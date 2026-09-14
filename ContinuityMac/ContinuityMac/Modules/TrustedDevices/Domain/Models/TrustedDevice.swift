import Foundation

/// Data model representing an authenticated Android/peer device saved in local storage.
public struct TrustedDevice: Codable, Identifiable, Equatable {
    public var id: String { deviceId }
    
    /// Unique identifier of the device (lower-case UUID).
    public let deviceId: String
    
    /// User-friendly name of the device (from M3).
    public let name: String
    
    /// Verified Ed25519 Public Key of the peer (Base64 string from M3).
    public let publicKeyEd25519: String
    
    /// Last resolved local IP address of the peer device (optional, from M3).
    public let ipAddress: String?
    
    /// Timestamp when the pairing relation was established.
    public let pairingDate: Date
    
    public init(
        deviceId: String,
        name: String,
        publicKeyEd25519: String,
        ipAddress: String? = nil,
        pairingDate: Date = Date()
    ) {
        self.deviceId = deviceId.lowercased()
        self.name = name
        self.publicKeyEd25519 = publicKeyEd25519
        self.ipAddress = ipAddress
        self.pairingDate = pairingDate
    }
}
