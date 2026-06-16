import Foundation

@MainActor
public protocol VerifyProofUseCaseProtocol {
    func execute(
        challenge: Data,
        receivedProofBase64: String,
        sessionKey: SessionKeys
    ) throws -> Bool
}

@MainActor
public final class VerifyProofUseCase: VerifyProofUseCaseProtocol {
    @Inject private var cryptoService: CryptoService
    
    public init() {}
    
    public func execute(
        challenge: Data,
        receivedProofBase64: String,
        sessionKey: SessionKeys
    ) throws -> Bool {
        let expectedProof = try cryptoService.calculateHmacProof(for: challenge, using: sessionKey)
        return expectedProof == receivedProofBase64
    }
}
