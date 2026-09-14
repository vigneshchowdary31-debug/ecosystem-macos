import Testing
import Foundation
@testable import ContinuityMac

// MARK: - Test Suite
@Suite("GATT Server & Framing Tests")
struct GattServerTests {
    
    @Test("Encodes and decodes valid Protocol V2 frame")
    func testEncodeAndDecodeFrame() throws {
        let payload = Data([0x01, 0x02, 0x03, 0x04, 0x05])
        let frame = ProtocolFrame(type: ProtocolConstants.m1, payload: payload)
        let encoded = frame.encode()
        
        #expect(encoded.count == 2 + 1 + 1 + 2 + payload.count + 4) // CF (2) + ver (1) + type (1) + len (2) + payload (5) + crc (4) = 15
        
        let reassembler = FrameReassembler()
        let frames = try reassembler.append(encoded)
        #expect(frames.count == 1)
        #expect(frames[0].type == ProtocolConstants.m1)
        #expect(frames[0].payload == payload)
    }
    
    @Test("Reassembles fragmented frame across multiple BLE chunks")
    func testFragmentedFrameReassembly() throws {
        let payload = Data(repeating: 0xAB, count: 200)
        let frame = ProtocolFrame(type: ProtocolConstants.m2, payload: payload)
        let encoded = frame.encode()
        
        let reassembler = FrameReassembler()
        
        // Split into 3 chunks
        let chunk1 = encoded.subdata(in: 0..<50)
        let chunk2 = encoded.subdata(in: 50..<120)
        let chunk3 = encoded.subdata(in: 120..<encoded.count)
        
        var frames = try reassembler.append(chunk1)
        #expect(frames.isEmpty)
        
        frames = try reassembler.append(chunk2)
        #expect(frames.isEmpty)
        
        frames = try reassembler.append(chunk3)
        #expect(frames.count == 1)
        #expect(frames[0].type == ProtocolConstants.m2)
        #expect(frames[0].payload == payload)
    }
    
    @Test("Processes multiple frames in a single chunk")
    func testMultipleFramesInSingleChunk() throws {
        let frame1 = ProtocolFrame(type: ProtocolConstants.m1, payload: Data([0x01, 0x02]))
        let frame2 = ProtocolFrame(type: ProtocolConstants.m3, payload: Data([0x03, 0x04, 0x05]))
        
        var combined = frame1.encode()
        combined.append(frame2.encode())
        
        let reassembler = FrameReassembler()
        let frames = try reassembler.append(combined)
        
        #expect(frames.count == 2)
        #expect(frames[0].type == ProtocolConstants.m1)
        #expect(frames[0].payload == Data([0x01, 0x02]))
        #expect(frames[1].type == ProtocolConstants.m3)
        #expect(frames[1].payload == Data([0x03, 0x04, 0x05]))
    }
    
    @Test("Rejects frame with corrupted CRC by throwing invalidCrc")
    func testInvalidCrcRejection() throws {
        let payload = Data([0x10, 0x20, 0x30])
        let frame = ProtocolFrame(type: ProtocolConstants.m1, payload: payload)
        var encoded = frame.encode()
        
        // Corrupt a byte in payload
        encoded[7] ^= 0xFF
        
        let reassembler = FrameReassembler()
        #expect(throws: ProtocolError.self) {
            try reassembler.append(encoded)
        }
    }
    
    @Test("Rejects oversized frame declaring length > 1024")
    func testOversizedFrameRejection() throws {
        var header = Data([0x43, 0x46, 0x02, 0x01]) // CF, v2, type m1
        let oversizedLen: UInt16 = 2000
        header.append(UInt8(oversizedLen >> 8))
        header.append(UInt8(oversizedLen & 0xFF))
        
        let reassembler = FrameReassembler()
        #expect(throws: ProtocolError.self) {
            try reassembler.append(header)
        }
    }
    
    @Test("Rejects frame with invalid magic header")
    func testInvalidMagicHeader() throws {
        var header = Data([0x58, 0x59, 0x02, 0x01, 0x00, 0x05]) // XY instead of CF
        header.append(Data(repeating: 0x00, count: 5))
        header.append(Data([0x00, 0x00, 0x00, 0x00]))
        
        let reassembler = FrameReassembler()
        #expect(throws: ProtocolError.self) {
            try reassembler.append(header)
        }
    }
}
