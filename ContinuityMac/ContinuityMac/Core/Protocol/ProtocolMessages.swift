import Foundation

// MARK: - M1: KEY_EXCHANGE_INIT (Android -> Mac)
public struct KeyExchangeInitMessage: Equatable {
    public let ephA: Data    // 32 bytes
    public let nonceA: Data  // 32 bytes
    
    public init(ephA: Data, nonceA: Data) {
        self.ephA = ephA
        self.nonceA = nonceA
    }
    
    public func encode() -> Data {
        Tlv.encode(tag: ProtocolConstants.TlvTag.ephA.rawValue, value: ephA)
        + Tlv.encode(tag: ProtocolConstants.TlvTag.nonceA.rawValue, value: nonceA)
    }
    
    public static func decode(from payload: Data) throws -> KeyExchangeInitMessage {
        let items = try Tlv.decodeItems(from: payload)
        guard items.count == 2 else {
            throw ProtocolError.malformedTlv("M1 must contain exactly 2 TLVs, got \(items.count)")
        }
        guard items[0].tag == ProtocolConstants.TlvTag.ephA.rawValue, items[0].value.count == ProtocolConstants.x25519KeySize else {
            throw ProtocolError.invalidFieldLength(tag: ProtocolConstants.TlvTag.ephA.rawValue, expected: ProtocolConstants.x25519KeySize, actual: items[0].value.count)
        }
        guard items[1].tag == ProtocolConstants.TlvTag.nonceA.rawValue, items[1].value.count == ProtocolConstants.nonceSize else {
            throw ProtocolError.invalidFieldLength(tag: ProtocolConstants.TlvTag.nonceA.rawValue, expected: ProtocolConstants.nonceSize, actual: items[1].value.count)
        }
        return KeyExchangeInitMessage(ephA: items[0].value, nonceA: items[1].value)
    }
}

// MARK: - M2: KEY_EXCHANGE_RESPONSE (Mac -> Android)
public struct KeyExchangeResponseMessage: Equatable {
    public let ephM: Data    // 32 bytes
    public let nonceM: Data  // 32 bytes
    
    public init(ephM: Data, nonceM: Data) {
        self.ephM = ephM
        self.nonceM = nonceM
    }
    
    public func encode() -> Data {
        Tlv.encode(tag: ProtocolConstants.TlvTag.ephM.rawValue, value: ephM)
        + Tlv.encode(tag: ProtocolConstants.TlvTag.nonceM.rawValue, value: nonceM)
    }
    
    public static func decode(from payload: Data) throws -> KeyExchangeResponseMessage {
        let items = try Tlv.decodeItems(from: payload)
        guard items.count == 2 else {
            throw ProtocolError.malformedTlv("M2 must contain exactly 2 TLVs, got \(items.count)")
        }
        guard items[0].tag == ProtocolConstants.TlvTag.ephM.rawValue, items[0].value.count == ProtocolConstants.x25519KeySize else {
            throw ProtocolError.invalidFieldLength(tag: ProtocolConstants.TlvTag.ephM.rawValue, expected: ProtocolConstants.x25519KeySize, actual: items[0].value.count)
        }
        guard items[1].tag == ProtocolConstants.TlvTag.nonceM.rawValue, items[1].value.count == ProtocolConstants.nonceSize else {
            throw ProtocolError.invalidFieldLength(tag: ProtocolConstants.TlvTag.nonceM.rawValue, expected: ProtocolConstants.nonceSize, actual: items[1].value.count)
        }
        return KeyExchangeResponseMessage(ephM: items[0].value, nonceM: items[1].value)
    }
}

// MARK: - M3: ANDROID_AUTH (Android -> Mac)
public struct AndroidAuthMessage: Equatable {
    public let idA: Data            // 16 bytes UUID
    public let pkA: Data            // 32 bytes Ed25519 public key
    public let nameA: Data          // 1-128 bytes UTF-8
    public let ipA: Data?           // 4 or 16 bytes (optional)
    public let sigA: Data           // 64 bytes Ed25519 signature
    public let macA: Data           // 32 bytes HMAC
    
    public init(idA: Data, pkA: Data, nameA: Data, ipA: Data?, sigA: Data, macA: Data) {
        self.idA = idA
        self.pkA = pkA
        self.nameA = nameA
        self.ipA = ipA
        self.sigA = sigA
        self.macA = macA
    }
    
    public func metadata() -> Data {
        var out = Tlv.encode(tag: ProtocolConstants.TlvTag.nameA.rawValue, value: nameA)
        if let ip = ipA {
            out.append(Tlv.encode(tag: ProtocolConstants.TlvTag.ipA.rawValue, value: ip))
        }
        return out
    }
    
