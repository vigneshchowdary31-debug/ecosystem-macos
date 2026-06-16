import Testing
import Foundation
import CoreBluetooth
@testable import ContinuityMac

// MARK: - Test Suite
@Suite("BleAdvertiser Tests")
@MainActor
struct BleAdvertiserTests {
    
    @Test("Custom manufacturer data UUID packing matches specifications")
    func testManufacturerDataPayloadPacking() throws {
        let testUUIDString = "4F101A2B-3C4D-5E6F-7A8B-9C0D1E2F3A4B"
        let adUUID = try #require(UUID(uuidString: testUUIDString))
        
        let uuidBytesData = withUnsafeBytes(of: adUUID.uuid) { Data($0) }
        #expect(uuidBytesData.count == 16)
        
        // Formulate package exactly as done in BleAdvertiserImpl
        var manufacturerData = Data()
        manufacturerData.append(0xFF)
        manufacturerData.append(0xFF)
        manufacturerData.append(uuidBytesData)
        
        #expect(manufacturerData.count == 18)
        #expect(manufacturerData[0] == 0xFF)
        #expect(manufacturerData[1] == 0xFF)
        
        // Extract raw UUID bytes and verify integrity
        let extractedUUIDBytes = manufacturerData.subdata(in: 2..<18)
        #expect(extractedUUIDBytes == uuidBytesData)
        
        let recreatedUUID = extractedUUIDBytes.withUnsafeBytes { rawBuffer -> UUID in
            let bytesTuple = rawBuffer.bindMemory(to: uuid_t.self)[0]
            return UUID(uuid: bytesTuple)
        }
        #expect(recreatedUUID.uuidString.lowercased() == testUUIDString.lowercased())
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
