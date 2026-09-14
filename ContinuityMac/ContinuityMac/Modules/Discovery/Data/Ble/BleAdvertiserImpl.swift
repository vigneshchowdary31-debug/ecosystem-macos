import Foundation
import Combine
import CoreBluetooth

/// Production implementation of BleAdvertiser and GATT Server conforming to Protocol V2.
@MainActor
public final class BleAdvertiserImpl: NSObject, BleAdvertiser {
    private let bluetoothStateSubject = CurrentValueSubject<BluetoothState, Never>(.unknown)
    private let isAdvertisingSubject = CurrentValueSubject<Bool, Never>(false)
    private let subscribedCentralsCountSubject = CurrentValueSubject<Int, Never>(0)
    private let clientFrameSubject = PassthroughSubject<ClientFrameEvent, Never>()
    private let centralEventSubject = PassthroughSubject<CentralEvent, Never>()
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
    public var clientFramePublisher: AnyPublisher<ClientFrameEvent, Never> {
        clientFrameSubject.eraseToAnyPublisher()
    }
    public var centralEventPublisher: AnyPublisher<CentralEvent, Never> {
        centralEventSubject.eraseToAnyPublisher()
    }
    public var errorPublisher: AnyPublisher<Error, Never> {
        errorSubject.eraseToAnyPublisher()
    }
    public var receivedWriteMessagePublisher: AnyPublisher<String, Never> {
        receivedWriteMessageSubject.eraseToAnyPublisher()
    }
    
    private var peripheralManager: CBPeripheralManager?
    private var subscribedCentrals = [UUID: CBCentral]()
    private var reassemblers = [UUID: FrameReassembler]()
    private var outgoingQueues = [UUID: [Data]]()
    
    private var writeCharacteristic: CBMutableCharacteristic?
    private var notifyCharacteristic: CBMutableCharacteristic?
    
    public override init() {
        super.init()
        self.peripheralManager = CBPeripheralManager(delegate: self, queue: nil)
        print("[BLE] Peripheral Manager Created")
    }
    
    public func startAdvertising(serviceUUIDString: String, advertisingIdentifier: String, deviceName: String) {
        guard bluetoothStateSubject.value == .poweredOn else {
            let error = NSError(domain: "BleAdvertiser", code: -1, userInfo: [NSLocalizedDescriptionKey: "Bluetooth is not powered on."])
            errorSubject.send(error)
            return
        }
        
        let serviceUUID = CBUUID(string: serviceUUIDString)
        
        // Protocol V2: Advertise ONLY the Service UUID (no manufacturer data)
        let adData: [String: Any] = [
            CBAdvertisementDataServiceUUIDsKey: [serviceUUID]
        ]
        
        peripheralManager?.startAdvertising(adData)
    }
    
    public func stopAdvertising() {
        peripheralManager?.stopAdvertising()
        isAdvertisingSubject.send(false)
    }
    
    public func sendFrame(_ frame: ProtocolFrame, to centralId: UUID) {
        guard let central = subscribedCentrals[centralId],
              let _ = notifyCharacteristic else {
            print("[BLE] Cannot send frame: Central \(centralId) not subscribed")
            return
        }
        
        let encodedData = frame.encode()
        let maxChunkSize = min(central.maximumUpdateValueLength, 512)
        var chunks = [Data]()
        var offset = 0
        
        while offset < encodedData.count {
            let chunkSize = min(maxChunkSize, encodedData.count - offset)
            let chunk = encodedData.subdata(in: offset..<(offset + chunkSize))
            chunks.append(chunk)
            offset += chunkSize
        }
        
        var existingQueue = outgoingQueues[centralId] ?? []
        existingQueue.append(contentsOf: chunks)
        outgoingQueues[centralId] = existingQueue
        
        drainQueue(for: centralId)
    }
    
    public func sendNotification(message: String) {
        // Legacy fallback
        guard let notifyChar = notifyCharacteristic,
              let data = message.data(using: .utf8) else { return }
        peripheralManager?.updateValue(data, for: notifyChar, onSubscribedCentrals: nil)
    }
    
    private func drainQueue(for centralId: UUID) {
        guard let central = subscribedCentrals[centralId],
              let notifyChar = notifyCharacteristic,
              let peripheral = peripheralManager else { return }
        
        while var queue = outgoingQueues[centralId], !queue.isEmpty {
            let chunk = queue[0]
            let success = peripheral.updateValue(chunk, for: notifyChar, onSubscribedCentrals: [central])
            if success {
                queue.removeFirst()
                outgoingQueues[centralId] = queue
            } else {
                // Transmit queue full; wait for peripheralManagerIsReady
                break
            }
        }
    }
}

// MARK: - CBPeripheralManagerDelegate Conformance
extension BleAdvertiserImpl: CBPeripheralManagerDelegate {
    
    public func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        let mappedState: BluetoothState
        switch peripheral.state {
        case .poweredOn:
            mappedState = .poweredOn
            
            // Register GATT Service Database
            let service = CBMutableService(type: ProtocolConstants.serviceUUID, primary: true)
            
            let writeChar = CBMutableCharacteristic(
                type: ProtocolConstants.writeUUID,
                properties: [.write, .writeWithoutResponse],
                value: nil,
                permissions: [.writeable]
            )
            self.writeCharacteristic = writeChar
            
            let notifyChar = CBMutableCharacteristic(
                type: ProtocolConstants.notifyUUID,
                properties: [.notify],
                value: nil,
                permissions: [.readable]
            )
            self.notifyCharacteristic = notifyChar
            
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
    
    public func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        if characteristic.uuid == notifyCharacteristic?.uuid {
            let centralId = central.identifier
            subscribedCentrals[centralId] = central
            subscribedCentralsCountSubject.send(subscribedCentrals.count)
            centralEventSubject.send(.subscribed(centralId))
            print("[BLE] Central Subscribed: \(centralId)")
        }
    }
    
    public func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        if characteristic.uuid == notifyCharacteristic?.uuid {
            let centralId = central.identifier
            subscribedCentrals.removeValue(forKey: centralId)
            reassemblers.removeValue(forKey: centralId)
            outgoingQueues.removeValue(forKey: centralId)
            subscribedCentralsCountSubject.send(subscribedCentrals.count)
            centralEventSubject.send(.unsubscribed(centralId))
            print("[BLE] Central Unsubscribed: \(centralId)")
        }
    }
    
    public func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        for centralId in outgoingQueues.keys {
            drainQueue(for: centralId)
        }
    }
    
    public func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests {
            // Respond to every write request immediately
            peripheral.respond(to: request, withResult: .success)
            
            guard request.characteristic.uuid == writeCharacteristic?.uuid,
                  let data = request.value else { continue }
            
            let centralId = request.central.identifier
            let reassembler = reassemblers[centralId] ?? FrameReassembler()
            reassemblers[centralId] = reassembler
            
            do {
                let frames = try reassembler.append(data)
                for frame in frames {
                    receivedWriteMessageSubject.send("Received V2 Frame: type 0x\(String(format: "%02X", frame.type)), payload length \(frame.payload.count)")
                    clientFrameSubject.send(ClientFrameEvent(centralId: centralId, frame: frame))
                }
            } catch {
                print("[BLE] Frame reassembly error for central \(centralId): \(error.localizedDescription)")
                reassembler.reset()
                // Send framing error frame
                let errorPayload = ErrorMessage(errorCode: .malformedMessage).encode()
                let errorFrame = ProtocolFrame(type: ProtocolConstants.MessageType.error.rawValue, payload: errorPayload)
                sendFrame(errorFrame, to: centralId)
            }
        }
    }
}
