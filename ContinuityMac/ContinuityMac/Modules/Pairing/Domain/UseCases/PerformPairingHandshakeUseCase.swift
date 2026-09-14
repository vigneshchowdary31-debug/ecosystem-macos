import Foundation
import CryptoKit

public protocol PerformPairingHandshakeUseCaseProtocol: Sendable {
    func handleM1(
        session: PairingSession,
        m1: KeyExchangeInitMessage
    ) throws -> ProtocolFrame
    
    func handleM3(
        session: PairingSession,
        m3: AndroidAuthMessage,
        localIdentity: DeviceIdentity
    ) throws -> ProtocolFrame
    
    func handleM5(
        session: PairingSession,
        m5: AndroidConfirmMessage
    ) async throws -> (m6Frame: ProtocolFrame, trustedDevice: TrustedDevice)
}

public final class PerformPairingHandshakeUseCase: PerformPairingHandshakeUseCaseProtocol, @unchecked Sendable {
    @Inject private var cryptoService: CryptoService
    @Inject private var trustedDevicesRepository: TrustedDevicesRepository
    @Inject private var networkProvider: NetworkInterfaceProvider
    
    public init() {}
    
    public func handleM1(
        session: PairingSession,
        m1: KeyExchangeInitMessage
    ) throws -> ProtocolFrame {
        guard m1.ephA.count == ProtocolConstants.x25519KeySize,
              m1.nonceA.count == ProtocolConstants.nonceSize else {
            throw ProtocolError.invalidPeerKey
        }
        
        // 1. Generate fresh local ephemeral key pair and nonce
        let (skM, pkM) = try cryptoService.generateEphemeralKeyPair()
        let nonceM = cryptoService.generateNonce()
        
        // 2. Prevent reflection attack
        guard m1.ephA != pkM && m1.nonceA != nonceM else {
            throw ProtocolError.invalidPeerKey
        }
        
        // 3. Compute key exchange transcript and hash
        let keyExchange = TranscriptBuilder.computeKeyExchange(
            ephA: m1.ephA,
            nonceA: m1.nonceA,
            ephM: pkM,
            nonceM: nonceM
        )
        let keyExchangeHash = TranscriptBuilder.computeKeyExchangeHash(keyExchange: keyExchange)
        let hkdfInfo = TranscriptBuilder.computeHkdfInfo(keyExchangeHash: keyExchangeHash)
        
        // 4. Derive session MAC key K
        let sessionKey = try cryptoService.agreeSessionKey(
            privateKey: skM,
            peerPublicKey: m1.ephA,
            hkdfInfo: hkdfInfo
        )
        
        // 5. Store in session
        session.ephemeralPrivateKey = nil // Wipe private key immediately after agreement (§7.4)
        session.ephemeralPublicKeyM = pkM
        session.nonceM = nonceM
        session.ephemeralPublicKeyA = m1.ephA
        session.nonceA = m1.nonceA
        session.keyExchangeData = keyExchange
        session.sessionMacKey = sessionKey
        session.transition(to: .waitM3)
        
        // 6. Encode M2 response frame
        let m2 = KeyExchangeResponseMessage(ephM: pkM, nonceM: nonceM)
        return ProtocolFrame(type: ProtocolConstants.MessageType.keyExchangeResponse.rawValue, payload: m2.encode())
    }
    
