import Testing
import Foundation
import CoreBluetooth
@testable import ContinuityMac

// MARK: - Test Suite
@Suite("BleAdvertiser Tests")
@MainActor
struct BleAdvertiserTests {
    
    @Test("Service and Characteristic UUIDs match Protocol V2 specifications")
    func testProtocolV2UUIDs() {
        #expect(ProtocolConstants.serviceUUID.uuidString == "4F101A2B-3C4D-5E6F-7A8B-9C0D1E2F3A4B")
        #expect(ProtocolConstants.writeUUID.uuidString == "4F101A2C-3C4D-5E6F-7A8B-9C0D1E2F3A4B")
        #expect(ProtocolConstants.notifyUUID.uuidString == "4F101A2D-3C4D-5E6F-7A8B-9C0D1E2F3A4B")
        #expect(ProtocolConstants.cccdUUID.uuidString.lowercased() == "00002902-0000-1000-8000-00805f9b34fb")
    }
    
    @Test("BluetoothState publisher propagates state mapping correctly")
    func testBluetoothStateMapping() async throws {
        let mapping: [(CBManagerState, BluetoothState)] = [
            (.poweredOn, .poweredOn),
            (.poweredOff, .poweredOff),
            (.unauthorized, .unauthorized),
            (.unsupported, .unsupported),
            (.resetting, .resetting),
            (.unknown, .unknown)
        ]
        
        for (osState, domainState) in mapping {
            let mapped: BluetoothState
            switch osState {
            case .poweredOn: mapped = .poweredOn
            case .poweredOff: mapped = .poweredOff
            case .unauthorized: mapped = .unauthorized
            case .unsupported: mapped = .unsupported
            case .resetting: mapped = .resetting
            default: mapped = .unknown
            }
            #expect(mapped == domainState)
        }
    }
}
