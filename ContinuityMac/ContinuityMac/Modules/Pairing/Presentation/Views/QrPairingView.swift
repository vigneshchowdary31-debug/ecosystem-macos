import SwiftUI

/// A premium fullscreen QR pairing view that displays the local device identity payload
/// for companion Android devices to scan and connect, compliant with Apple HIG.
@MainActor
public struct QrPairingView: View {
    @StateObject private var viewModel = QrPairingViewModel()
    @Environment(\.dismiss) private var dismiss
    
    public init() {}
    
    public var body: some View {
        ZStack {
            // Soft dark blur background conforming to dark mode first aesthetic
            Rectangle()
                .fill(.ultraThinMaterial)
                .colorScheme(.dark)
                .ignoresSafeArea()
            
            // Close button at top right
            VStack {
                HStack {
                    Spacer()
                    Button(action: {
                        dismiss()
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(.secondary)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .white.opacity(0.15))
                    }
                    .buttonStyle(.plain)
                    .padding(24)
                    .help("Close pairing screen")
                }
                Spacer()
            }
            
            // Centered Card Content
            VStack(spacing: 28) {
                // Header Group
                VStack(spacing: 8) {
                    Image(systemName: "personalhotspot.and.arrow.to.ipad.or.iphone")
                        .font(.system(size: 40))
                        .foregroundStyle(.linearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    
                    Text("Pair Companion Device")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    
                    Text("Establish a secure trusted connection")
                        .font(.Theme.bodyText)
                        .foregroundStyle(.secondary)
                }
                
                // QR Code Card
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(Color.white)
                        .frame(width: 280, height: 280)
                        .shadow(color: .black.opacity(0.3), radius: 15, x: 0, y: 10)
                    
                    if viewModel.isLoading {
                        ProgressView()
                            .colorScheme(.light)
                            .scaleEffect(1.2)
                    } else if let qrImage = viewModel.qrImage {
                        Image(nsImage: qrImage)
                            .resizable()
                            .interpolation(.none)
                            .scaledToFit()
                            .frame(width: 240, height: 240)
                            .padding(20)
                    } else if let error = viewModel.errorMessage {
                        VStack(spacing: 12) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 32))
                                .foregroundStyle(.red)
                            
                            Text("Failed to generate QR")
                                .font(.Theme.buttonLabel)
                                .foregroundStyle(.black)
                            
                            Text(error)
                                .font(.Theme.captionText)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 16)
                            
                            Button(action: {
                                Task {
                                    await viewModel.loadPairingPayload()
                                }
                            }) {
                                Text("Retry")
                                    .font(.Theme.buttonLabel)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 6)
                                    .background(Color.blue)
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        ProgressView()
                            .colorScheme(.light)
                    }
                }
                
                // Instructive Guidelines conforming to Apple HIG
                VStack(spacing: 8) {
                    Text("Scan this QR code from the Continuity Android client to establish a secure link.")
                        .font(.Theme.bodyText)
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .frame(maxWidth: 320)
                    
                    Text("Make sure both devices have Bluetooth enabled")
                        .font(.Theme.captionText)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(40)
        }
        .frame(width: 500, height: 550)
        .task {
            await viewModel.loadPairingPayload()
        }
    }
}

#Preview {
    QrPairingView()
}
