import Foundation

public protocol FetchTrustedDevicesUseCaseProtocol {
    func execute() async throws -> [TrustedDevice]
}

public final class FetchTrustedDevicesUseCase: FetchTrustedDevicesUseCaseProtocol {
    @Inject private var repository: TrustedDevicesRepository
    
    public init() {}
    
    public func execute() async throws -> [TrustedDevice] {
        try await repository.fetchAllDevices()
    }
}
