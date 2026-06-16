import Foundation

/// Protocol interface representing the use case of fetching or generating the device's identity.
public protocol GetIdentityUseCaseProtocol {
    func execute() async throws -> DeviceIdentity
}

/// Use case implementation resolving IdentityManager via DI.
public final class GetIdentityUseCase: GetIdentityUseCaseProtocol {
    @Inject private var identityManager: IdentityManager
    
    public init() {}
    
    public func execute() async throws -> DeviceIdentity {
        try await identityManager.getIdentity()
    }
}
