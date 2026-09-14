import Testing
import Foundation
import Combine
import CryptoKit
@testable import ContinuityMac

// MARK: - Mocks for Pairing Tests
@MainActor
private final class MockBleAdvertiser: BleAdvertiser {
    var bluetoothStatePublisher: AnyPublisher<BluetoothState, Never> {
        bluetoothStateSubject.eraseToAnyPublisher()
    }
    var isAdvertisingPublisher: AnyPublisher<Bool, Never> {
        isAdvertisingSubject.eraseToAnyPublisher()
    }
    var subscribedCentralsCountPublisher: AnyPublisher<Int, Never> {
        subscribedCentralsSubject.eraseToAnyPublisher()
    }
    var clientFramePublisher: AnyPublisher<ClientFrameEvent, Never> {
        clientFrameSubject.eraseToAnyPublisher()
    }
    var centralEventPublisher: AnyPublisher<CentralEvent, Never> {
        centralEventSubject.eraseToAnyPublisher()
    }
    var errorPublisher: AnyPublisher<Error, Never> {
        errorSubject.eraseToAnyPublisher()
    }
    var receivedWriteMessagePublisher: AnyPublisher<String, Never> {
        receivedWriteSubject.eraseToAnyPublisher()
    }
    
    private let bluetoothStateSubject = CurrentValueSubject<BluetoothState, Never>(.poweredOn)
    private let isAdvertisingSubject = CurrentValueSubject<Bool, Never>(false)
    private let subscribedCentralsSubject = CurrentValueSubject<Int, Never>(0)
    private let clientFrameSubject = PassthroughSubject<ClientFrameEvent, Never>()
    private let centralEventSubject = PassthroughSubject<CentralEvent, Never>()
    private let errorSubject = PassthroughSubject<Error, Never>()
    private let receivedWriteSubject = PassthroughSubject<String, Never>()
    
    var isAdvertising: Bool {
        isAdvertisingSubject.value
    }
    
    var sentFrames = [(centralId: UUID, frame: ProtocolFrame)]()
    
    func startAdvertising(serviceUUIDString: String, advertisingIdentifier: String, deviceName: String) {
        isAdvertisingSubject.send(true)
    }
    
    func stopAdvertising() {
        isAdvertisingSubject.send(false)
    }
    
    func sendFrame(_ frame: ProtocolFrame, to centralId: UUID) {
        sentFrames.append((centralId: centralId, frame: frame))
    }
    
    func sendNotification(message: String) {
        receivedWriteSubject.send(message)
    }
    
    func simulateCentralConnected(_ id: UUID) {
        subscribedCentralsSubject.send(subscribedCentralsSubject.value + 1)
        centralEventSubject.send(.subscribed(id))
    }
    
    func simulateCentralDisconnected(_ id: UUID) {
        subscribedCentralsSubject.send(max(0, subscribedCentralsSubject.value - 1))
        centralEventSubject.send(.unsubscribed(id))
    }
    
    func simulateFrameReceived(_ frame: ProtocolFrame, from centralId: UUID) {
        clientFrameSubject.send(ClientFrameEvent(centralId: centralId, frame: frame))
    }
}

@MainActor
private final class MockIdentityManager: IdentityManager {
    let keyPair = Curve25519.Signing.PrivateKey()
    
    func getIdentity() async throws -> DeviceIdentity {
        DeviceIdentity(
            deviceId: "00112233-4455-6677-8899-aabbccddeeff",
            name: "Mock MacBook Pro",
            advertisingIdentifier: "12345678-1234-1234-1234-123456789abc",
            publicKeyEd25519: keyPair.publicKey.rawRepresentation.base64EncodedString()
        )
    }
    
    func updateDeviceName(_ name: String) async throws -> DeviceIdentity {
        try await getIdentity()
    }
}

private final class MockSecureStorage: SecureStorage, @unchecked Sendable {
    private var dict = [String: Any]()
    private let lock = NSLock()
    func saveString(_ value: String, forKey key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        dict[key] = value
    }
    func getString(forKey key: String) throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return dict[key] as? String
    }
    func saveData(_ data: Data, forKey key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        dict[key] = data
    }
    func getData(forKey key: String) throws -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return dict[key] as? Data
    }
    func delete(forKey key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        dict.removeValue(forKey: key)
    }
}

// MARK: - Test Suite
@Suite("Protocol V2 Pairing Handshake & Service Tests")
@MainActor
struct PairingTests {
    private let mockAdvertiser: MockBleAdvertiser
    private let mockStorage: MockSecureStorage
    private let mockIdentityManager: MockIdentityManager
    private let mockStore: FileTrustedDeviceStore
    
