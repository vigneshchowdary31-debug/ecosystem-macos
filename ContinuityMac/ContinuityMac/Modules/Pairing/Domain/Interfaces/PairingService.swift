import Foundation
import Combine

/// Protocol managing the high-level orchestration of BLE pairing flows.
public protocol PairingService {
    /// Publisher tracking the active pairing progress state.
    var pairingStatePublisher: AnyPublisher<PairingState, Never> { get }
    
    /// Initializes the pairing sequence, spinning up advertising.
    func initiatePairing()
    
    /// Aborts or stops pairing.
    func cancelPairing()
    
    /// Handlers incoming data from the GATT write characteristic.
    /// - Parameter rawString: String payload received from client (e.g. auth packet).
    func processIncomingMessage(_ rawString: String)
}
