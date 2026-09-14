import Foundation
import Combine

/// Protocol managing the high-level orchestration of Protocol V2 pairing flows.
public protocol PairingService: AnyObject {
    /// Publisher tracking the active pairing progress state.
    var pairingStatePublisher: AnyPublisher<PairingState, Never> { get }
    
    /// Indicates whether the user is actively in pairing mode (showing QR code screen).
    var isPairingModeActive: Bool { get set }
    
    /// Initializes the pairing sequence, spinning up advertising.
    func initiatePairing()
    
    /// Aborts or stops pairing, cleaning up active sessions.
    func cancelPairing()
    
    /// Handles incoming Protocol V2 frame from a specific central client.
    func processIncomingFrame(centralId: UUID, frame: ProtocolFrame)
    
    /// Handles central disconnect event.
    func handleCentralDisconnected(centralId: UUID)
}
