import Foundation

/// Defines the step-by-step states of the BLE authentication pairing handshake.
public enum PairingState: Equatable {
    case idle
    case advertising(advertisingIdentifier: String)
    case waitingForAndroid
    case exchangingKeys
    case verifyingIdentity
    case registeringDevice
    case completed(deviceId: String, ipAddress: String)
    case failed(reason: String)
}
