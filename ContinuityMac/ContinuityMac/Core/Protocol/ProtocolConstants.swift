import Foundation
import CoreBluetooth

public enum ProtocolConstants {
    public static let magic: [UInt8] = [0x43, 0x46] // "CF"
    public static let version: UInt8 = 0x02
    public static let maxPayloadLength: Int = 1024
    public static let maxFrameLength: Int = 6 + maxPayloadLength + 4 // 1034 bytes
    
    // CoreBluetooth GATT UUIDs
    public static let serviceUUID = CBUUID(string: "4F101A2B-3C4D-5E6F-7A8B-9C0D1E2F3A4B")
    public static let writeUUID = CBUUID(string: "4F101A2C-3C4D-5E6F-7A8B-9C0D1E2F3A4B")
    public static let notifyUUID = CBUUID(string: "4F101A2D-3C4D-5E6F-7A8B-9C0D1E2F3A4B")
    public static let cccdUUID = CBUUID(string: "00002902-0000-1000-8000-00805f9b34fb")
    
    // Message Types (§6.1)
    public enum MessageType: UInt8 {
        case keyExchangeInit = 0x01     // M1: Android -> Mac
        case keyExchangeResponse = 0x02 // M2: Mac -> Android
        case androidAuth = 0x03         // M3: Android -> Mac
        case macAuth = 0x04             // M4: Mac -> Android
        case androidConfirm = 0x05      // M5: Android -> Mac
        case macComplete = 0x06         // M6: Mac -> Android
        case error = 0x7F               // Either direction
    }
    
    public static let m1: UInt8 = MessageType.keyExchangeInit.rawValue
    public static let m2: UInt8 = MessageType.keyExchangeResponse.rawValue
    public static let m3: UInt8 = MessageType.androidAuth.rawValue
    public static let m4: UInt8 = MessageType.macAuth.rawValue
    public static let m5: UInt8 = MessageType.androidConfirm.rawValue
    public static let m6: UInt8 = MessageType.macComplete.rawValue
    public static let errorType: UInt8 = MessageType.error.rawValue
    
    // TLV Tags (§6.2 & §7)
    public enum TlvTag: UInt8 {
        case protocolLabel = 0x01
        case protocolVersion = 0x02
        case purpose = 0x03
        case transcriptHashOrKeyExchangeHash = 0x04
        case metadata = 0x05
        
        // Android fields (0x10..0x18)
        case ephA = 0x10
        case nonceA = 0x11
        case idA = 0x12
        case pkA = 0x13
        case nameA = 0x14
        case ipA = 0x15
        case sigA = 0x16
        case macA = 0x17
        case macC = 0x18
        
        // Mac fields (0x20..0x28)
        case ephM = 0x20
        case nonceM = 0x21
        case idM = 0x22
        case pkM = 0x23
        case ipM = 0x25
        case sigM = 0x26
        case macM = 0x27
        case macD = 0x28
        
        // Error
        case errorCode = 0x7E
    }
    
    // Error Codes (§9)
    public enum ErrorCode: UInt8 {
        case malformedMessage = 0x01
        case unsupportedVersion = 0x02
        case authenticationFailed = 0x03
        case busy = 0x04
        case cancelled = 0x05
        case internalError = 0x06
        case notInPairingMode = 0x07
    }
    
    // Crypto lengths
    public static let x25519KeySize = 32
    public static let ed25519PublicKeySize = 32
    public static let ed25519SignatureSize = 64
    public static let hmacSize = 32
    public static let nonceSize = 32
    public static let deviceIdSize = 16
    public static let sessionKeySize = 32
}
