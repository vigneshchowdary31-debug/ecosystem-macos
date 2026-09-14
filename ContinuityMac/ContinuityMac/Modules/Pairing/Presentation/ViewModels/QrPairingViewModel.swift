import Foundation
import SwiftUI
import Combine
import CoreImage.CIFilterBuiltins

/// MVVM Presentation ViewModel managing the Protocol V2 QR Code generation and pairing state, isolated to @MainActor.
@MainActor
public final class QrPairingViewModel: ObservableObject {
    @Published public var qrPayload: String = ""
    @Published public var qrImage: NSImage?
    @Published public var isLoading = false
    @Published public var errorMessage: String?
    @Published public var pairingState: PairingState = .idle
    @Published public var isPairingSuccessful = false
    
    @Inject private var identityManager: IdentityManager
    @Inject private var cryptoService: CryptoService
    @Inject private var pairingService: PairingService
    
    private var cancellables = Set<AnyCancellable>()
    
    public init() {
        setupBindings()
    }
    
    private func setupBindings() {
        pairingService.pairingStatePublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.pairingState = state
                if case .completed = state {
                    self?.isPairingSuccessful = true
                }
            }
            .store(in: &cancellables)
    }
    
    public func loadPairingPayload() async {
        await startPairing()
    }
    
    /// Loads the local identity, generates the Protocol V2 QR payload, and starts pairing mode.
    public func startPairing() async {
        isLoading = true
        errorMessage = nil
        isPairingSuccessful = false
        
        do {
            let identity = try await identityManager.getIdentity()
            let rawPk = try cryptoService.getOrCreateLongTermPublicKeyRaw()
            
            let payload = QrPairingPayload.generate(
                deviceId: identity.deviceId,
                name: identity.name,
                advertisingIdentifier: identity.advertisingIdentifier,
                rawPublicKey: rawPk
            )
            
            self.qrPayload = payload
            self.qrImage = generateQRCode(from: payload)
            
            pairingService.initiatePairing()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
    
    public func cancelPairing() {
        pairingService.cancelPairing()
    }
    
    /// Compiles raw string into high-contrast black/white QR Code using built-in Apple CoreImage filters.
    private func generateQRCode(from string: String) -> NSImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "H"
        
        guard let outputImage = filter.outputImage else { return nil }
        
        let transform = CGAffineTransform(scaleX: 10, y: 10)
        let scaledImage = outputImage.transformed(by: transform)
        
        guard let cgImage = context.createCGImage(scaledImage, from: scaledImage.extent) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}
