import SwiftUI

/// A premium fullscreen QR pairing view displaying Protocol V2 QR payload
/// and real-time pairing state feedback, compliant with Apple HIG.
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
                        viewModel.cancelPairing()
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
            VStack(spacing: 24) {
                // Header Group
                VStack(spacing: 8) {
                    Image(systemName: "personalhotspot.and.arrow.to.ipad.or.iphone")
                        .font(.system(size: 38))
                        .foregroundStyle(.linearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    
                    Text("Pair Android Companion")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    
                    Text("Protocol V2 Mutual Authentication")
                        .font(.Theme.captionText)
                        .foregroundStyle(.secondary)
                }
                
                // QR Code Card or Success Badge
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(Color.white)
                        .frame(width: 280, height: 280)
                        .shadow(color: .black.opacity(0.3), radius: 15, x: 0, y: 10)
                    
                    if viewModel.isPairingSuccessful {
                        VStack(spacing: 16) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 64))
                                .foregroundStyle(.green)
                            
                            Text("Pairing Succeeded!")
                                .font(.headline)
                                .foregroundStyle(.black)
                            
                            Text("Your Android device is now authenticated and trusted.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 20)
                            
                            Button(action: { dismiss() }) {
                                Text("Done")
                                    .fontWeight(.semibold)
                                    .padding(.horizontal, 24)
                                    .padding(.vertical, 8)
                                    .background(Color.blue)
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 8)
                        }
                    } else if viewModel.isLoading {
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
                                    await viewModel.startPairing()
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
                    }
                }
                
                // Status Indicator
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        if !viewModel.isPairingSuccessful {
                            ProgressView()
                                .scaleEffect(0.6)
                                .colorScheme(.dark)
                        }
                        Text(viewModel.pairingState.description)
                            .font(.Theme.bodyText)
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    
                    Text("Scan this QR code with the ConnectFlow Android app to establish trust.")
                        .font(.Theme.captionText)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 340)
                }
            }
            .padding(36)
        }
        .frame(width: 500, height: 560)
        .task {
            await viewModel.startPairing()
        }
        .onDisappear {
            viewModel.cancelPairing()
        }
    }
}

#Preview {
    QrPairingView()
}