    init() throws {
        let advertiser = MockBleAdvertiser()
        self.mockAdvertiser = advertiser
        
        let storage = MockSecureStorage()
        self.mockStorage = storage
        
        let identityManager = MockIdentityManager()
        self.mockIdentityManager = identityManager
        
        // Populate storage with Mac's identity private key so CryptoService can use it
        try storage.saveData(
            identityManager.keyPair.rawRepresentation,
            forKey: "com.ecosystem.ContinuityMac.identityPrivateKey"
        )
        
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let fileURL = tempDir.appendingPathComponent("test_devices.json")
        let store = FileTrustedDeviceStore(fileURL: fileURL)
        self.mockStore = store
        
        DependencyContainer.shared.register(BleAdvertiser.self) { advertiser }
        DependencyContainer.shared.register(SecureStorage.self) { storage }
        DependencyContainer.shared.register(IdentityManager.self) { identityManager }
        DependencyContainer.shared.register(TrustedDeviceStore.self) { store }
        DependencyContainer.shared.register(CryptoService.self) { CryptoServiceImpl() }
        DependencyContainer.shared.register(NetworkInterfaceProvider.self) { DefaultNetworkInterfaceProvider() }
        
        DependencyContainer.shared.register(TrustedDevicesRepository.self) { TrustedDevicesRepositoryImpl() }
        DependencyContainer.shared.register(GetIdentityUseCaseProtocol.self) { GetIdentityUseCase() }
        DependencyContainer.shared.register(PerformPairingHandshakeUseCaseProtocol.self) { PerformPairingHandshakeUseCase() }
        DependencyContainer.shared.register(PairingService.self) { PairingServiceImpl() }
        
        DependencyContainer.shared.clearCache()
    }
    
