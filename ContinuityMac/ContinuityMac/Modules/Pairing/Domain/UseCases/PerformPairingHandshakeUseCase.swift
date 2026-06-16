import Foundation
import Darwin
import CryptoKit

public protocol PerformPairingHandshakeUseCaseProtocol {
    /// Executes the cryptographic authentication handshake upon receiving Android's challenge.
    /// - Parameters:
    ///   - authPayload: Incoming auth packet string.
    /// - Returns: The authentication response string to notify Android with, or nil if verification fails.
    func execute(authPayloadString: String) async throws -> String?
}

@MainActor
public final class PerformPairingHandshakeUseCase: PerformPairingHandshakeUseCaseProtocol {
    @Inject private var cryptoService: CryptoService
    @Inject private var secureStorage: SecureStorage
    @Inject private var trustedDevicesRepository: TrustedDevicesRepository
    
    public init() {}
    
    public func execute(authPayloadString: String) async throws -> String? {
        let parts = authPayloadString.split(separator: ":")
        guard parts.count >= 6, parts[0] == "auth" else {
            return nil
        }
        
        let peerChallengeStr = String(parts[1])
        let peerSignatureStr = String(parts[2])
        let peerPublicKeyStr = String(parts[3])
        let peerSessionProofStr = String(parts[4])
        let peerIpAddressStr = String(parts[5])
        
        // 1. Verify Ed25519 signature
        let challengeData: Data
        if let decoded = Data(base64Encoded: peerChallengeStr) {
            challengeData = decoded
        } else {
            challengeData = Data(peerChallengeStr.utf8)
        }
        
        let isSigValid = cryptoService.verifyEd25519Signature(
            on: challengeData,
            signatureBase64: peerSignatureStr,
            publicKeyEd25519Base64: peerPublicKeyStr
        )
        guard isSigValid else {
            return nil
        }
        
        // 2. Verify Session Proof HMAC
        guard let sessionKey = cryptoService.activeSessionKey else {
            return nil
        }
        
        let expectedProof = try cryptoService.calculateHmacProof(for: challengeData, using: sessionKey)
        guard expectedProof == peerSessionProofStr else {
            return nil
        }
        
        // 3. Extract identity metadata or construct deterministic placeholders
        let rawDeviceId = parts.count >= 7 ? String(parts[6]) : ""
        let rawName = parts.count >= 8 ? String(parts[7]) : ""
        let rawAdvertisingIdentifier = parts.count >= 9 ? String(parts[8]) : ""
        
        let deviceId = !rawDeviceId.isEmpty ? rawDeviceId : generateDeterministicUUID(from: peerPublicKeyStr + "-deviceId")
        let name = !rawName.isEmpty ? rawName : "Android-\(String(peerPublicKeyStr.suffix(6)))"
        let advertisingIdentifier = !rawAdvertisingIdentifier.isEmpty ? rawAdvertisingIdentifier : generateDeterministicUUID(from: peerPublicKeyStr + "-advId")
        
        // 4. Create trusted device record and register
        let trustedDevice = TrustedDevice(
            deviceId: deviceId,
            name: name,
            publicKeyEd25519: peerPublicKeyStr,
            advertisingIdentifier: advertisingIdentifier,
            ipAddress: peerIpAddressStr,
            pairingDate: Date()
        )
        try await trustedDevicesRepository.saveDevice(trustedDevice)
        
        // 5. Generate macOS Challenge, sign it, and generate session proof
        let macChallenge = cryptoService.generateRandomChallenge()
        let macSignature = try cryptoService.signChallenge(macChallenge)
        let macSessionProof = try cryptoService.calculateHmacProof(for: macChallenge, using: sessionKey)
        
        let macChallengeBase64 = macChallenge.base64EncodedString()
        let macIpAddress = getLocalIPAddress()
        
        // Response format: auth_resp:<macChallenge>:<macSignature>:<macSessionProof>:<macIpAddress>
        return "auth_resp:\(macChallengeBase64):\(macSignature):\(macSessionProof):\(macIpAddress)"
    }
    
    private func getLocalIPAddress() -> String {
        var address = "127.0.0.1"
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0 else { return address }
        defer { freeifaddrs(ifaddr) }
        
        var ptr = ifaddr
        while ptr != nil {
            defer { ptr = ptr?.pointee.ifa_next }
            guard let interface = ptr?.pointee else { continue }
            let addrFamily = interface.ifa_addr.pointee.sa_family
            
            if addrFamily == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name == "en0" || name == "en1" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    let len = socklen_t(interface.ifa_addr.pointee.sa_len)
                    if getnameinfo(interface.ifa_addr, len, &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                        address = String(cString: hostname)
                        break
                    }
                }
            }
        }
        return address
    }
    
    private func generateDeterministicUUID(from input: String) -> String {
        let inputData = Data(input.utf8)
        let hash = CryptoKit.SHA256.hash(data: inputData)
        var bytes = Array(hash.prefix(16))
        
        // Version 5 UUID formatting: set version bits to 5, variant bits to 0x80
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        )).uuidString
    }
}
