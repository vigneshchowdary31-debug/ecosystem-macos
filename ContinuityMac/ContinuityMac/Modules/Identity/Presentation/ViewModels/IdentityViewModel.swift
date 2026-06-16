import Foundation
import Combine

/// MVVM ViewModel managing identity state for the presentation layer.
public final class IdentityViewModel: ObservableObject {
    @Published public private(set) var deviceIdentity: DeviceIdentity?
    @Published public private(set) var isLoading: Bool = false
    @Published public var errorMessage: String?
    
    @Inject private var getIdentityUseCase: GetIdentityUseCaseProtocol
    
    public init() {}
    
    /// Triggers loading of local macOS device identity.
    @MainActor
    public func loadIdentity() async {
        isLoading = true
        errorMessage = nil
        do {
            deviceIdentity = try await getIdentityUseCase.execute()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
