import Foundation

public struct QrPairingPayload: Equatable {
    public let version: Int
    public let deviceId: String
    public let name: String
    public let advertisingIdentifier: String
    public let publicKeyEd25519: String // Base64url, 43 chars
    public let rawPublicKey: Data       // 32 bytes
    
    public init(
        version: Int = 2,
        deviceId: String,
        name: String,
        advertisingIdentifier: String,
        publicKeyEd25519: String,
        rawPublicKey: Data
    ) {
        self.version = version
        self.deviceId = deviceId.lowercased()
        self.name = name
        self.advertisingIdentifier = advertisingIdentifier.lowercased()
        self.publicKeyEd25519 = publicKeyEd25519
        self.rawPublicKey = rawPublicKey
    }
    
    // MARK: - Generation (§2.2)
    public static func generate(
        deviceId: String,
        name: String,
        advertisingIdentifier: String,
        rawPublicKey: Data
    ) -> String {
        let pk = base64url(rawPublicKey)
        let truncatedName = truncateUtf8(name, maxBytes: 128)
        let encodedName = percentEncode(truncatedName)
        let idLower = deviceId.lowercased()
        let advLower = advertisingIdentifier.lowercased()
        
        return "connectflow://pair?v=2&id=\(idLower)&name=\(encodedName)&adv=\(advLower)&pk=\(pk)"
    }
    
    // MARK: - Parsing (§2.3)
    public static func parse(_ uriString: String) throws -> QrPairingPayload {
        if uriString.hasPrefix("identity_continuity:") {
            throw QrParseError.legacyV1Rejected
        }
        guard uriString.hasPrefix("connectflow://pair?") else {
            throw QrParseError.invalidScheme
        }
        guard uriString.count <= 512 else {
            throw QrParseError.tooLong
        }
        for scalar in uriString.unicodeScalars {
            guard scalar.value >= 0x21 && scalar.value <= 0x7E else {
                throw QrParseError.invalidCharacters
            }
        }
        
        let queryPart = String(uriString.dropFirst("connectflow://pair?".count))
        let pairs = queryPart.split(separator: "&", omittingEmptySubsequences: false)
        var dict = [String: String]()
        
        for pair in pairs {
            let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard kv.count == 2 else {
                throw QrParseError.malformedQuery
            }
            let key = String(kv[0])
            let val = String(kv[1])
            guard key.range(of: "^[a-z]{1,8}$", options: .regularExpression) != nil else {
                throw QrParseError.invalidKey(key)
            }
            if dict[key] != nil {
                throw QrParseError.duplicateKey(key)
            }
            dict[key] = val
        }
        
        // Check version
        guard let vStr = dict["v"], vStr.range(of: "^[1-9][0-9]{0,2}$", options: .regularExpression) != nil else {
            throw QrParseError.invalidVersion
        }
        guard vStr == "2" else {
            throw QrParseError.unsupportedVersion(vStr)
        }
        
        // Exact keys
        let requiredKeys = Set(["v", "id", "name", "adv", "pk"])
        guard Set(dict.keys) == requiredKeys else {
            throw QrParseError.invalidKeys
        }
        
        guard let idStr = dict["id"], UUID(uuidString: idStr) != nil else {
            throw QrParseError.invalidUuid("id")
        }
        guard let advStr = dict["adv"], UUID(uuidString: advStr) != nil else {
            throw QrParseError.invalidUuid("adv")
        }
        
        guard let nameRaw = dict["name"], let decodedName = percentDecode(nameRaw), !decodedName.isEmpty else {
            throw QrParseError.invalidName
        }
        
        guard let pkStr = dict["pk"], pkStr.count == 43, let pkData = decodeBase64url(pkStr), pkData.count == 32 else {
            throw QrParseError.invalidPublicKey
        }
        
        // Canonical check: re-encoding must produce same string
        guard base64url(pkData) == pkStr else {
            throw QrParseError.nonCanonicalBase64
        }
        
        return QrPairingPayload(
            version: 2,
            deviceId: idStr,
            name: decodedName,
            advertisingIdentifier: advStr,
            publicKeyEd25519: pkStr,
            rawPublicKey: pkData
        )
    }
    
    // MARK: - Helpers
    public static func base64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
    
    public static func decodeBase64url(_ string: String) -> Data? {
        var base64 = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 {
            base64.append("=")
        }
        return Data(base64Encoded: base64)
    }
    
    public static func percentEncode(_ string: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+?")
        return string.addingPercentEncoding(withAllowedCharacters: allowed) ?? string
    }
    
    public static func percentDecode(_ string: String) -> String? {
        string.removingPercentEncoding
    }
    
    public static func truncateUtf8(_ string: String, maxBytes: Int) -> String {
        var count = 0
        var result = ""
        for char in string {
            let charBytes = String(char).utf8.count
            if count + charBytes > maxBytes {
                break
            }
            result.append(char)
            count += charBytes
        }
        return result
    }
}

public enum QrParseError: Error, LocalizedError, Equatable {
    case legacyV1Rejected
    case invalidScheme
    case tooLong
    case invalidCharacters
    case malformedQuery
    case invalidKey(String)
    case duplicateKey(String)
    case invalidVersion
    case unsupportedVersion(String)
    case invalidKeys
    case invalidUuid(String)
    case invalidName
    case invalidPublicKey
    case nonCanonicalBase64
    
    public var errorDescription: String? {
        switch self {
        case .legacyV1Rejected: return "Legacy v1 QR code rejected. Please update ConnectFlow."
        case .invalidScheme: return "Invalid QR code: missing connectflow://pair? scheme"
        case .tooLong: return "QR code payload exceeds 512 characters"
        case .invalidCharacters: return "QR code contains non-printable ASCII characters"
        case .malformedQuery: return "Malformed query parameters in QR code"
        case .invalidKey(let k): return "Invalid query parameter key: \(k)"
        case .duplicateKey(let k): return "Duplicate query parameter key: \(k)"
        case .invalidVersion: return "Invalid version parameter format"
        case .unsupportedVersion(let v): return "Unsupported protocol version: \(v)"
        case .invalidKeys: return "Invalid or missing keys in QR payload"
        case .invalidUuid(let f): return "Invalid UUID for \(f)"
        case .invalidName: return "Invalid or empty device name"
        case .invalidPublicKey: return "Public key must be 43-character base64url encoding 32 bytes"
        case .nonCanonicalBase64: return "Public key is not canonical Base64url"
        }
    }
}
