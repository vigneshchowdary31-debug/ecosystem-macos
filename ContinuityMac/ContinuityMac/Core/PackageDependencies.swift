import Foundation

/// Architectural documentation/registry for Swift Package and System Framework Dependencies.
/// Defines dependencies required by each module under Sprint 1 architecture constraints.
public struct PackageDependencies {
    
    public struct ModuleDependency {
        public let moduleName: String
        public let dependencies: [String]
        public let description: String
    }
    
    /// List of modules and their dependencies
    public static let requiredDependencies: [ModuleDependency] = [
        ModuleDependency(
            moduleName: "Identity",
            dependencies: ["System Keychain Services"],
            description: "Relies on Keychain services wrapper for secure persistence of deviceId and Ed25519 keys."
        ),
        ModuleDependency(
            moduleName: "Security",
            dependencies: ["CryptoKit (System)", "Security (System)"],
            description: "Uses system CryptoKit framework for Curve25519, SHA256, and HMAC-SHA256 operations."
        ),
        ModuleDependency(
            moduleName: "Discovery",
            dependencies: ["CoreBluetooth (System)"],
            description: "Uses CBPeripheralManager to advertise continuity service uuid and manufacturer data payload."
        ),
        ModuleDependency(
            moduleName: "Pairing",
            dependencies: ["CoreBluetooth (System)", "Security Module", "Identity Module"],
            description: "Orchestrates pairing handshake using security key agreement and identity verification."
        ),
        ModuleDependency(
            moduleName: "TrustedDevices",
            dependencies: ["CoreData (System)"],
            description: "Stores trusted devices persistently using CoreData local database entity models."
        ),
        ModuleDependency(
            moduleName: "DesignSystem",
            dependencies: ["SwiftUI (System)"],
            description: "Provides common theme palettes, typography configs, and shared premium view components."
        )
    ]
}
