import Foundation
import Combine

/// Domain representation of the OS Bluetooth hardware state.
public enum BluetoothState: String, Sendable {
    case unknown = "Unknown"
    case resetting = "Resetting"
    case unsupported = "Unsupported"
    case unauthorized = "Unauthorized"
    case poweredOff = "Powered Off"
    case poweredOn = "Powered On"
}

/// Protocol managing CoreBluetooth peripheral advertiser & GATT Server lifecycle, isolated to @MainActor.
@MainActor
public protocol BleAdvertiser {
    /// Publisher tracking the active state of the Bluetooth hardware.
    var bluetoothStatePublisher: AnyPublisher<BluetoothState, Never> { get }
    
    /// Publisher emitting whether the peripheral is currently broadcasting.
    var isAdvertisingPublisher: AnyPublisher<Bool, Never> { get }
    
    /// Publisher emitting the count of actively subscribed GATT clients.
    var subscribedCentralsCountPublisher: AnyPublisher<Int, Never> { get }
    
    /// Publisher emitting fully assembled write payloads from GATT clients.
    var receivedWriteMessagePublisher: AnyPublisher<String, Never> { get }
    
    /// Publisher emitting error notifications.
    var errorPublisher: AnyPublisher<Error, Never> { get }
    
    /// Configures the local GATT database services and starts broadcasting identity.
    /// - Parameters:
    ///   - serviceUUIDString: Service UUID (e.g., "4F101A2B-3C4D-5E6F-7A8B-9C0D1E2F3A4B")
    ///   - advertisingIdentifier: Stable advertising identifier UUID.
    ///   - deviceName: Friendly device name.
    func startAdvertising(serviceUUIDString: String, advertisingIdentifier: String, deviceName: String)
    
    /// Stops advertising and removes GATT services.
    func stopAdvertising()
    
    /// Sends a notification payload to all subscribed GATT clients.
    /// - Parameter message: The string payload to notify.
    func sendNotification(message: String)
}
