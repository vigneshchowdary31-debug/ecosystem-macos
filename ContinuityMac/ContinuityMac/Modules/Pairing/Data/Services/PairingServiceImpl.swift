import Foundation
import Combine

@MainActor
public final class PairingServiceImpl: PairingService {
    private let pairingStateSubject = CurrentValueSubject<PairingState, Never>(.idle)
    
    public var pairingStatePublisher: AnyPublisher<PairingState, Never> {
        pairingStateSubject.eraseToAnyPublisher()
    }
    
    @Inject private var advertiser: BleAdvertiser
    @Inject private var getIdentityUseCase: GetIdentityUseCaseProtocol
    @Inject private var performHandshakeUseCase: PerformPairingHandshakeUseCaseProtocol
    @Inject private var cryptoService: CryptoService
    
    private var cancellables = Set<AnyCancellable>()
    
    public init() {
        setupBindings()
    }
    
    private func setupBindings() {
        advertiser.receivedWriteMessagePublisher
            .sink { [weak self] message in
                self?.processIncomingMessage(message)
            }
            .store(in: &cancellables)
    }
    
    public func initiatePairing() {
        Task {
            do {
                let identity = try await getIdentityUseCase.execute()
                
                // Clear any leftover session key when starting a fresh pairing sequence
                cryptoService.activeSessionKey = nil
                
                advertiser.startAdvertising(
                    serviceUUIDString: "4F101A2B-3C4D-5E6F-7A8B-9C0D1E2F3A4B",
                    advertisingIdentifier: identity.advertisingIdentifier,
                    deviceName: identity.name
                )
                pairingStateSubject.send(.advertising(advertisingIdentifier: identity.advertisingIdentifier))
            } catch {
                pairingStateSubject.send(.failed(reason: error.localizedDescription))
            }
        }
    }
    
    public func cancelPairing() {
        advertiser.stopAdvertising()
        pairingStateSubject.send(.idle)
    }
    
    public func processIncomingMessage(_ rawString: String) {
        print("PairingServiceImpl: processIncomingMessage: \(rawString)")
        Task {
            if rawString.hasPrefix("auth:") {
                print("PairingServiceImpl: processing auth request")
                pairingStateSubject.send(.verifyingIdentity)
                do {
                    if let response = try await performHandshakeUseCase.execute(authPayloadString: rawString) {
                        print("PairingServiceImpl: handshake succeeded")
                        pairingStateSubject.send(.registeringDevice)
                        
                        // Handshake validated and registered locally. Send BLE notify challenge response.
                        advertiser.sendNotification(message: response)
                        
                        let parts = rawString.split(separator: ":")
                        let deviceId = parts.count >= 7 ? String(parts[6]) : "unknown"
                        let ipAddress = parts.count >= 6 ? String(parts[5]) : "127.0.0.1"
                        
                        pairingStateSubject.send(.completed(deviceId: deviceId, ipAddress: ipAddress))
                    } else {
                        print("PairingServiceImpl: handshake execution returned nil")
                        pairingStateSubject.send(.failed(reason: "Handshake payload verification failed."))
                    }
                } catch {
                    print("PairingServiceImpl: handshake execution threw error: \(error)")
                    pairingStateSubject.send(.failed(reason: error.localizedDescription))
                }
            } else {
                print("PairingServiceImpl: processing ephemeral key")
                // Not auth:, so it's treated as Android's X25519 ephemeral key
                pairingStateSubject.send(.exchangingKeys)
                do {
                    // 1. Generate macOS ephemeral X25519 key pair
                    let localEphemeralPublicKey = try cryptoService.generateEphemeralKeyPair()
                    print("PairingServiceImpl: generated local ephemeral key: \(localEphemeralPublicKey)")
                    
                    // 2. Perform ECDH key agreement and HKDF key derivation
                    let sessionKeys = try cryptoService.agreeSessionKey(peerEphemeralPublicKeyBase64: rawString)
                    cryptoService.activeSessionKey = sessionKeys
                    print("PairingServiceImpl: session key derived successfully")
                    
                    // 3. Send macOS ephemeral public key to peer via BLE notification
                    advertiser.sendNotification(message: localEphemeralPublicKey)
                    
                    pairingStateSubject.send(.waitingForAndroid)
                } catch {
                    print("PairingServiceImpl: key agreement failed with error: \(error)")
                    pairingStateSubject.send(.failed(reason: "Key exchange agreement failed: \(error.localizedDescription)"))
                }
            }
        }
    }
}
