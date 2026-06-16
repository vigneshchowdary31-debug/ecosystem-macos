import Foundation
import Combine
import CoreBluetooth

/// Production implementation of BleAdvertiser and GATT Server using CBPeripheralManager, isolated to @MainActor.
@MainActor
public final class BleAdvertiserImpl: NSObject, BleAdvertiser {
    private let bluetoothStateSubject = CurrentValueSubject<BluetoothState, Never>(.unknown)
    private let isAdvertisingSubject = CurrentValueSubject<Bool, Never>(false)
    private let subscribedCentralsCountSubject = CurrentValueSubject<Int, Never>(0)
    private let receivedWriteMessageSubject = PassthroughSubject<String, Never>()
    private let errorSubject = PassthroughSubject<Error, Never>()
    
    public var bluetoothStatePublisher: AnyPublisher<BluetoothState, Never> {
        bluetoothStateSubject.eraseToAnyPublisher()
    }
    
    public var isAdvertisingPublisher: AnyPublisher<Bool, Never> {
        isAdvertisingSubject.eraseToAnyPublisher()
    }
    
    public var subscribedCentralsCountPublisher: AnyPublisher<Int, Never> {
        subscribedCentralsCountSubject.eraseToAnyPublisher()
    }
    
    public var receivedWriteMessagePublisher: AnyPublisher<String, Never> {
        receivedWriteMessageSubject.eraseToAnyPublisher()
    }
    
    public var errorPublisher: AnyPublisher<Error, Never> {
        errorSubject.eraseToAnyPublisher()
    }
    
    private var peripheralManager: CBPeripheralManager?
    private var subscribedCentrals = Set<CBCentral>()
    private var activeWriteBuffers: [UUID: Data] = [:]
    
    private var writeCharacteristic: CBMutableCharacteristic?
    private var notifyCharacteristic: CBMutableCharacteristic?
    
    public override init() {
        super.init()
        // Initialize peripheral manager on the main queue
        self.peripheralManager = CBPeripheralManager(delegate: self, queue: nil)
        print("[BLE] Peripheral Manager Created")
    }
    
    public func startAdvertising(serviceUUIDString: String, advertisingIdentifier: String, deviceName: String) {
        guard bluetoothStateSubject.value == .poweredOn else {
            let error = NSError(domain: "BleAdvertiser", code: -1, userInfo: [NSLocalizedDescriptionKey: "Bluetooth is not powered on."])
            errorSubject.send(error)
            return
        }
        
        guard let adUUID = UUID(uuidString: advertisingIdentifier) else {
            let error = NSError(domain: "BleAdvertiser", code: -2, userInfo: [NSLocalizedDescriptionKey: "Invalid advertising identifier."])
            errorSubject.send(error)
            return
        }
        
        let uuidData = withUnsafeBytes(of: adUUID.uuid) { Data($0) }
        
        // Pack manufacturer data: 2 bytes 0xFFFF + 16 bytes UUID
        var manufacturerData = Data()
        manufacturerData.append(0xFF)
        manufacturerData.append(0xFF)
        manufacturerData.append(uuidData)
        
        let serviceUUID = CBUUID(string: serviceUUIDString)
        
        let adData: [String: Any] = [
            CBAdvertisementDataServiceUUIDsKey: [serviceUUID],
            CBAdvertisementDataManufacturerDataKey: manufacturerData
        ]
        
        peripheralManager?.startAdvertising(adData)
    }
    
    public func stopAdvertising() {
        peripheralManager?.stopAdvertising()
        isAdvertisingSubject.send(false)
    }
    
    public func sendNotification(message: String) {
        guard let notifyChar = notifyCharacteristic,
              let data = message.data(using: .utf8) else { return }
        
        // Broadcast updates to all subscribed GATT clients
        peripheralManager?.updateValue(data, for: notifyChar, onSubscribedCentrals: nil)
    }
}

// MARK: - CBPeripheralManagerDelegate Conformance
extension BleAdvertiserImpl: CBPeripheralManagerDelegate {
    
    public func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        let stateString: String
        switch peripheral.state {
        case .unknown: stateString = "unknown"
        case .resetting: stateString = "resetting"
        case .unsupported: stateString = "unsupported"
        case .unauthorized: stateString = "unauthorized"
        case .poweredOff: stateString = "poweredOff"
        case .poweredOn: stateString = "poweredOn"
        @unknown default: stateString = "unknown"
        }
        print("[BLE] State Changed: \(stateString)")
        
