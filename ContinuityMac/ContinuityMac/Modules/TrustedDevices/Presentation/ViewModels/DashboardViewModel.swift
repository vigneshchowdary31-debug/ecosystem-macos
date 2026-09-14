import Foundation
import Combine

@MainActor
public final class DashboardViewModel: ObservableObject {
    @Published public var trustedDevices: [TrustedDevice] = []
    
    @Inject private var trustedDeviceStore: TrustedDeviceStore
    private var cancellables = Set<AnyCancellable>()
    
    public init() {
        setupBindings()
    }
    
    private func setupBindings() {
        trustedDeviceStore.devicesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] devices in
                self?.trustedDevices = devices
            }
            .store(in: &cancellables)
    }
    
    public func removeDevice(id: String) {
        try? trustedDeviceStore.deleteDevice(id: id)
    }
}
