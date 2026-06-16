import Foundation
import Combine
import SwiftUI

/// MVVM Presentation ViewModel managing the discovery/advertising and GATT UI state, isolated to @MainActor.
@MainActor
public final class DiscoveryViewModel: ObservableObject {
    @Published public var bluetoothState: String = BluetoothState.unknown.rawValue
    @Published public var isAdvertising: Bool = false
    @Published public var subscribedCentralsCount: Int = 0
    @Published public var advertisingIdentifier: String = ""
    @Published public var errorMessage: String?
    @Published public var gattLogs: [String] = []
    
    @Inject private var bleAdvertiser: BleAdvertiser
    @Inject private var identityManager: IdentityManager
    
    private var cancellables = Set<AnyCancellable>()
    
    public init() {
        setupBindings()
        log("GATT Server initial state configured.")
    }
    
    private func setupBindings() {
        bleAdvertiser.bluetoothStatePublisher
            .map { $0.rawValue }
            .receive(on: RunLoop.main)
            .assign(to: \.bluetoothState, on: self)
            .store(in: &cancellables)
            
        bleAdvertiser.isAdvertisingPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] active in
                self?.isAdvertising = active
                self?.log("Advertising state changed: \(active ? "Broadcasting" : "Offline")")
            }
            .store(in: &cancellables)
            
        bleAdvertiser.subscribedCentralsCountPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] count in
                let previous = self?.subscribedCentralsCount ?? 0
                self?.subscribedCentralsCount = count
                if count > previous {
                    self?.log("Client Central connected. Active Subscribers: \(count)")
                } else if count < previous {
                    self?.log("Client Central disconnected. Active Subscribers: \(count)")
                }
            }
            .store(in: &cancellables)
            
        bleAdvertiser.receivedWriteMessagePublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] message in
                self?.log("GATT Write: Received payload -> \(message)")
            }
            .store(in: &cancellables)
            
        bleAdvertiser.errorPublisher
            .map { $0.localizedDescription }
            .receive(on: RunLoop.main)
            .sink { [weak self] error in
                self?.errorMessage = error
                self?.log("Error: \(error)")
            }
            .store(in: &cancellables)
    }
    
    public func startAdvertising() {
        errorMessage = nil
        Task {
            do {
                let identity = try await identityManager.getIdentity()
                self.advertisingIdentifier = identity.advertisingIdentifier
                
                log("Configuring advertising with ID: \(identity.advertisingIdentifier)")
                bleAdvertiser.startAdvertising(
                    serviceUUIDString: "4F101A2B-3C4D-5E6F-7A8B-9C0D1E2F3A4B",
                    advertisingIdentifier: identity.advertisingIdentifier,
                    deviceName: identity.name
                )
            } catch {
                errorMessage = error.localizedDescription
                log("Failed to resolve identity: \(error.localizedDescription)")
            }
        }
    }
    
    public func stopAdvertising() {
        log("Stopping peripheral advertising...")
        bleAdvertiser.stopAdvertising()
    }
    
    public func sendTestNotification(_ message: String) {
        log("GATT Notify: Sending -> \(message)")
        bleAdvertiser.sendNotification(message: message)
    }
    
    public func clearLogs() {
        gattLogs.removeAll()
    }
    
    private func log(_ message: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        let timestamp = formatter.string(from: Date())
        gattLogs.append("[\(timestamp)] \(message)")
    }
}
