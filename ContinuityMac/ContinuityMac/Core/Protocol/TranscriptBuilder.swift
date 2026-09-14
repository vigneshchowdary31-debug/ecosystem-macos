import Foundation
import CryptoKit

public enum TranscriptBuilder {
    public static let header: Data = {
        Tlv.encode(tag: ProtocolConstants.TlvTag.protocolLabel.rawValue, value: Data("ConnectFlow-Pairing".utf8))
        + Tlv.encode(tag: ProtocolConstants.TlvTag.protocolVersion.rawValue, value: Data([ProtocolConstants.version]))
    }()
    
    public static func computeKeyExchange(ephA: Data, nonceA: Data, ephM: Data, nonceM: Data) -> Data {
        header
        + Tlv.encode(tag: ProtocolConstants.TlvTag.ephA.rawValue, value: ephA)
        + Tlv.encode(tag: ProtocolConstants.TlvTag.nonceA.rawValue, value: nonceA)
        + Tlv.encode(tag: ProtocolConstants.TlvTag.ephM.rawValue, value: ephM)
        + Tlv.encode(tag: ProtocolConstants.TlvTag.nonceM.rawValue, value: nonceM)
    }
    
    public static func computeKeyExchangeHash(keyExchange: Data) -> Data {
        Data(SHA256.hash(data: keyExchange))
    }
    
    public static func computeHkdfInfo(keyExchangeHash: Data) -> Data {
        header
        + Tlv.encode(tag: ProtocolConstants.TlvTag.purpose.rawValue, value: Data("pairing-mac-key".utf8))
        + Tlv.encode(tag: ProtocolConstants.TlvTag.transcriptHashOrKeyExchangeHash.rawValue, value: keyExchangeHash)
    }
    
    public static func computeTranscript(
        keyExchange: Data,
        idA: Data,
        pkA: Data,
        idM: Data,
        pkM: Data
    ) -> Data {
        keyExchange
        + Tlv.encode(tag: ProtocolConstants.TlvTag.idA.rawValue, value: idA)
        + Tlv.encode(tag: ProtocolConstants.TlvTag.pkA.rawValue, value: pkA)
        + Tlv.encode(tag: ProtocolConstants.TlvTag.idM.rawValue, value: idM)
        + Tlv.encode(tag: ProtocolConstants.TlvTag.pkM.rawValue, value: pkM)
    }
    
    public static func computeTranscriptHash(transcript: Data) -> Data {
        Data(SHA256.hash(data: transcript))
    }
    
    public static func computeAndroidAuthMetadata(deviceNameBytes: Data, ipAddressBytes: Data) -> Data {
        Tlv.encode(tag: ProtocolConstants.TlvTag.nameA.rawValue, value: deviceNameBytes)
        + Tlv.encode(tag: ProtocolConstants.TlvTag.ipA.rawValue, value: ipAddressBytes)
    }
    
    public static func computeMacAuthMetadata(ipAddressBytes: Data) -> Data {
        Tlv.encode(tag: ProtocolConstants.TlvTag.ipM.rawValue, value: ipAddressBytes)
    }
    
    public static func computeAuthInput(purpose: String, transcriptHash: Data, metadata: Data) -> Data {
        header
        + Tlv.encode(tag: ProtocolConstants.TlvTag.purpose.rawValue, value: Data(purpose.utf8))
        + Tlv.encode(tag: ProtocolConstants.TlvTag.transcriptHashOrKeyExchangeHash.rawValue, value: transcriptHash)
        + Tlv.encode(tag: ProtocolConstants.TlvTag.metadata.rawValue, value: metadata)
    }
    
    // Convenience aliases
    public static func buildHeader() -> Data { header }
    public static func buildKeyExchange(
        androidEphemeralPublic: Data,
        androidNonce: Data,
        macEphemeralPublic: Data,
        macNonce: Data
    ) -> Data {
        computeKeyExchange(ephA: androidEphemeralPublic, nonceA: androidNonce, ephM: macEphemeralPublic, nonceM: macNonce)
    }
    public static func buildHkdfInfo(keyExchangeBytes: Data) -> Data {
        computeHkdfInfo(keyExchangeHash: computeKeyExchangeHash(keyExchange: keyExchangeBytes))
    }
    public static func buildTranscript(
        keyExchangeBytes: Data,
        androidDeviceIdBytes: Data,
        androidIdentityPublic: Data,
        macDeviceIdBytes: Data,
        macIdentityPublic: Data
    ) -> Data {
        computeTranscript(keyExchange: keyExchangeBytes, idA: androidDeviceIdBytes, pkA: androidIdentityPublic, idM: macDeviceIdBytes, pkM: macIdentityPublic)
    }
    public static func buildAndroidAuthMetadata(deviceNameBytes: Data, ipAddressBytes: Data) -> Data {
        computeAndroidAuthMetadata(deviceNameBytes: deviceNameBytes, ipAddressBytes: ipAddressBytes)
    }
    public static func buildMacAuthMetadata(ipAddressBytes: Data) -> Data {
        computeMacAuthMetadata(ipAddressBytes: ipAddressBytes)
    }
    public static func buildAuthInput(purpose: String, transcriptBytes: Data, metadata: Data) -> Data {
        computeAuthInput(purpose: purpose, transcriptHash: computeTranscriptHash(transcript: transcriptBytes), metadata: metadata)
    }
}
