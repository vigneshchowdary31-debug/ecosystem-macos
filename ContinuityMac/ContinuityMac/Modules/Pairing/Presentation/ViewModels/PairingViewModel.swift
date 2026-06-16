import Foundation
import Combine

public final class PairingViewModel: ObservableObject {
    @Published public private(set) var currentState: PairingState = .idle
    @Published public var qrCodeBase64String: String?
    
    @Inject private var pairingService: PairingService
    private var cancellables = Set<AnyCancellable>()
    
    public init() {
        setupBindings()
    }
    
    private func setupBindings() {
        pairingService.pairingStatePublisher
            .receive(on: RunLoop.main)
            .assign(to: \.currentState, on: self)
            .store(in: &cancellables)
    }
    
    public func startPairing() {
        pairingService.initiatePairing()
    }
    
    public func stopPairing() {
        pairingService.cancelPairing()
    }
}
