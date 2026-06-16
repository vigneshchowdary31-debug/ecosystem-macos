import Foundation

/// Implementation of IdentityManager isolated to the @MainActor.
@MainActor
public final class IdentityManagerImpl: IdentityManager {
    @Inject private var secureStorage: SecureStorage
    @Inject private var cryptoService: CryptoService
    
    private let deviceIdKey = "com.ecosystem.ContinuityMac.deviceId"
    private let advertisingIdentifierKey = "com.ecosystem.ContinuityMac.advertisingIdentifier"
    private let deviceNameKey = "com.ecosystem.ContinuityMac.deviceName"
    
    public init() {}
    
    public func getIdentity() async throws -> DeviceIdentity {
        if let existing = try readIdentityFromStorage() {
            return existing
        }



        
        // No identity exists: generate new device credentials
        let newId = UUID().uuidString
        let newAdId = UUID().uuidString
        
        // Fetch macOS Host localized name as initial device name
        let systemName = Host.current().localizedName ?? "macOS Device"
        
        try secureStorage.saveString(newId, forKey: deviceIdKey)
        try secureStorage.saveString(newAdId, forKey: advertisingIdentifierKey)
        try secureStorage.saveString(systemName, forKey: deviceNameKey)
        
        let publicKey = try cryptoService.getOrCreateLongTermPublicKey()
        
        return DeviceIdentity(
            deviceId: newId,
            name: systemName,
            advertisingIdentifier: newAdId,
            publicKeyEd25519: publicKey
        )
    }
    
    public func updateDeviceName(_ name: String) async throws -> DeviceIdentity {
        let currentIdentity = try await getIdentity()
        
        try secureStorage.saveString(name, forKey: deviceNameKey)
        
        return DeviceIdentity(
            deviceId: currentIdentity.deviceId,
            name: name,
            advertisingIdentifier: currentIdentity.advertisingIdentifier,
            publicKeyEd25519: currentIdentity.publicKeyEd25519
        )
    }
    
    private func readIdentityFromStorage() throws -> DeviceIdentity? {
        guard let deviceId = try secureStorage.getString(forKey: deviceIdKey),
              let advertisingIdentifier = try secureStorage.getString(forKey: advertisingIdentifierKey),
              let name = try secureStorage.getString(forKey: deviceNameKey) else {
            return nil
        }
        
        let publicKey = (try? cryptoService.getOrCreateLongTermPublicKey()) ?? ""
        
        return DeviceIdentity(
            deviceId: deviceId,
            name: name,
            advertisingIdentifier: advertisingIdentifier,
            publicKeyEd25519: publicKey
        )
    }
}
