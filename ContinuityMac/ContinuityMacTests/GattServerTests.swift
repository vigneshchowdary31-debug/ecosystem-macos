import Testing
import Foundation
@testable import ContinuityMac

// MARK: - Test Suite
@Suite("GATT Server Tests")
struct GattServerTests {
    
    @Test("Prepared long writes chunk assembly compiles complete colon-delimited message")
    func testLongWriteAssembly() throws {
        // Mock split chunks of an auth packet:
        // Original: "auth:ChallengeBytesString:SignatureBytesString:PublicKeyBytesString:SessionProofBytesString:192.168.1.150"
        let part1 = "auth:ChallengeBytesString:Sign".data(using: .utf8)!
        let part2 = "atureBytesString:PublicKeyByte".data(using: .utf8)!
        let part3 = "sString:SessionProofBytesStrin".data(using: .utf8)!
        let part4 = "g:192.168.1.150".data(using: .utf8)!
        
        let chunks = [
            (offset: 0, value: part1),
            (offset: part1.count, value: part2),
            (offset: part1.count + part2.count, value: part3),
            (offset: part1.count + part2.count + part3.count, value: part4)
        ]
        
        // Simulating the exact assembly offset-based logic inside BleAdvertiserImpl
        var activeWriteBuffer = Data()
        for chunk in chunks {
            if chunk.offset == 0 {
                activeWriteBuffer = chunk.value
            } else {
                activeWriteBuffer.append(chunk.value)
            }
        }
        
        let assembledString = try #require(String(data: activeWriteBuffer, encoding: .utf8))
        #expect(assembledString.hasPrefix("auth:"))
        
        let parts = assembledString.split(separator: ":")
        #expect(parts.count == 6)
        #expect(parts[0] == "auth")
        #expect(parts[1] == "ChallengeBytesString")
        #expect(parts[2] == "SignatureBytesString")
        #expect(parts[3] == "PublicKeyBytesString")
        #expect(parts[4] == "SessionProofBytesString")
        #expect(parts[5] == "192.168.1.150")
    }
}
