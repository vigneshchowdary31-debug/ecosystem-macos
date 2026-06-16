import Foundation

public protocol RegisterTrustedDeviceUseCaseProtocol {
    func execute(device: TrustedDevice) async throws
}

public final class RegisterTrustedDeviceUseCase: RegisterTrustedDeviceUseCaseProtocol {
    @Inject private var repository: TrustedDevicesRepository
    
    public init() {}
    
    public func execute(device: TrustedDevice) async throws {
        try await repository.saveDevice(device)
    }
}
