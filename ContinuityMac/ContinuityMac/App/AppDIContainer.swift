import Foundation

/// Application Dependency Injection Setup.
/// Registers all domain, data, and service dependencies during startup conforming to Protocol V2.
public struct AppDIContainer {
    
    /// Registers all modules' dependencies in the shared container.
    public static func registerDependencies() {
        let container = DependencyContainer.shared
        
        // MARK: - Core / Storage / System Services
        container.register(SecureStorage.self) {
            KeychainSecureStorage()
        }
        
        container.register(NetworkInterfaceProvider.self) {
            DefaultNetworkInterfaceProvider()
        }
        
        // MARK: - Security Module
        container.register(CryptoService.self) {
            CryptoServiceImpl()
        }
        
        // MARK: - Identity Module
        container.register(IdentityManager.self) {
            IdentityManagerImpl()
        }
        container.register(GetIdentityUseCaseProtocol.self) {
            GetIdentityUseCase()
        }
        
        // MARK: - Discovery Module
        container.register(BleAdvertiser.self) {
            BleAdvertiserImpl()
        }
        
        // MARK: - Trusted Devices Module
        container.register(TrustedDeviceStore.self) {
            FileTrustedDeviceStore()
        }
        container.register(TrustedDevicesRepository.self) {
            TrustedDevicesRepositoryImpl()
        }
        container.register(FetchTrustedDevicesUseCaseProtocol.self) {
            FetchTrustedDevicesUseCase()
        }
        
        // MARK: - Pairing Module
        container.register(PerformPairingHandshakeUseCaseProtocol.self) {
            PerformPairingHandshakeUseCase()
        }
        container.register(PairingService.self) {
            PairingServiceImpl()
        }
    }
}
