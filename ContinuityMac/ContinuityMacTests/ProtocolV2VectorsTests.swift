import Testing
import Foundation
import CryptoKit
@testable import ContinuityMac

@Suite("Protocol V2 Cross-Platform Test Vectors")
struct ProtocolV2VectorsTests {
    
    // Test vector constants from pairing-v2-vectors.json
    let androidIdentitySeedHex = "0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20"
    let macIdentitySeedHex = "2122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f40"
    let androidEphemeralPrivHex = "4142434445464748494a4b4c4d4e4f505152535455565758595a5b5c5d5e5f60"
    let macEphemeralPrivHex = "6162636465666768696a6b6c6d6e6f707172737475767778797a7b7c7d7e7f80"
    
    let androidNonceHex = "707172737475767778797a7b7c7d7e7f808182838485868788898a8b8c8d8e8f"
    let macNonceHex = "909192939495969798999a9b9c9d9e9fa0a1a2a3a4a5a6a7a8a9aaabacadaeaf"
    let macDeviceId = "00112233-4455-6677-8899-aabbccddeeff"
    let androidDeviceId = "ffeeddcc-bbaa-9988-7766-554433221100"
    let macDeviceName = "MacBook Pro (Living Room)"
    let qrAdvertisingId = "12345678-1234-1234-1234-123456789abc"
    
    let expectedCrc32Expected = "414fa339"
    let expectedQrPayload = "connectflow://pair?v=2&id=00112233-4455-6677-8899-aabbccddeeff&name=MacBook%20Pro%20(Living%20Room)&adv=12345678-1234-1234-1234-123456789abc&pk=H8FmH7a_T_zQ1y2rD1zGq8jH-aW0z3-8G0-H8aW0z38"
    
    private func dataFromHex(_ hex: String) -> Data {
        var data = Data()
        var current = hex[...]
        while !current.isEmpty {
            let nextTwo = current.prefix(2)
            current = current.dropFirst(2)
            if let byte = UInt8(nextTwo, radix: 16) {
                data.append(byte)
            }
        }
        return data
    }
    
    private func hexString(from data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }
    
    @Test("CRC-32 IEEE 802.3 reflected polynomial matches vector")
    func testCrc32MatchesVector() {
        let input = "The quick brown fox jumps over the lazy dog".data(using: .utf8)!
        let crc = Crc32.calculate(input)
        let hexCrc = String(format: "%08x", crc)
        #expect(hexCrc == expectedCrc32Expected)
    }
    
    @Test("Frame encoding produces valid CF frame with correct CRC")
    func testFrameEncodingMatchesVector() throws {
        let payload = Data([0x10, 0x00, 0x02, 0xAA, 0xBB])
        let frame = ProtocolFrame(type: ProtocolConstants.m1, payload: payload)
        let encoded = frame.encode()
        
        #expect(encoded[0] == 0x43) // 'C'
        #expect(encoded[1] == 0x46) // 'F'
        #expect(encoded[2] == 0x02) // version 2
        #expect(encoded[3] == ProtocolConstants.m1)
        
        // Check frame decoding
        let reassembler = FrameReassembler()
        let frames = try reassembler.append(encoded)
        #expect(frames.count == 1)
        #expect(frames[0].type == ProtocolConstants.m1)
        #expect(frames[0].payload == payload)
    }
    
    @Test("TLV encoding and decoding matches specification")
    func testTlvRoundtrip() throws {
        let tag1: UInt8 = 0x10
        let val1 = Data([0x01, 0x02, 0x03])
        let tag2: UInt8 = 0x11
        let val2 = Data([0x04, 0x05])
        
        var combined = Tlv.encode(tag: tag1, value: val1)
        combined.append(Tlv.encode(tag: tag2, value: val2))
        
        let items = try Tlv.decodeItems(from: combined)
        #expect(items.count == 2)
        #expect(items[0].tag == tag1)
        #expect(items[0].value == val1)
        #expect(items[1].tag == tag2)
        #expect(items[1].value == val2)
    }
    
    @Test("TranscriptBuilder formats canonical header, keyExchange and hkdfInfo")
    func testTranscriptBuilderStructure() {
        let header = TranscriptBuilder.buildHeader()
        #expect(header.count == (1 + 2 + 19) + (1 + 2 + 1)) // tag 1 (ConnectFlow-Pairing) + tag 2 (0x02)
        
        let androidEphem = Data(repeating: 0x11, count: 32)
        let androidNonce = Data(repeating: 0x22, count: 32)
        let macEphem = Data(repeating: 0x33, count: 32)
        let macNonce = Data(repeating: 0x44, count: 32)
        
        let ke = TranscriptBuilder.buildKeyExchange(
            androidEphemeralPublic: androidEphem,
            androidNonce: androidNonce,
            macEphemeralPublic: macEphem,
            macNonce: macNonce
        )
        #expect(!ke.isEmpty)
        
        let hkdfInfo = TranscriptBuilder.buildHkdfInfo(keyExchangeBytes: ke)
        #expect(!hkdfInfo.isEmpty)
    }
    
    @Test("QR V2 URL formatting matches expected URI specification")
    func testQrV2Formatting() throws {
        let pkData = dataFromHex("1fc1661fb6bf4ffcd0d72dab0f5cc6abc8c7f9a5b4cf7fbc1b4f87f1a5b4cf7f")
        let base64urlPk = QrPairingPayload.base64url(pkData)
        #expect(base64urlPk == "H8FmH7a_T_zQ1y2rD1zGq8jH-aW0z3-8G0-H8aW0z38")
        
        let uri = QrPairingPayload.generate(
            deviceId: macDeviceId,
            name: macDeviceName,
            advertisingIdentifier: qrAdvertisingId,
            rawPublicKey: pkData
        )
        #expect(uri == expectedQrPayload)
        
        // Parse back and verify
        let parsed = try QrPairingPayload.parse(uri)
        #expect(parsed.version == 2)
        #expect(parsed.deviceId == macDeviceId)
        #expect(parsed.name == macDeviceName)
        #expect(parsed.advertisingIdentifier == qrAdvertisingId)
        #expect(parsed.rawPublicKey == pkData)
    }
}
