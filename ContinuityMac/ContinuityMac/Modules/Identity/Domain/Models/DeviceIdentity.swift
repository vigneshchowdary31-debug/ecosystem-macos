import Foundation

/// Data model representing the macOS device's persistent cryptographical identity.
public struct DeviceIdentity: Codable, Equatable {
    /// Unique stable identifier representing the local device.
    public let deviceId: String
    
    /// User-friendly name of the macOS device (e.g. "Vignesh's MacBook Pro").
    public let name: String
    
    /// Stable 128-bit UUID used specifically for BLE advertising manufacturer payload.
    /// Replaces the raw BLE MAC address which is hidden by CoreBluetooth.
    public let advertisingIdentifier: String
    
    /// Ed25519 Public Key used for signing session proofs and authentication requests.
    public let publicKeyEd25519: String
    
    public init(deviceId: String, name: String, advertisingIdentifier: String, publicKeyEd25519: String) {
        self.deviceId = deviceId
        self.name = name
        self.advertisingIdentifier = advertisingIdentifier
        self.publicKeyEd25519 = publicKeyEd25519
    }
}
