import Foundation

public struct ProtocolFrame: Equatable {
    public let type: UInt8
    public let payload: Data
    
    public init(type: UInt8, payload: Data) {
        self.type = type
        self.payload = payload
    }
    
    public func encode() -> Data {
        var out = Data([
            ProtocolConstants.magic[0],
            ProtocolConstants.magic[1],
            ProtocolConstants.version,
            type,
            UInt8((payload.count >> 8) & 0xFF),
            UInt8(payload.count & 0xFF)
        ])
        out.append(payload)
        let crc = Crc32.calculate(out)
        out.append(contentsOf: [
            UInt8((crc >> 24) & 0xFF),
            UInt8((crc >> 16) & 0xFF),
            UInt8((crc >> 8) & 0xFF),
            UInt8(crc & 0xFF)
        ])
        return out
    }
}

public final class FrameReassembler {
    private var buffer = Data()
    
    public init() {}
    
    public func append(_ data: Data) throws -> [ProtocolFrame] {
        buffer.append(data)
        var frames = [ProtocolFrame]()
        
        while !buffer.isEmpty {
            // Check Magic (step 1)
            if buffer.count >= 1 && buffer[buffer.startIndex] != ProtocolConstants.magic[0] {
                buffer.removeAll()
                throw ProtocolError.malformedFrame("Invalid magic byte 0")
            }
            if buffer.count >= 2 && buffer[buffer.startIndex + 1] != ProtocolConstants.magic[1] {
                buffer.removeAll()
                throw ProtocolError.malformedFrame("Invalid magic byte 1")
            }
            
            // Check Version (step 2)
            if buffer.count >= 3 {
                let version = buffer[buffer.startIndex + 2]
                if version != ProtocolConstants.version {
                    buffer.removeAll()
                    throw ProtocolError.unsupportedVersion(version)
                }
            }
            
            // Need at least header (6 bytes) to determine length (step 3)
            if buffer.count < 6 {
                break
            }
            
            let type = buffer[buffer.startIndex + 3]
            let lenHi = UInt16(buffer[buffer.startIndex + 4])
            let lenLo = UInt16(buffer[buffer.startIndex + 5])
            let payloadLen = Int((lenHi << 8) | lenLo)
            
            // Check max length (step 4)
            if payloadLen > ProtocolConstants.maxPayloadLength {
                buffer.removeAll()
                throw ProtocolError.oversizedPayload(payloadLen)
            }
            
            // Check if full frame (6 + N + 4) is buffered (step 5)
            let totalFrameLen = 6 + payloadLen + 4
            if buffer.count < totalFrameLen {
                break
            }
            
            // Check CRC-32 (step 6)
            let frameBody = buffer.subdata(in: buffer.startIndex..<(buffer.startIndex + 6 + payloadLen))
            let computedCrc = Crc32.calculate(frameBody)
            
            let crcOffset = buffer.startIndex + 6 + payloadLen
            let b0 = UInt32(buffer[crcOffset])
            let b1 = UInt32(buffer[crcOffset + 1])
            let b2 = UInt32(buffer[crcOffset + 2])
            let b3 = UInt32(buffer[crcOffset + 3])
            let receivedCrc = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
            
            if computedCrc != receivedCrc {
                buffer.removeAll()
                throw ProtocolError.invalidCrc(expected: receivedCrc, actual: computedCrc)
            }
            
            // Emit frame (step 7)
            let payload = buffer.subdata(in: (buffer.startIndex + 6)..<(buffer.startIndex + 6 + payloadLen))
            frames.append(ProtocolFrame(type: type, payload: payload))
            
            buffer.removeSubrange(buffer.startIndex..<(buffer.startIndex + totalFrameLen))
        }
        
        return frames
    }
    
    public func reset() {
        buffer.removeAll()
    }
    
    public var bufferedCount: Int {
        buffer.count
    }
}
