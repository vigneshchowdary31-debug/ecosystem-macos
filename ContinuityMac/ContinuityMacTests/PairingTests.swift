import Testing
import Foundation
import Combine
import CryptoKit
@testable import ContinuityMac


// MARK: - Mocks for Pairing Tests
@MainActor
private final class MockBleAdvertiser: BleAdvertiser {
    var bluetoothStatePublisher: AnyPublisher<BluetoothState, Never> {
        Just(.poweredOn).eraseToAnyPublisher()
    }
    var isAdvertisingPublisher: AnyPublisher<Bool, Never> {
        Just(isAdvertising).eraseToAnyPublisher()
    }
    var subscribedCentralsCountPublisher: AnyPublisher<Int, Never> {
        Just(0).eraseToAnyPublisher()
    }
    var receivedWriteMessagePublisher: AnyPublisher<String, Never> {
        receivedWriteSubject.eraseToAnyPublisher()
    }
    var errorPublisher: AnyPublisher<Error, Never> {
        errorSubject.eraseToAnyPublisher()
    }
    
    private let receivedWriteSubject = PassthroughSubject<String, Never>()
    private let errorSubject = PassthroughSubject<Error, Never>()
    
    var isAdvertising = false
    var notifiedMessages = [String]()
    
    func startAdvertising(serviceUUIDString: String, advertisingIdentifier: String, deviceName: String) {
        isAdvertising = true
    }
    
    func stopAdvertising() {
        isAdvertising = false
    }
    
    func sendNotification(message: String) {
        notifiedMessages.append(message)
    }
    
    func simulateWrite(message: String) {
        receivedWriteSubject.send(message)
    }
}

@MainActor
private final class MockIdentityManager: IdentityManager {
    func getIdentity() async throws -> DeviceIdentity {
        DeviceIdentity(
            deviceId: "mac-device-id-uuid",
            name: "Audit MacBook",
            advertisingIdentifier: "mac-ad-id-uuid",
            publicKeyEd25519: "MAC_PUBLIC_KEY"
        )
    }
    func updateDeviceName(_ name: String) async throws -> DeviceIdentity {
        try await getIdentity()
    }
}

@MainActor
private final class MockSecureStorage: SecureStorage {
    private var dict = [String: Any]()
    func saveString(_ value: String, forKey key: String) throws { dict[key] = value }
    func getString(forKey key: String) throws -> String? { dict[key] as? String }
    func saveData(_ data: Data, forKey key: String) throws { dict[key] = data }
    func getData(forKey key: String) throws -> Data? { dict[key] as? Data }
    func delete(forKey key: String) throws { dict.removeValue(forKey: key) }
}