        let mappedState: BluetoothState
        switch peripheral.state {
        case .poweredOn:
            mappedState = .poweredOn
            
            // Publish the GATT service database on power state success
            let serviceUUID = CBUUID(string: "4F101A2B-3C4D-5E6F-7A8B-9C0D1E2F3A4B")
            let service = CBMutableService(type: serviceUUID, primary: true)
            
            let writeUUID = CBUUID(string: "4F101A2C-3C4D-5E6F-7A8B-9C0D1E2F3A4B")
            let writeChar = CBMutableCharacteristic(
                type: writeUUID,
                properties: [.write, .writeWithoutResponse],
                value: nil,
                permissions: [.writeable]
            )
            self.writeCharacteristic = writeChar
            print("[BLE] Characteristic Registered: \(writeUUID.uuidString)")
            
            let notifyUUID = CBUUID(string: "4F101A2D-3C4D-5E6F-7A8B-9C0D1E2F3A4B")
            let notifyChar = CBMutableCharacteristic(
                type: notifyUUID,
                properties: [.notify],
                value: nil,
                permissions: [.readable]
            )
            self.notifyCharacteristic = notifyChar
            print("[BLE] Characteristic Registered: \(notifyUUID.uuidString)")
            
            service.characteristics = [writeChar, notifyChar]
            peripheralManager?.removeAllServices()
            peripheralManager?.add(service)
            
        case .poweredOff:
            mappedState = .poweredOff
        case .unauthorized:
            mappedState = .unauthorized
        case .unsupported:
            mappedState = .unsupported
        case .resetting:
            mappedState = .resetting
        default:
            mappedState = .unknown
        }
        bluetoothStateSubject.send(mappedState)
    }
    
    public func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        if let error = error {
            print("[BLE] Advertising Failed: \(error.localizedDescription)")
            errorSubject.send(error)
            isAdvertisingSubject.send(false)
        } else {
            print("[BLE] Advertising Started")
            isAdvertisingSubject.send(true)
        }
    }
    
    public func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if let error = error {
            print("[BLE] Service Registration Failed: \(error.localizedDescription)")
        } else {
            print("[BLE] Service Registered: \(service.uuid.uuidString)")
        }
    }
    
    public func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        if characteristic.uuid == notifyCharacteristic?.uuid {
            subscribedCentrals.insert(central)
            subscribedCentralsCountSubject.send(subscribedCentrals.count)
        }
    }
    
    public func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        if characteristic.uuid == notifyCharacteristic?.uuid {
            subscribedCentrals.remove(central)
            subscribedCentralsCountSubject.send(subscribedCentrals.count)
        }
    }
    
    public func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests {
            if request.characteristic.uuid == writeCharacteristic?.uuid {
                let centralId = request.central.identifier
                var buffer = activeWriteBuffers[centralId] ?? Data()
                
                if request.offset == 0 {
                    buffer = request.value ?? Data()
                } else {
                    if let value = request.value {
                        buffer.append(value)
                    }
                }
                activeWriteBuffers[centralId] = buffer
            }
        }
        
        // Respond to the client's write request transaction
        if let firstRequest = requests.first {
            peripheral.respond(to: firstRequest, withResult: .success)
        }
        
        // Attempt parsing of the assembled byte buffers for each request
        for request in requests {
            if request.characteristic.uuid == writeCharacteristic?.uuid {
                let centralId = request.central.identifier
                guard let buffer = activeWriteBuffers[centralId] else { continue }
                
                if let stringPayload = String(data: buffer, encoding: .utf8) {
                    let trimmedPayload = stringPayload.trimmingCharacters(in: .whitespacesAndNewlines)
                    let isEphemeralKey = !trimmedPayload.contains(":") && trimmedPayload.count == 44
                    let isAuthComplete = trimmedPayload.hasPrefix("auth:") && trimmedPayload.split(separator: ":").count >= 6
                    
                    if isEphemeralKey || isAuthComplete {
                        receivedWriteMessageSubject.send(trimmedPayload)
                        activeWriteBuffers.removeValue(forKey: centralId)
                    }
                }
            }
        }
    }
}