    public func encode() -> Data {
        var out = Tlv.encode(tag: ProtocolConstants.TlvTag.idA.rawValue, value: idA)
        out.append(Tlv.encode(tag: ProtocolConstants.TlvTag.pkA.rawValue, value: pkA))
        out.append(metadata())
        out.append(Tlv.encode(tag: ProtocolConstants.TlvTag.sigA.rawValue, value: sigA))
        out.append(Tlv.encode(tag: ProtocolConstants.TlvTag.macA.rawValue, value: macA))
        return out
    }
    
    public static func decode(from payload: Data) throws -> AndroidAuthMessage {
        let items = try Tlv.decodeItems(from: payload)
        guard items.count == 5 || items.count == 6 else {
            throw ProtocolError.malformedTlv("M3 must contain 5 or 6 TLVs, got \(items.count)")
        }
        
        var index = 0
        // idA (16)
        guard items[index].tag == ProtocolConstants.TlvTag.idA.rawValue, items[index].value.count == ProtocolConstants.deviceIdSize else {
            throw ProtocolError.invalidFieldLength(tag: ProtocolConstants.TlvTag.idA.rawValue, expected: ProtocolConstants.deviceIdSize, actual: items[index].value.count)
        }
        let idA = items[index].value
        index += 1
        
        // pkA (32)
        guard items[index].tag == ProtocolConstants.TlvTag.pkA.rawValue, items[index].value.count == ProtocolConstants.ed25519PublicKeySize else {
            throw ProtocolError.invalidFieldLength(tag: ProtocolConstants.TlvTag.pkA.rawValue, expected: ProtocolConstants.ed25519PublicKeySize, actual: items[index].value.count)
        }
        let pkA = items[index].value
        index += 1
        
        // nameA (1-128)
        guard items[index].tag == ProtocolConstants.TlvTag.nameA.rawValue, items[index].value.count >= 1 && items[index].value.count <= 128 else {
            throw ProtocolError.malformedTlv("Invalid nameA length: \(items[index].value.count)")
        }
        guard String(data: items[index].value, encoding: .utf8) != nil else {
            throw ProtocolError.malformedTlv("Invalid UTF-8 in nameA")
        }
        let nameA = items[index].value
        index += 1
        
        // ipA (optional, 4 or 16 bytes)
        var ipA: Data? = nil
        if items[index].tag == ProtocolConstants.TlvTag.ipA.rawValue {
            let ipCount = items[index].value.count
            guard ipCount == 4 || ipCount == 16 else {
                throw ProtocolError.malformedTlv("Invalid ipA length: \(ipCount)")
            }
            ipA = items[index].value
            index += 1
        }
        
        // sigA (64)
        guard index < items.count, items[index].tag == ProtocolConstants.TlvTag.sigA.rawValue, items[index].value.count == ProtocolConstants.ed25519SignatureSize else {
            throw ProtocolError.invalidFieldLength(tag: ProtocolConstants.TlvTag.sigA.rawValue, expected: ProtocolConstants.ed25519SignatureSize, actual: index < items.count ? items[index].value.count : -1)
        }
        let sigA = items[index].value
        index += 1
        
        // macA (32)
        guard index < items.count, items[index].tag == ProtocolConstants.TlvTag.macA.rawValue, items[index].value.count == ProtocolConstants.hmacSize else {
            throw ProtocolError.invalidFieldLength(tag: ProtocolConstants.TlvTag.macA.rawValue, expected: ProtocolConstants.hmacSize, actual: index < items.count ? items[index].value.count : -1)
        }
        let macA = items[index].value
        
        return AndroidAuthMessage(idA: idA, pkA: pkA, nameA: nameA, ipA: ipA, sigA: sigA, macA: macA)
    }
}

// MARK: - M4: MAC_AUTH (Mac -> Android)
public struct MacAuthMessage: Equatable {
    public let idM: Data            // 16 bytes UUID
    public let ipM: Data?           // 4 or 16 bytes (optional)
    public let sigM: Data           // 64 bytes Ed25519 signature
    public let macM: Data           // 32 bytes HMAC
    
    public init(idM: Data, ipM: Data?, sigM: Data, macM: Data) {
        self.idM = idM
        self.ipM = ipM
        self.sigM = sigM
        self.macM = macM
    }
    
    public func metadata() -> Data {
        if let ip = ipM {
            return Tlv.encode(tag: ProtocolConstants.TlvTag.ipM.rawValue, value: ip)
        }
        return Data()
    }
    
    public func encode() -> Data {
        var out = Tlv.encode(tag: ProtocolConstants.TlvTag.idM.rawValue, value: idM)
        out.append(metadata())
        out.append(Tlv.encode(tag: ProtocolConstants.TlvTag.sigM.rawValue, value: sigM))
        out.append(Tlv.encode(tag: ProtocolConstants.TlvTag.macM.rawValue, value: macM))
        return out
    }
    
