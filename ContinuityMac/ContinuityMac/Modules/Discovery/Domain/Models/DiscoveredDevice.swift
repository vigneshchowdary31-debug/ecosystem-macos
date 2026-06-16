import Foundation

/// Model representing a peer device discovered via BLE scan.
public struct DiscoveredDevice: Identifiable, Equatable {
    public var id: String { deviceId }
    
    /// Unique identifier of the device.
    public let deviceId: String
    
    /// Device display name.
    public let name: String
    
    /// Transient BLE advertising identifier (128-bit UUID format).
    /// Used to correlate QR scan pairing metadata with the physical advertiser.
    public let advertisingIdentifier: String
    
    /// Received Signal Strength Indicator.
    public let rssi: Int
    
    /// Timestamp of discovery.
    public let lastSeen: Date
    
    public init(deviceId: String, name: String, advertisingIdentifier: String, rssi: Int, lastSeen: Date) {
        self.deviceId = deviceId
        self.name = name
        self.advertisingIdentifier = advertisingIdentifier
        self.rssi = rssi
        self.lastSeen = lastSeen
    }
}
