import Foundation

/// Defines the step-by-step states of the BLE Protocol V2 pairing handshake.
public enum PairingState: Equatable {
    case idle
    case advertising(advertisingIdentifier: String)
    case waitingForAndroid
    case exchangingKeys
    case authenticating
    case confirming
    case registeringDevice
    case completed(deviceId: String, name: String, ipAddress: String)
    case failed(reason: String)
    
    public var description: String {
        switch self {
        case .idle: return "Idle"
        case .advertising: return "Advertising"
        case .waitingForAndroid: return "Waiting for Android"
        case .exchangingKeys: return "Exchanging Keys"
        case .authenticating: return "Authenticating"
        case .confirming: return "Confirming"
        case .registeringDevice: return "Registering Device"
        case .completed(let id, let name, _): return "Paired with \(name.isEmpty ? id : name)"
        case .failed(let reason): return "Failed: \(reason)"
        }
    }
}
