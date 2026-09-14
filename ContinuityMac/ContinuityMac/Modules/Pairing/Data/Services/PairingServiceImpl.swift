import Foundation
import Combine
import CoreBluetooth

@MainActor
public final class PairingServiceImpl: PairingService {
    private let pairingStateSubject = CurrentValueSubject<PairingState, Never>(.idle)
    
    public var pairingStatePublisher: AnyPublisher<PairingState, Never> {
        pairingStateSubject.eraseToAnyPublisher()
    }
    
    public var isPairingModeActive: Bool = false
    
    @Inject private var advertiser: BleAdvertiser
    @Inject private var getIdentityUseCase: GetIdentityUseCaseProtocol
    @Inject private var performHandshakeUseCase: PerformPairingHandshakeUseCaseProtocol
    
    private var sessions = [UUID: PairingSession]()
    private var activeCentralId: UUID?
    private var cancellables = Set<AnyCancellable>()
    
    public init() {
        setupBindings()
    }
    
    private func setupBindings() {
        advertiser.clientFramePublisher
            .sink { [weak self] event in
                self?.processIncomingFrame(centralId: event.centralId, frame: event.frame)
            }
            .store(in: &cancellables)
            
        advertiser.centralEventPublisher
            .sink { [weak self] event in
                switch event {
                case .subscribed:
                    break
                case .unsubscribed(let centralId):
                    self?.handleCentralDisconnected(centralId: centralId)
                }
            }
            .store(in: &cancellables)
    }
    
    public func initiatePairing() {
        isPairingModeActive = true
        cancelAllSessions()
        
        Task {
            do {
                let identity = try await getIdentityUseCase.execute()
                advertiser.startAdvertising(
                    serviceUUIDString: ProtocolConstants.serviceUUID.uuidString,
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
        isPairingModeActive = false
        advertiser.stopAdvertising()
        cancelAllSessions()
        pairingStateSubject.send(.idle)
    }
    
    public func handleCentralDisconnected(centralId: UUID) {
        if let session = sessions.removeValue(forKey: centralId) {
            session.wipe()
            print("[PairingService] Wiped session for disconnected central: \(centralId)")
        }
        if activeCentralId == centralId {
            activeCentralId = nil
            if case .completed = pairingStateSubject.value {
                // If pairing was already completed, keep completed state
            } else if isPairingModeActive {
                pairingStateSubject.send(.waitingForAndroid)
            } else {
                pairingStateSubject.send(.idle)
            }
        }
    }
    
    public func processIncomingFrame(centralId: UUID, frame: ProtocolFrame) {
        // §8.2: Accept M1 only while the pairing screen (QR code) is shown. Otherwise reply ERROR 0x07
        guard isPairingModeActive else {
            print("[PairingService] Rejected frame: Not in pairing mode")
            sendError(code: .notInPairingMode, to: centralId)
            return
        }
        
        // §8.2: If a pairing with another central is in progress, reply ERROR 0x04 (busy)
        if let active = activeCentralId, active != centralId {
            print("[PairingService] Rejected frame: Busy with central \(active)")
            sendError(code: .busy, to: centralId)
            return
        }
        
        let session = sessions[centralId] ?? PairingSession(centralId: centralId)
        sessions[centralId] = session
        activeCentralId = centralId
        
        Task {
            do {
                switch frame.type {
                case ProtocolConstants.MessageType.keyExchangeInit.rawValue: // M1
                    pairingStateSubject.send(.exchangingKeys)
                    let m1 = try KeyExchangeInitMessage.decode(from: frame.payload)
                    let m2Frame = try performHandshakeUseCase.handleM1(session: session, m1: m1)
                    advertiser.sendFrame(m2Frame, to: centralId)
                    pairingStateSubject.send(.authenticating)
                    
                case ProtocolConstants.MessageType.androidAuth.rawValue: // M3
                    pairingStateSubject.send(.authenticating)
                    let m3 = try AndroidAuthMessage.decode(from: frame.payload)
                    let identity = try await getIdentityUseCase.execute()
                    let m4Frame = try performHandshakeUseCase.handleM3(session: session, m3: m3, localIdentity: identity)
                    advertiser.sendFrame(m4Frame, to: centralId)
                    pairingStateSubject.send(.confirming)
                    
                case ProtocolConstants.MessageType.androidConfirm.rawValue: // M5
                    pairingStateSubject.send(.registeringDevice)
                    let m5 = try AndroidConfirmMessage.decode(from: frame.payload)
                    let (m6Frame, trustedDevice) = try await performHandshakeUseCase.handleM5(session: session, m5: m5)
                    advertiser.sendFrame(m6Frame, to: centralId)
                    
                    // Cleanup session secrets
                    session.wipe()
                    sessions.removeValue(forKey: centralId)
                    activeCentralId = nil
                    
                    pairingStateSubject.send(.completed(
                        deviceId: trustedDevice.deviceId,
                        name: trustedDevice.name,
                        ipAddress: trustedDevice.ipAddress ?? ""
                    ))
                    print("[PairingService] Protocol V2 Handshake Succeeded with \(trustedDevice.name)")
                    
                case ProtocolConstants.MessageType.error.rawValue: // ERROR
                    let errorMsg = try? ErrorMessage.decode(from: frame.payload)
                    let code = errorMsg?.errorCode.rawValue ?? 0
                    session.wipe()
                    sessions.removeValue(forKey: centralId)
                    activeCentralId = nil
                    pairingStateSubject.send(.failed(reason: "Peer aborted with error 0x\(String(format: "%02X", code))"))
                    
                default:
                    throw ProtocolError.unexpectedMessageType(frame.type)
                }
            } catch {
                print("[PairingService] Handshake failed with error: \(error.localizedDescription)")
                let errorCode: ProtocolConstants.ErrorCode
                if let protoError = error as? ProtocolError {
                    switch protoError {
                    case .unsupportedVersion: errorCode = .unsupportedVersion
                    case .invalidSignature, .invalidMac, .wrongDeviceId, .invalidPeerKey: errorCode = .authenticationFailed
                    default: errorCode = .malformedMessage
                    }
                } else {
                    errorCode = .internalError
                }
                
                sendError(code: errorCode, to: centralId)
                session.wipe()
                sessions.removeValue(forKey: centralId)
                if activeCentralId == centralId {
                    activeCentralId = nil
                }
                pairingStateSubject.send(.failed(reason: error.localizedDescription))
            }
        }
    }
    
    private func sendError(code: ProtocolConstants.ErrorCode, to centralId: UUID) {
        let errorPayload = ErrorMessage(errorCode: code).encode()
        let frame = ProtocolFrame(type: ProtocolConstants.MessageType.error.rawValue, payload: errorPayload)
        advertiser.sendFrame(frame, to: centralId)
    }
    
    private func cancelAllSessions() {
        for session in sessions.values {
            session.wipe()
        }
        sessions.removeAll()
        activeCentralId = nil
    }
}