    public func handleM3(
        session: PairingSession,
        m3: AndroidAuthMessage,
        localIdentity: DeviceIdentity
    ) throws -> ProtocolFrame {
        guard session.state == .waitM3,
              let keyExchange = session.keyExchangeData,
              let sessionMacKey = session.sessionMacKey else {
            throw ProtocolError.malformedFrame("Invalid session state for M3")
        }
        
        // 1. Extract local device IDs and public keys
        guard let localUUID = UUID(uuidString: localIdentity.deviceId),
              let localAdvUUID = UUID(uuidString: localIdentity.advertisingIdentifier) else {
            throw ProtocolError.internalError("Invalid local identity UUIDs")
        }
        let idM = withUnsafeBytes(of: localUUID.uuid) { Data($0) }
        let pkM = try cryptoService.getOrCreateLongTermPublicKeyRaw()
        
        // 2. Build full transcript and hash
        let transcript = TranscriptBuilder.computeTranscript(
            keyExchange: keyExchange,
            idA: m3.idA,
            pkA: m3.pkA,
            idM: idM,
            pkM: pkM
        )
        let transcriptHash = TranscriptBuilder.computeTranscriptHash(transcript: transcript)
        
        // 3. Verify Android signature over androidAuthInput
        let androidAuthInput = TranscriptBuilder.computeAuthInput(
            purpose: "android-auth",
            transcriptHash: transcriptHash,
            metadata: m3.metadata()
        )
        let isSigValid = cryptoService.verify(signature: m3.sigA, for: androidAuthInput, publicKey: m3.pkA)
        guard isSigValid else {
            session.transition(to: .failed("Android signature invalid"))
            throw ProtocolError.invalidSignature
        }
        
        // 4. Verify Android MAC in constant time
        let expectedMacA = cryptoService.hmacSha256(key: sessionMacKey, data: androidAuthInput)
        guard cryptoService.constantTimeEquals(expectedMacA, m3.macA) else {
            session.transition(to: .failed("Android MAC invalid"))
            throw ProtocolError.invalidMac
        }
        
        // 5. Store verified Android attributes in session
        let peerUUID = m3.idA.withUnsafeBytes { rawBuffer -> UUID in
            let tuple = rawBuffer.bindMemory(to: uuid_t.self)[0]
            return UUID(uuid: tuple)
        }
        session.peerDeviceId = peerUUID
        session.peerIdentityPublicKey = m3.pkA
        session.peerDeviceName = String(data: m3.nameA, encoding: .utf8) ?? "Android Device"
        if let ipData = m3.ipA {
            if ipData.count == 4 {
                session.peerIpAddress = "\(ipData[0]).\(ipData[1]).\(ipData[2]).\(ipData[3])"
            } else {
                session.peerIpAddress = ipData.map { String(format: "%02x", $0) }.joined()
            }
        }
        session.transcriptHash = transcriptHash
        session.transition(to: .waitM5)
        
        // 6. Generate M4 (MacAuth)
        let ipM = networkProvider.getLocalIPv4AddressBytes()
        let macMetadata = (ipM != nil ? Tlv.encode(tag: ProtocolConstants.TlvTag.ipM.rawValue, value: ipM!) : Data())
        let macAuthInput = TranscriptBuilder.computeAuthInput(
            purpose: "mac-auth",
            transcriptHash: transcriptHash,
            metadata: macMetadata
        )
        let sigM = try cryptoService.sign(data: macAuthInput)
        let macM = cryptoService.hmacSha256(key: sessionMacKey, data: macAuthInput)
        
        let m4 = MacAuthMessage(idM: idM, ipM: ipM, sigM: sigM, macM: macM)
        return ProtocolFrame(type: ProtocolConstants.MessageType.macAuth.rawValue, payload: m4.encode())
    }
    
    public func handleM5(
        session: PairingSession,
        m5: AndroidConfirmMessage
    ) async throws -> (m6Frame: ProtocolFrame, trustedDevice: TrustedDevice) {
        guard session.state == .waitM5,
              let transcriptHash = session.transcriptHash,
              let sessionMacKey = session.sessionMacKey,
              let peerId = session.peerDeviceId,
              let peerPk = session.peerIdentityPublicKey else {
            throw ProtocolError.malformedFrame("Invalid session state for M5")
        }
        
        // 1. Verify macC over android-confirm
        let confirmInput = TranscriptBuilder.computeAuthInput(
            purpose: "android-confirm",
            transcriptHash: transcriptHash,
            metadata: Data()
        )
        let expectedMacC = cryptoService.hmacSha256(key: sessionMacKey, data: confirmInput)
        guard cryptoService.constantTimeEquals(expectedMacC, m5.macC) else {
            session.transition(to: .failed("Android confirm MAC invalid"))
            throw ProtocolError.invalidMac
        }
        
        // 2. Construct and store trusted device record ONLY AFTER M5 verifies (§11 & §13)
        let trustedDevice = TrustedDevice(
            deviceId: peerId.uuidString.lowercased(),
            name: session.peerDeviceName ?? "Android Device",
            publicKeyEd25519: peerPk.base64EncodedString(),
            ipAddress: session.peerIpAddress,
            pairingDate: Date()
        )
        try await trustedDevicesRepository.saveDevice(trustedDevice)
        
        // 3. Generate M6 (MacComplete)
        let completeInput = TranscriptBuilder.computeAuthInput(
            purpose: "mac-complete",
            transcriptHash: transcriptHash,
            metadata: Data()
        )
        let macD = cryptoService.hmacSha256(key: sessionMacKey, data: completeInput)
        let m6 = MacCompleteMessage(macD: macD)
        let m6Frame = ProtocolFrame(type: ProtocolConstants.MessageType.macComplete.rawValue, payload: m6.encode())
        
        // 4. Transition to done and wipe sensitive keys
        session.transition(to: .done)
        session.wipe()
        
        return (m6Frame, trustedDevice)
    }
}
