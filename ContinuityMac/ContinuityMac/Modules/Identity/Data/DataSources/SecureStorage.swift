import Foundation

/// Protocol representing access to Keychain or equivalent secure enclave storage for cryptographic keys.
@MainActor
public protocol SecureStorage {
    /// Save sensitive string data for a key.
    func saveString(_ value: String, forKey key: String) throws
    
    /// Retrieve sensitive string data for a key.
    func getString(forKey key: String) throws -> String?
    
    /// Save sensitive raw data bytes.
    func saveData(_ data: Data, forKey key: String) throws
    
    /// Retrieve sensitive raw data bytes.
    func getData(forKey key: String) throws -> Data?
    
    /// Delete data associated with a key.
    func delete(forKey key: String) throws
}
