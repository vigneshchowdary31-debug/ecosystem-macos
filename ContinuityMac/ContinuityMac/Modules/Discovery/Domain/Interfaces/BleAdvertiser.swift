import Foundation
import Combine
import CoreBluetooth

/// Domain representation of the OS Bluetooth hardware state.
public enum BluetoothState: String, Sendable {
    case unknown = "Unknown"
    case resetting = "Resetting"
    case unsupported = "Unsupported"
    case unauthorized = "Unauthorized"
    case poweredOff = "Powered Off"
    case poweredOn = "Powered On"
}

public struct ClientFrameEvent: Equatable {
    public let centralId: UUID
    public let frame: ProtocolFrame
    
    public init(centralId: UUID, frame: ProtocolFrame) {
        self.centralId = centralId
        self.frame = frame
    }
}

public enum CentralEvent: Equatable {
    case subscribed(UUID)
    case unsubscribed(UUID)
}

/// Protocol managing CoreBluetooth peripheral advertiser & GATT Server lifecycle, isolated to @MainActor.
@MainActor
public protocol BleAdvertiser: AnyObject {
    var bluetoothStatePublisher: AnyPublisher<BluetoothState, Never> { get }
    var isAdvertisingPublisher: AnyPublisher<Bool, Never> { get }
    var subscribedCentralsCountPublisher: AnyPublisher<Int, Never> { get }
    var clientFramePublisher: AnyPublisher<ClientFrameEvent, Never> { get }
    var centralEventPublisher: AnyPublisher<CentralEvent, Never> { get }
    var errorPublisher: AnyPublisher<Error, Never> { get }
    
    // Legacy string publisher for UI log display
    var receivedWriteMessagePublisher: AnyPublisher<String, Never> { get }
    
    func startAdvertising(serviceUUIDString: String, advertisingIdentifier: String, deviceName: String)
    func stopAdvertising()
    func sendFrame(_ frame: ProtocolFrame, to centralId: UUID)
    func sendNotification(message: String)
}
