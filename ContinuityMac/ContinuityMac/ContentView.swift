import SwiftUI

struct ContentView: View {
    @StateObject private var discoveryVM = DiscoveryViewModel()
    @StateObject private var identityVM = IdentityViewModel()
    @State private var trustedDevices: [TrustedDevice] = []
    
    @State private var testNotificationText = "auth_resp:challenge:sig:proof:ip"
    @State private var animatePulse = false
    @State private var isShowingPairing = false
    
    @Inject private var fetchDevicesUseCase: FetchTrustedDevicesUseCaseProtocol
    @Inject private var pairingService: PairingService
    
    var body: some View {
        HStack(spacing: 0) {
            // Sidebar Navigation
            VStack(alignment: .leading, spacing: 20) {
                // App Logo and title
                HStack(spacing: 12) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.linearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    
                    Text("Continuity")
                        .font(.Theme.appHeader)
                        .foregroundStyle(.primary)
                }
                .padding(.bottom, 10)
                
                // Status badge
                HStack(spacing: 8) {
                    Circle()
                        .fill(discoveryVM.isAdvertising ? Color.green : Color.gray)
                        .frame(width: 8, height: 8)
                        .scaleEffect(discoveryVM.isAdvertising && animatePulse ? 1.4 : 1.0)
                        .opacity(discoveryVM.isAdvertising && animatePulse ? 0.6 : 1.0)
                        .animation(discoveryVM.isAdvertising ? .easeInOut(duration: 1.2).repeatForever(autoreverses: true) : .default, value: animatePulse)
                    
                    Text(discoveryVM.isAdvertising ? "Advertising" : "Idle")
                        .font(.Theme.captionText)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                .onAppear {
                    animatePulse = true
                }
                
                Divider()
                
                // Local Identity Overview Card
                VStack(alignment: .leading, spacing: 8) {
                    Text("LOCAL DEVICE PROFILE")
                        .font(.Theme.captionText)
                        .foregroundStyle(.secondary)
                    
                    if let identity = identityVM.deviceIdentity {
                        VStack(alignment: .leading, spacing: 6) {
                            ProfileRow(label: "Name", value: identity.name)
                            ProfileRow(label: "ID", value: String(identity.deviceId.prefix(8)) + "...")
                            ProfileRow(label: "BLE ID", value: String(identity.advertisingIdentifier.prefix(8)) + "...")
                        }
                    } else {
                        ProgressView()
                            .scaleEffect(0.8)
                    }
                }
                .padding(12)
                .background(Color.secondary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                
                Spacer()
                
                // Quick toggles / action panel
                VStack(spacing: 10) {
                    Button(action: { isShowingPairing = true }) {
                        HStack {
                            Spacer()
                            Image(systemName: "qrcode.viewfinder")
                            Text("Pair Device")
                            Spacer()
                        }
                        .font(.Theme.buttonLabel)
                        .padding(.vertical, 8)
                        .background(Color.Theme.primaryAccent, in: RoundedRectangle(cornerRadius: 8))
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    
                    if discoveryVM.isAdvertising {
                        Button(action: { discoveryVM.stopAdvertising() }) {
                            HStack {
                                Spacer()
                                Image(systemName: "stop.fill")
                                Text("Stop Advertising")
                                Spacer()
                            }
                            .font(.Theme.buttonLabel)
                            .padding(.vertical, 8)
                            .background(Color.red.opacity(0.8), in: RoundedRectangle(cornerRadius: 8))
                            .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button(action: { discoveryVM.startAdvertising() }) {
                            HStack {
                                Spacer()
                                Image(systemName: "play.fill")
                                Text("Start Advertising")
                                Spacer()
                            }
                            .font(.Theme.buttonLabel)
                            .padding(.vertical, 8)
                            .background(discoveryVM.bluetoothState == "Powered On" ? Color.blue : Color.gray, in: RoundedRectangle(cornerRadius: 8))
                            .foregroundStyle(.white)
                        }
                        .disabled(discoveryVM.bluetoothState != "Powered On")
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(20)
            .frame(width: 250)
            .background(Color.secondary.opacity(0.02))
            
            Divider()
            
            // Main Content Area
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    
                    // Header Status Info
                    VStack(alignment: .leading, spacing: 6) {
                        Text("CoreBluetooth GATT Server")
                            .font(.system(size: 20, weight: .bold))
                        Text("Sprint 1 Database Dashboard with Long Write Assembly & Subscribers")
                            .font(.Theme.bodyText)
                            .foregroundStyle(.secondary)
                    }
                    
                    if let error = discoveryVM.errorMessage {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                            Text(error)
                                .font(.Theme.bodyText)
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                    }
                    
                    // Grid Layout of Info Cards
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                        
                        // Bluetooth State Card
                        DashboardCard(
                            title: "Bluetooth State",
                            value: discoveryVM.bluetoothState,
                            iconName: discoveryVM.bluetoothState == "Powered On" ? "bluetooth.fill" : "bluetooth",
                            color: discoveryVM.bluetoothState == "Powered On" ? .blue : .secondary
                        )
                        
                        // Active Connections (Subscribers)
                        DashboardCard(
                            title: "GATT Subscribers",
                            value: "\(discoveryVM.subscribedCentralsCount) Active",
                            iconName: "personalhotspot",
                            color: discoveryVM.subscribedCentralsCount > 0 ? .green : .secondary
                        )
                        
                        // Advertising Identifier Card
                        DashboardCard(
                            title: "Advertising ID",
                            value: discoveryVM.advertisingIdentifier.isEmpty ? "Not Generated" : discoveryVM.advertisingIdentifier,
                            iconName: "qrcode",
                            color: .purple,
                            showCopy: !discoveryVM.advertisingIdentifier.isEmpty
                        )
                        
                        // Local Public Key Card
                        DashboardCard(
                            title: "Local Ed25519 Public Key",
                            value: identityVM.deviceIdentity?.publicKeyEd25519 ?? "Loading...",
                            iconName: "key.fill",
                            color: .orange,
                            showCopy: identityVM.deviceIdentity != nil
                        )
                    }
                    
                    // Interactive Test Panel (GATT Notify)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Send GATT Notify Payload")
                            .font(.Theme.sectionHeader)
                        
                        HStack(spacing: 12) {
                            TextField("Notification message...", text: $testNotificationText)
                                .textFieldStyle(.roundedBorder)
                                .font(.Theme.bodyText)
                            
                            Button(action: {
                                discoveryVM.sendTestNotification(testNotificationText)
                            }) {
                                HStack {
                                    Image(systemName: "paperplane.fill")
                                    Text("Broadcast")
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(discoveryVM.subscribedCentralsCount > 0 ? Color.blue : Color.gray, in: RoundedRectangle(cornerRadius: 6))
                                .foregroundStyle(.white)
                            }
                            .disabled(discoveryVM.subscribedCentralsCount == 0)
                            .buttonStyle(.plain)
                        }
                        .padding(12)
                        .background(Color.secondary.opacity(0.02), in: RoundedRectangle(cornerRadius: 8))
                    }
                    
                    // Debug Log Terminal
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("GATT Server Output Console")
                                .font(.Theme.sectionHeader)
                            Spacer()
                            Button("Clear Console", action: { discoveryVM.clearLogs() })
                                .buttonStyle(.borderless)
                                .font(.Theme.captionText)
                        }
                        
                        ScrollViewReader { scrollProxy in
                            ScrollView {
                                VStack(alignment: .leading, spacing: 6) {
                                    if discoveryVM.gattLogs.isEmpty {
                                        Text("Console idle.")
                                            .font(.Theme.captionText)
                                            .foregroundStyle(.secondary)
                                    } else {
                                        ForEach(discoveryVM.gattLogs, id: \.self) { logLine in
                                            Text(logLine)
                                                .font(.Theme.captionText)
                                                .foregroundStyle(.primary)
                                                .textSelection(.enabled)
                                                .id(logLine)
                                        }
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(height: 180)
                            .background(Color.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 8))
                            .onChange(of: discoveryVM.gattLogs) { _ in
                                if let lastLog = discoveryVM.gattLogs.last {
                                    withAnimation {
                                        scrollProxy.scrollTo(lastLog, anchor: .bottom)
                                    }
                                }
                            }
                        }
                    }
                    
                    // Paired Devices List Card
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Trusted Paired Devices")
                            .font(.Theme.sectionHeader)
                        
                        if trustedDevices.isEmpty {
                            HStack {
                                Spacer()
                                VStack(spacing: 8) {
                                    Image(systemName: "ipad.and.iphone")
                                        .font(.system(size: 24))
                                        .foregroundStyle(.secondary)
                                    Text("No trusted companion devices paired yet")
                                        .font(.Theme.bodyText)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 24)
                            .background(Color.secondary.opacity(0.03), in: RoundedRectangle(cornerRadius: 12))
                        } else {
                            VStack(spacing: 0) {
                                ForEach(trustedDevices) { device in
                                    HStack {
                                        Image(systemName: "phone.fill")
                                            .font(.system(size: 16))
                                            .foregroundStyle(.blue)
                                        
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(device.name)
                                                .font(.Theme.bodyText)
                                                .fontWeight(.semibold)
                                            Text(device.ipAddress)
                                                .font(.Theme.captionText)
                                                .foregroundStyle(.secondary)
                                        }
                                        
                                        Spacer()
                                        
                                        Text(device.pairingDate, style: .date)
                                            .font(.Theme.captionText)
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 14)
                                    
                                    if device.id != trustedDevices.last?.id {
                                        Divider()
                                    }
                                }
                            }
                            .background(Color.secondary.opacity(0.03), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    
                    // System Diagnostics Panel
                    VStack(alignment: .leading, spacing: 12) {
                        Text("System Diagnostics")
                            .font(.Theme.sectionHeader)
                        
                        VStack(spacing: 0) {
                            DiagnosticRow(label: "Bluetooth State", value: discoveryVM.bluetoothState, isOk: discoveryVM.bluetoothState == "Powered On")
                            Divider()
                            DiagnosticRow(label: "Advertising Active", value: discoveryVM.isAdvertising ? "Yes" : "No", isOk: discoveryVM.isAdvertising)
                            Divider()
                            DiagnosticRow(label: "GATT Service Registered", value: discoveryVM.isAdvertising ? "Yes (Service: 4F101A2B-...)" : "No", isOk: discoveryVM.isAdvertising)
                            Divider()
                            DiagnosticRow(label: "Subscribers Count", value: "\(discoveryVM.subscribedCentralsCount)", isOk: discoveryVM.subscribedCentralsCount > 0)
                            Divider()
                            DiagnosticRow(label: "Permissions Status", value: discoveryVM.bluetoothState == "Unsupported" || discoveryVM.bluetoothState == "Unauthorized" ? "Access Denied" : "Access Authorized", isOk: discoveryVM.bluetoothState != "Unsupported" && discoveryVM.bluetoothState != "Unauthorized")
                            Divider()
                            DiagnosticRow(label: "Local Network Status", value: "Sandbox Net Services Enabled", isOk: true)
                            Divider()
                            DiagnosticRow(label: "Advertising Identifier", value: discoveryVM.advertisingIdentifier.isEmpty ? "Not Generated" : discoveryVM.advertisingIdentifier, isOk: !discoveryVM.advertisingIdentifier.isEmpty)
                            Divider()
                            DiagnosticRow(label: "Service UUID", value: "4F101A2B-3C4D-5E6F-7A8B-9C0D1E2F3A4B", isOk: true)
                        }
                        .background(Color.secondary.opacity(0.03), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(24)
            }
        }
        .frame(minWidth: 720, minHeight: 520)
        .background(Color(NSColor.windowBackgroundColor))
        .sheet(isPresented: $isShowingPairing) {
            QrPairingView()
        }
        .task {
            // Load identity and trusted devices lists
            await identityVM.loadIdentity()
            trustedDevices = (try? await fetchDevicesUseCase.execute()) ?? []
            
            // Set initial state
            if let identity = identityVM.deviceIdentity {
                discoveryVM.advertisingIdentifier = identity.advertisingIdentifier
                pairingService.initiatePairing()
            }
        }

    }
}

// MARK: - Subviews
struct ProfileRow: View {
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Text(label)
                .font(.Theme.captionText)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.Theme.captionText)
                .foregroundStyle(.primary)
        }
    }
}

struct DashboardCard: View {
    let title: String
    let value: String
    let iconName: String
    let color: Color
    var showCopy = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: iconName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(color)
                
                Spacer()
                
                if showCopy {
                    Button(action: {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(value, forType: .string)
                    }) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Copy value to clipboard")
                }
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.Theme.captionText)
                    .foregroundStyle(.secondary)
                
                Text(value)
                    .font(.Theme.bodyText)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
        }
        .padding(14)
        .background(Color.secondary.opacity(0.03), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.secondary.opacity(0.08), lineWidth: 1)
        )
    }
}

struct DiagnosticRow: View {
    let label: String
    let value: String
    let isOk: Bool
    
    var body: some View {
        HStack {
            Text(label)
                .font(.Theme.bodyText)
                .foregroundStyle(.primary)
            Spacer()
            HStack(spacing: 6) {
                Circle()
                    .fill(isOk ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                Text(value)
                    .font(.Theme.captionText)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
    }
}

#Preview {
    ContentView()
}
