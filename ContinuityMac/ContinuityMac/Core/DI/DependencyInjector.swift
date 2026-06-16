import Foundation

/// Dependency Injection Container protocol defining registration and resolution of dependencies.
public protocol DependencyResolver {
    func resolve<T>(_ type: T.Type) -> T
}

/// Main App Dependency Container.
/// Follows the Service Locator / Registry pattern to manage clean dependency lifecycles.
public final class DependencyContainer: DependencyResolver {
    public static let shared = DependencyContainer()
    
    private var factories = [String: () -> Any]()
    private var cache = [String: Any]()
    
    private init() {}
    
    /// Registers a dependency factory.
    public func register<T>(_ type: T.Type, factory: @escaping () -> T) {
        let key = String(reflecting: type)
        factories[key] = factory
    }
    
    /// Resolves and returns the requested dependency type.
    public func resolve<T>(_ type: T.Type) -> T {
        let key = String(reflecting: type)
        
        // Return cached instance if available (Singleton behavior fallback or cached scope)
        if let cached = cache[key] as? T {
            return cached
        }
        
        guard let factory = factories[key] else {
            fatalError("Dependency \(key) is not registered.")
        }
        
        let dependency = factory() as! T
        cache[key] = dependency
        return dependency
    }
    
    /// Clears cached dependencies (useful for testing or teardown).
    public func clearCache() {
        cache.removeAll()
    }
}

/// Property Wrapper to simplify property injection across ViewModels and Services.
@propertyWrapper
public struct Inject<T> {
    private var dependency: T
    
    public init() {
        self.dependency = DependencyContainer.shared.resolve(T.self)
    }
    
    public var wrappedValue: T {
        get { dependency }
        mutating set { dependency = newValue }
    }
}
