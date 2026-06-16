import Foundation

@MainActor
public protocol GenerateKeyPairUseCaseProtocol {
    func execute() throws -> String
}

@MainActor
public final class GenerateKeyPairUseCase: GenerateKeyPairUseCaseProtocol {
    @Inject private var cryptoService: CryptoService
    
    public init() {}
    
    public func execute() throws -> String {
        try cryptoService.generateEphemeralKeyPair()
    }
}