    public static func decode(from payload: Data) throws -> MacAuthMessage {
        let items = try Tlv.decodeItems(from: payload)
        guard items.count == 3 || items.count == 4 else {
            throw ProtocolError.malformedTlv("M4 must contain 3 or 4 TLVs, got \(items.count)")
        }
        
        var index = 0
        // idM (16)
        guard items[index].tag == ProtocolConstants.TlvTag.idM.rawValue, items[index].value.count == ProtocolConstants.deviceIdSize else {
            throw ProtocolError.invalidFieldLength(tag: ProtocolConstants.TlvTag.idM.rawValue, expected: ProtocolConstants.deviceIdSize, actual: items[index].value.count)
        }
        let idM = items[index].value
        index += 1
        
        // ipM (optional, 4 or 16)
        var ipM: Data? = nil
        if items[index].tag == ProtocolConstants.TlvTag.ipM.rawValue {
            let ipCount = items[index].value.count
            guard ipCount == 4 || ipCount == 16 else {
                throw ProtocolError.malformedTlv("Invalid ipM length: \(ipCount)")
            }
            ipM = items[index].value
            index += 1
        }
        
        // sigM (64)
        guard index < items.count, items[index].tag == ProtocolConstants.TlvTag.sigM.rawValue, items[index].value.count == ProtocolConstants.ed25519SignatureSize else {
            throw ProtocolError.invalidFieldLength(tag: ProtocolConstants.TlvTag.sigM.rawValue, expected: ProtocolConstants.ed25519SignatureSize, actual: index < items.count ? items[index].value.count : -1)
        }
        let sigM = items[index].value
        index += 1
        
        // macM (32)
        guard index < items.count, items[index].tag == ProtocolConstants.TlvTag.macM.rawValue, items[index].value.count == ProtocolConstants.hmacSize else {
            throw ProtocolError.invalidFieldLength(tag: ProtocolConstants.TlvTag.macM.rawValue, expected: ProtocolConstants.hmacSize, actual: index < items.count ? items[index].value.count : -1)
        }
        let macM = items[index].value
        
        return MacAuthMessage(idM: idM, ipM: ipM, sigM: sigM, macM: macM)
    }
}

// MARK: - M5: ANDROID_CONFIRM (Android -> Mac)
public struct AndroidConfirmMessage: Equatable {
    public let macC: Data // 32 bytes
    
    public init(macC: Data) {
        self.macC = macC
    }
    
    public func encode() -> Data {
        Tlv.encode(tag: ProtocolConstants.TlvTag.macC.rawValue, value: macC)
    }
    
    public static func decode(from payload: Data) throws -> AndroidConfirmMessage {
        let items = try Tlv.decodeItems(from: payload)
        guard items.count == 1, items[0].tag == ProtocolConstants.TlvTag.macC.rawValue, items[0].value.count == ProtocolConstants.hmacSize else {
            throw ProtocolError.malformedTlv("M5 must contain exactly 1 TLV of 32 bytes")
        }
        return AndroidConfirmMessage(macC: items[0].value)
    }
}

// MARK: - M6: MAC_COMPLETE (Mac -> Android)
public struct MacCompleteMessage: Equatable {
    public let macD: Data // 32 bytes
    
    public init(macD: Data) {
        self.macD = macD
    }
    
    public func encode() -> Data {
        Tlv.encode(tag: ProtocolConstants.TlvTag.macD.rawValue, value: macD)
    }
    
    public static func decode(from payload: Data) throws -> MacCompleteMessage {
        let items = try Tlv.decodeItems(from: payload)
        guard items.count == 1, items[0].tag == ProtocolConstants.TlvTag.macD.rawValue, items[0].value.count == ProtocolConstants.hmacSize else {
            throw ProtocolError.malformedTlv("M6 must contain exactly 1 TLV of 32 bytes")
        }
        return MacCompleteMessage(macD: items[0].value)
    }
}

// MARK: - ERROR
public struct ErrorMessage: Equatable {
    public let errorCode: ProtocolConstants.ErrorCode
    
    public init(errorCode: ProtocolConstants.ErrorCode) {
        self.errorCode = errorCode
    }
    
    public func encode() -> Data {
        Tlv.encode(tag: ProtocolConstants.TlvTag.errorCode.rawValue, value: Data([errorCode.rawValue]))
    }
    
    public static func decode(from payload: Data) throws -> ErrorMessage {
        let items = try Tlv.decodeItems(from: payload)
        guard items.count == 1, items[0].tag == ProtocolConstants.TlvTag.errorCode.rawValue, items[0].value.count == 1 else {
            throw ProtocolError.malformedTlv("ERROR must contain 1 TLV of 1 byte")
        }
        let code = ProtocolConstants.ErrorCode(rawValue: items[0].value[0]) ?? .internalError
        return ErrorMessage(errorCode: code)
    }
}

// MARK: - Namespace
public enum ProtocolMessages {
    public typealias M1 = KeyExchangeInitMessage
    public typealias M2 = KeyExchangeResponseMessage
    public typealias M3 = AndroidAuthMessage
    public typealias M4 = MacAuthMessage
    public typealias M5 = AndroidConfirmMessage
    public typealias M6 = MacCompleteMessage
    public typealias ErrorMsg = ErrorMessage
}