    @Test("Passive mode: Mac starts advertising on initiatePairing and waits for M1")
    func testPassiveAdvertisingWaitingForM1() async throws {
        let pairingService = DependencyContainer.shared.resolve(PairingService.self)
        
        var states = [PairingState]()
        let cancellable = pairingService.pairingStatePublisher
            .sink { states.append($0) }
        
        pairingService.initiatePairing()
        
        try await Task.sleep(nanoseconds: 20_000_000)
        
        #expect(mockAdvertiser.isAdvertising)
        #expect(mockAdvertiser.sentFrames.isEmpty, "Mac must NOT send any packet first before M1")
        #expect(states.contains(where: {
            if case .advertising = $0 { return true }
            return false
        }))
        
        cancellable.cancel()
    }
    
    @Test("Full Protocol V2 M1 -> M2 -> M3 -> M4 -> M5 -> M6 Handshake completes successfully")
    func testFullHandshakeFlow() async throws {
        let pairingService = DependencyContainer.shared.resolve(PairingService.self)
        let cryptoService = DependencyContainer.shared.resolve(CryptoService.self)
        
        var states = [PairingState]()
        let cancellable = pairingService.pairingStatePublisher
            .sink { states.append($0) }
        
        pairingService.initiatePairing()
        try await Task.sleep(nanoseconds: 20_000_000)
        
        let centralId = UUID()
        mockAdvertiser.simulateCentralConnected(centralId)
        try await Task.sleep(nanoseconds: 10_000_000)
        
        // 1. Android side sets up keys
        let androidIdentity = Curve25519.Signing.PrivateKey()
        let androidEphemeral = Curve25519.KeyAgreement.PrivateKey()
        let androidNonce = cryptoService.generateNonce()
        let androidDeviceId = "ffeeddcc-bbaa-9988-7766-554433221100"
        let androidDeviceName = "Pixel 8 Pro"
        let androidIp = "192.168.1.150"
        let androidIpBytes = Data([192, 168, 1, 150])
        
        // Step 1: Android sends M1
        let m1 = ProtocolMessages.M1(
            ephA: androidEphemeral.publicKey.rawRepresentation,
            nonceA: androidNonce
        )
        let m1Payload = m1.encode()
        let m1Frame = ProtocolFrame(type: ProtocolConstants.m1, payload: m1Payload)
        mockAdvertiser.simulateFrameReceived(m1Frame, from: centralId)
        
        try await Task.sleep(nanoseconds: 50_000_000)
        
        // Verify Mac sent M2
        #expect(mockAdvertiser.sentFrames.count == 1)
        let m2FrameEvent = mockAdvertiser.sentFrames[0]
        #expect(m2FrameEvent.centralId == centralId)
        #expect(m2FrameEvent.frame.type == ProtocolConstants.m2)
        
        let m2 = try ProtocolMessages.M2.decode(from: m2FrameEvent.frame.payload)
        let macEphemeralPub = m2.ephM
        let macNonce = m2.nonceM
        
        // Android derives session key and transcripts
        let sharedSecret = try androidEphemeral.sharedSecretFromKeyAgreement(
            with: Curve25519.KeyAgreement.PublicKey(rawRepresentation: macEphemeralPub)
        )
        let keyExchange = TranscriptBuilder.buildKeyExchange(
            androidEphemeralPublic: androidEphemeral.publicKey.rawRepresentation,
            androidNonce: androidNonce,
            macEphemeralPublic: macEphemeralPub,
            macNonce: macNonce
        )
        let hkdfInfo = TranscriptBuilder.buildHkdfInfo(keyExchangeBytes: keyExchange)
        let sessionMacKey = sharedSecret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data(),
            sharedInfo: hkdfInfo,
            outputByteCount: 32
        )
        
        let macIdentity = try await mockIdentityManager.getIdentity()
        let macDeviceIdBytes = withUnsafeBytes(of: UUID(uuidString: macIdentity.deviceId)!.uuid) { Data($0) }
        let androidDeviceIdBytes = withUnsafeBytes(of: UUID(uuidString: androidDeviceId)!.uuid) { Data($0) }
        let macIdentityPub = Data(base64Encoded: macIdentity.publicKeyEd25519)!
        
        let transcript = TranscriptBuilder.buildTranscript(
            keyExchangeBytes: keyExchange,
            androidDeviceIdBytes: androidDeviceIdBytes,
            androidIdentityPublic: androidIdentity.publicKey.rawRepresentation,
            macDeviceIdBytes: macDeviceIdBytes,
            macIdentityPublic: macIdentityPub
        )
        
        // Form Android M3
        let androidMetadata = TranscriptBuilder.buildAndroidAuthMetadata(
            deviceNameBytes: Data(androidDeviceName.utf8),
            ipAddressBytes: androidIpBytes
        )
        let androidAuthInput = TranscriptBuilder.buildAuthInput(
            purpose: "android-auth",
            transcriptBytes: transcript,
            metadata: androidMetadata
        )
        let androidSignature = try androidIdentity.signature(for: androidAuthInput)
        let androidAuthMac = Data(HMAC<SHA256>.authenticationCode(for: androidAuthInput, using: sessionMacKey))
        
        let m3 = ProtocolMessages.M3(
            idA: androidDeviceIdBytes,
            pkA: androidIdentity.publicKey.rawRepresentation,
            nameA: Data(androidDeviceName.utf8),
            ipA: androidIpBytes,
            sigA: androidSignature,
            macA: androidAuthMac
        )
        let m3Payload = m3.encode()
        let m3Frame = ProtocolFrame(type: ProtocolConstants.m3, payload: m3Payload)
        mockAdvertiser.simulateFrameReceived(m3Frame, from: centralId)
        
        try await Task.sleep(nanoseconds: 50_000_000)
        
        // Verify Mac sent M4
        #expect(mockAdvertiser.sentFrames.count == 2)
        let m4FrameEvent = mockAdvertiser.sentFrames[1]
        #expect(m4FrameEvent.centralId == centralId)
        #expect(m4FrameEvent.frame.type == ProtocolConstants.m4)
        
        let m4 = try ProtocolMessages.M4.decode(from: m4FrameEvent.frame.payload)
        
        // Android verifies Mac signature and MAC on M4
        let macMetadata = m4.ipM.map { TranscriptBuilder.buildMacAuthMetadata(ipAddressBytes: $0) } ?? Data()
        let macAuthInput = TranscriptBuilder.buildAuthInput(
            purpose: "mac-auth",
            transcriptBytes: transcript,
            metadata: macMetadata
        )
        let macPubKey = try Curve25519.Signing.PublicKey(rawRepresentation: macIdentityPub)
        #expect(macPubKey.isValidSignature(m4.sigM, for: macAuthInput))
        let expectedMacAuthMac = Data(HMAC<SHA256>.authenticationCode(for: macAuthInput, using: sessionMacKey))
        #expect(m4.macM == expectedMacAuthMac)
        
        // Step 3: Android sends M5 (confirm)
        let confirmInput = TranscriptBuilder.buildAuthInput(
            purpose: "android-confirm",
            transcriptBytes: transcript,
            metadata: Data()
        )
        let confirmMac = Data(HMAC<SHA256>.authenticationCode(for: confirmInput, using: sessionMacKey))
        let m5 = ProtocolMessages.M5(macC: confirmMac)
        let m5Payload = m5.encode()
        let m5Frame = ProtocolFrame(type: ProtocolConstants.m5, payload: m5Payload)
        
        // Prior to M5, device should NOT be saved in trusted store
        let preDevices = try mockStore.getAllDevices()
        #expect(preDevices.isEmpty, "Device must NOT be saved before M5 verification")
        
        mockAdvertiser.simulateFrameReceived(m5Frame, from: centralId)
        try await Task.sleep(nanoseconds: 50_000_000)
        
        // Verify Mac sent M6
        #expect(mockAdvertiser.sentFrames.count == 3)
        let m6FrameEvent = mockAdvertiser.sentFrames[2]
        #expect(m6FrameEvent.centralId == centralId)
        #expect(m6FrameEvent.frame.type == ProtocolConstants.m6)
        
        let m6 = try ProtocolMessages.M6.decode(from: m6FrameEvent.frame.payload)
        let completeInput = TranscriptBuilder.buildAuthInput(
            purpose: "mac-complete",
            transcriptBytes: transcript,
            metadata: Data()
        )
        let expectedCompleteMac = Data(HMAC<SHA256>.authenticationCode(for: completeInput, using: sessionMacKey))
        #expect(m6.macD == expectedCompleteMac)
        
        // Check that device is now saved in trusted store
        let savedDevices = try mockStore.getAllDevices()
        #expect(savedDevices.count == 1)
        #expect(savedDevices[0].deviceId == androidDeviceId)
        #expect(savedDevices[0].name == androidDeviceName)
        #expect(savedDevices[0].ipAddress == androidIp)
        
        // Verify state is completed
        #expect(states.contains(where: {
            if case .completed = $0 { return true }
            return false
        }))
        
        cancellable.cancel()
    }
    
    @Test("Handshake fails and sends Error frame when M3 signature is invalid")
    func testHandshakeFailsOnInvalidSignature() async throws {
        let pairingService = DependencyContainer.shared.resolve(PairingService.self)
        let cryptoService = DependencyContainer.shared.resolve(CryptoService.self)
        
        var states = [PairingState]()
        let cancellable = pairingService.pairingStatePublisher
            .sink { states.append($0) }
        
        pairingService.initiatePairing()
        try await Task.sleep(nanoseconds: 20_000_000)
        
        let centralId = UUID()
        mockAdvertiser.simulateCentralConnected(centralId)
        try await Task.sleep(nanoseconds: 10_000_000)
        
        let androidEphemeral = Curve25519.KeyAgreement.PrivateKey()
        let androidNonce = cryptoService.generateNonce()
        
        // Send M1
        let m1 = ProtocolMessages.M1(
            ephA: androidEphemeral.publicKey.rawRepresentation,
            nonceA: androidNonce
        )
        let m1Payload = m1.encode()
        mockAdvertiser.simulateFrameReceived(
            ProtocolFrame(type: ProtocolConstants.m1, payload: m1Payload),
            from: centralId
        )
        try await Task.sleep(nanoseconds: 30_000_000)
        
        // Send M3 with invalid signature
        let androidDeviceIdBytes = Data(repeating: 0x01, count: 16)
        let androidIdentityPub = Data(repeating: 0x02, count: 32)
        let corruptedSignature = Data(repeating: 0xFF, count: 64)
        let fakeMac = Data(repeating: 0xAA, count: 32)
        
        let m3 = ProtocolMessages.M3(
            idA: androidDeviceIdBytes,
            pkA: androidIdentityPub,
            nameA: Data("Hacker Phone".utf8),
            ipA: Data([1, 2, 3, 4]),
            sigA: corruptedSignature,
            macA: fakeMac
        )
        let m3Payload = m3.encode()
        mockAdvertiser.simulateFrameReceived(
            ProtocolFrame(type: ProtocolConstants.m3, payload: m3Payload),
            from: centralId
        )
        try await Task.sleep(nanoseconds: 30_000_000)
        
        // Mac should respond with Error frame (type 0x7F)
        #expect(mockAdvertiser.sentFrames.count == 2)
        let errorEvent = mockAdvertiser.sentFrames[1]
        #expect(errorEvent.frame.type == ProtocolConstants.errorType)
        
        // Verify state is failed
        #expect(states.contains(where: {
            if case .failed = $0 { return true }
            return false
        }))
        
        // No device should be saved
        let devices = try mockStore.getAllDevices()
        #expect(devices.isEmpty)
        
        cancellable.cancel()
    }
}
