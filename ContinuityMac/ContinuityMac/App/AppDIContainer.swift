import Foundation

/// Application Dependency Injection Setup.
/// Registers all domain, data, and service dependencies during startup.
public struct AppDIContainer {
    
    /// Registers all modules' dependencies in the shared container.
    public static func registerDependencies() {
        let container = DependencyContainer.shared
        
        // MARK: - Core / Storage Services
        container.register(SecureStorage.self) {
            KeychainSecureStorage()
        }
        
        container.register(CoreDataStack.self) {
            CoreDataStack.shared
        }
        
        // MARK: - Security Module
        container.register(CryptoService.self) {
            CryptoServiceImpl()
        }
        container.register(GenerateKeyPairUseCaseProtocol.self) {
            GenerateKeyPairUseCase()
        }
        container.register(AgreeKeysUseCaseProtocol.self) {
            AgreeKeysUseCase()
        }
        container.register(VerifyProofUseCaseProtocol.self) {
            VerifyProofUseCase()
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
        container.register(StartBleAdvertisingUseCaseProtocol.self) {
            StartBleAdvertisingUseCase()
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
        container.register(RegisterTrustedDeviceUseCaseProtocol.self) {
            RegisterTrustedDeviceUseCase()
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
