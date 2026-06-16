import Foundation
import SwiftUI
import Combine
import CoreImage.CIFilterBuiltins

/// MVVM Presentation ViewModel managing the QR Code generation for pairing, isolated to @MainActor.
@MainActor
public final class QrPairingViewModel: ObservableObject {
    @Published public var qrPayload: String = ""
    @Published public var qrImage: NSImage?
    @Published public var isLoading = false
    @Published public var errorMessage: String?
    
    @Inject private var identityManager: IdentityManager
    
    public init() {}
    
    /// Loads the local identity and compiles the pairing CSV string into a QR image.
    public func loadPairingPayload() async {
        isLoading = true
        errorMessage = nil
        do {
            let identity = try await identityManager.getIdentity()
            
            // Format: identity_continuity:<deviceId>,<name>,<advertisingIdentifier>,<publicKeyEd25519>
            let payload = "identity_continuity:\(identity.deviceId),\(identity.name),\(identity.advertisingIdentifier),\(identity.publicKeyEd25519)"
            
            self.qrPayload = payload
            self.qrImage = generateQRCode(from: payload)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
    
    /// Compiles raw string into high-contrast black/white QR Code using built-in Apple CoreImage filters.
    private func generateQRCode(from string: String) -> NSImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "H" // High correction level for easy camera scanning
        
        guard let outputImage = filter.outputImage else { return nil }
        
        // Scale up the image representation to avoid blurriness / pixelation
        let transform = CGAffineTransform(scaleX: 10, y: 10)
        let scaledImage = outputImage.transformed(by: transform)
        
        guard let cgImage = context.createCGImage(scaledImage, from: scaledImage.extent) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}
