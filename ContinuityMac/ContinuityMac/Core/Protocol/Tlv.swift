import Foundation

public struct TlvItem: Equatable {
    public let tag: UInt8
    public let value: Data
    
    public init(tag: UInt8, value: Data) {
        self.tag = tag
        self.value = value
    }
}

public enum Tlv {
    public static func encode(tag: UInt8, value: Data) -> Data {
        let count = value.count
        var out = Data([tag, UInt8((count >> 8) & 0xFF), UInt8(count & 0xFF)])
        out.append(value)
        return out
    }
    
    public static func decodeItems(from data: Data) throws -> [TlvItem] {
        var items = [TlvItem]()
        var offset = 0
        let total = data.count
        
        while offset < total {
            guard offset + 3 <= total else {
                throw ProtocolError.malformedTlv("Truncated TLV header at offset \(offset)")
            }
            let tag = data[data.startIndex + offset]
            let lenHi = UInt16(data[data.startIndex + offset + 1])
            let lenLo = UInt16(data[data.startIndex + offset + 2])
            let length = Int((lenHi << 8) | lenLo)
            offset += 3
            
            guard offset + length <= total else {
                throw ProtocolError.malformedTlv("Truncated TLV value for tag 0x\(String(format: "%02X", tag))")
            }
            let value = data.subdata(in: (data.startIndex + offset)..<(data.startIndex + offset + length))
            offset += length
            items.append(TlvItem(tag: tag, value: value))
        }
        
        return items
    }
}

public enum ProtocolError: Error, LocalizedError, Equatable {
    case malformedTlv(String)
    case malformedFrame(String)
    case unsupportedVersion(UInt8)
    case invalidCrc(expected: UInt32, actual: UInt32)
    case oversizedPayload(Int)
    case unexpectedMessageType(UInt8)
    case missingRequiredField(UInt8)
    case invalidFieldLength(tag: UInt8, expected: Int, actual: Int)
    case invalidSignature
    case invalidMac
    case invalidPeerKey
    case wrongDeviceId
    case timeout
    case sessionCancelled
    case internalError(String)
    
    public var errorDescription: String? {
        switch self {
        case .malformedTlv(let msg): return "Malformed TLV: \(msg)"
        case .malformedFrame(let msg): return "Malformed Frame: \(msg)"
        case .unsupportedVersion(let v): return "Unsupported protocol version: \(v)"
        case .invalidCrc(let exp, let act): return "CRC mismatch: expected 0x\(String(format: "%08X", exp)), got 0x\(String(format: "%08X", act))"
        case .oversizedPayload(let len): return "Payload exceeds maximum allowed size (1024): \(len)"
        case .unexpectedMessageType(let t): return "Unexpected message type: 0x\(String(format: "%02X", t))"
        case .missingRequiredField(let tag): return "Missing required TLV tag 0x\(String(format: "%02X", tag))"
        case .invalidFieldLength(let tag, let exp, let act): return "Invalid field length for tag 0x\(String(format: "%02X", tag)): expected \(exp), got \(act)"
        case .invalidSignature: return "Ed25519 signature verification failed"
        case .invalidMac: return "HMAC session confirmation failed"
        case .invalidPeerKey: return "Peer ephemeral key is invalid"
        case .wrongDeviceId: return "Device ID does not match expected identity"
        case .timeout: return "Handshake timed out"
        case .sessionCancelled: return "Session was cancelled"
        case .internalError(let msg): return "Internal protocol error: \(msg)"
        }
    }
}
