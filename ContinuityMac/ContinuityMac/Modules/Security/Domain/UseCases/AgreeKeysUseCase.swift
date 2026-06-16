import Foundation

@MainActor
public protocol AgreeKeysUseCaseProtocol {
    func execute(peerEphemeralPublicKeyBase64: String) throws -> SessionKeys
}

@MainActor
public final class AgreeKeysUseCase: AgreeKeysUseCaseProtocol {
    @Inject private var cryptoService: CryptoService
    
    public init() {}
    
    public func execute(peerEphemeralPublicKeyBase64: String) throws -> SessionKeys {
        try cryptoService.agreeSessionKey(peerEphemeralPublicKeyBase64: peerEphemeralPublicKeyBase64)
    }
}