// MARK: - Test Suite
@Suite("Pairing Handshake & Service Tests")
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
        
        // Write mock devices file to a temp directory
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let fileURL = tempDir.appendingPathComponent("test_devices.json")
        let store = FileTrustedDeviceStore(fileURL: fileURL)
        self.mockStore = store
        
        // Register in DI
        DependencyContainer.shared.register(BleAdvertiser.self) { advertiser }
        DependencyContainer.shared.register(SecureStorage.self) { storage }
        DependencyContainer.shared.register(IdentityManager.self) { identityManager }
        DependencyContainer.shared.register(TrustedDeviceStore.self) { store }
        DependencyContainer.shared.register(CryptoService.self) { CryptoServiceImpl() }
        
        DependencyContainer.shared.register(TrustedDevicesRepository.self) { TrustedDevicesRepositoryImpl() }
        DependencyContainer.shared.register(GetIdentityUseCaseProtocol.self) { GetIdentityUseCase() }
        DependencyContainer.shared.register(PerformPairingHandshakeUseCaseProtocol.self) { PerformPairingHandshakeUseCase() }
        DependencyContainer.shared.register(PairingService.self) { PairingServiceImpl() }
        
        DependencyContainer.shared.clearCache()
    }
    
    @Test("Initiating pairing starts BLE advertising and updates state")
    func testInitiatePairing() async throws {
        let pairingService = DependencyContainer.shared.resolve(PairingService.self)
        
        var states = [PairingState]()
        let cancellable = pairingService.pairingStatePublisher
            .sink { states.append($0) }
        
        pairingService.initiatePairing()
        
        // Yield execution to allow Tasks to run
        try await Task.sleep(nanoseconds: 20_000_000)
        
        #expect(mockAdvertiser.isAdvertising)
        #expect(states.contains(where: {
            if case .advertising = $0 { return true }
            return false
        }))
        
        cancellable.cancel()
    }
    
    @Test("Full Pairing and Handshake verification flow runs successfully")
    func testHandshakeVerifyAndRegister() async throws {
        let pairingService = DependencyContainer.shared.resolve(PairingService.self)
        let cryptoService = DependencyContainer.shared.resolve(CryptoService.self)
        
        // Pre-generate macOS long-term identity keys to populate secureStorage tag
        _ = try cryptoService.getOrCreateLongTermPublicKey()
        
        // Generate peer keys (Android)
        let peerPrivateKey = Curve25519.Signing.PrivateKey()
        let peerPublicKeyBase64 = peerPrivateKey.publicKey.rawRepresentation.base64EncodedString()
        
        let peerEphemeralPrivateKey = Curve25519.KeyAgreement.PrivateKey()
        let peerEphemeralPublicKeyBase64 = peerEphemeralPrivateKey.publicKey.rawRepresentation.base64EncodedString()
        
        var states = [PairingState]()
        let stateCancellable = pairingService.pairingStatePublisher
            .sink { 
                states.append($0) 
            }
        
        // Step 1: Simulate peer ephemeral key write to derive session key
        mockAdvertiser.simulateWrite(message: peerEphemeralPublicKeyBase64)
        
        // Wait up to 1 second for the task to complete
        for _ in 0..<50 {
            if cryptoService.activeSessionKey != nil { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        
        guard let localSessionKey = cryptoService.activeSessionKey else {
            let statesString = states.map { "\($0)" }.joined(separator: " -> ")
            #expect(cryptoService.activeSessionKey != nil, "Active session key is NIL! States: \(statesString)")
            stateCancellable.cancel()
            return
        }
        
        #expect(!mockAdvertiser.notifiedMessages.isEmpty, "Advertiser notified messages are empty!")
        guard !mockAdvertiser.notifiedMessages.isEmpty else {
            stateCancellable.cancel()
            return
        }
        
        let macEphemeralPubKeyBase64 = mockAdvertiser.notifiedMessages[0]
        
        // Recompute session key on peer (Android) side to check X25519 alignment
        let macEphemeralPubKeyData = Data(base64Encoded: macEphemeralPubKeyBase64)!
        let macEphemeralPubKey = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: macEphemeralPubKeyData)
        let peerSharedSecret = try peerEphemeralPrivateKey.sharedSecretFromKeyAgreement(with: macEphemeralPubKey)
        let peerSessionKey = peerSharedSecret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data(),
            sharedInfo: Data(),
            outputByteCount: 32
        )
        let peerSessionKeyData = peerSessionKey.withUnsafeBytes { Data($0) }
        #expect(localSessionKey.sessionKeyData == peerSessionKeyData)
        
        // Step 2: Formulate peer (Android) auth payload
        let androidChallenge = cryptoService.generateRandomChallenge()
        let androidChallengeBase64 = androidChallenge.base64EncodedString()
        
        let androidSignature = try peerPrivateKey.signature(for: androidChallenge).base64EncodedString()
        let androidSessionProof = try cryptoService.calculateHmacProof(for: androidChallenge, using: SessionKeys(sessionKeyData: peerSessionKeyData))
        let androidIp = "192.168.1.100"
        let androidDeviceId = "android-device-123"
        let androidDeviceName = "My Android Phone"
        let androidAdId = "android-advertising-id-456"
        
        // Payload: auth:<challenge>:<sig>:<pubkey>:<sessionProof>:<ip>:<deviceId>:<name>:<advertisingIdentifier>
        let authPayload = "auth:\(androidChallengeBase64):\(androidSignature):\(peerPublicKeyBase64):\(androidSessionProof):\(androidIp):\(androidDeviceId):\(androidDeviceName):\(androidAdId)"
        
        mockAdvertiser.simulateWrite(message: authPayload)
        
        // Wait up to 1 second for the handshake to process and response to be notified
        for _ in 0..<50 {
            if mockAdvertiser.notifiedMessages.count >= 2 { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        
        // Verify final state is completed and notification dispatched
        #expect(mockAdvertiser.notifiedMessages.count >= 2, "Advertiser did not notify second message! All: \(mockAdvertiser.notifiedMessages)")
        guard mockAdvertiser.notifiedMessages.count >= 2 else {
            stateCancellable.cancel()
            return
        }
        
        let responsePayload = mockAdvertiser.notifiedMessages[1]
        #expect(responsePayload.hasPrefix("auth_resp:"))
        
        // Check device was registered in trusted devices store
        let registeredDevices = try mockStore.getAllDevices()
        #expect(!registeredDevices.isEmpty, "Registered devices is empty!")
        guard !registeredDevices.isEmpty else {
            stateCancellable.cancel()
            return
        }
        
        #expect(registeredDevices[0].deviceId == androidDeviceId)
        #expect(registeredDevices[0].name == androidDeviceName)
        #expect(registeredDevices[0].publicKeyEd25519 == peerPublicKeyBase64)
        #expect(registeredDevices[0].ipAddress == androidIp)
        
        stateCancellable.cancel()
    }
}
