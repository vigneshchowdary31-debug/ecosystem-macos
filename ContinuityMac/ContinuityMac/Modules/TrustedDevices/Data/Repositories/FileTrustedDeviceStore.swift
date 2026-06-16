import Foundation

/// Production implementation of TrustedDeviceStore writing JSON atomically to Application Support.
@MainActor
public final class FileTrustedDeviceStore: TrustedDeviceStore {
    private let fileURL: URL
    
    public init(fileURL: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        .appendingPathComponent("com.ecosystem.ContinuityMac")
        .appendingPathComponent("trusted_devices.json")) {
        self.fileURL = fileURL
        createDirectoryIfNeeded()
    }
    
    private func createDirectoryIfNeeded() {
        let directoryURL = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }
    
    public func saveDevice(_ device: TrustedDevice) throws {
        var devices = try getAllDevices()
        if let index = devices.firstIndex(where: { $0.deviceId == device.deviceId }) {
            devices[index] = device
        } else {
            devices.append(device)
        }
        let data = try JSONEncoder().encode(devices)
        try data.write(to: fileURL, options: .atomic)
    }
    
    public func getDevice(id: String) throws -> TrustedDevice? {
        let devices = try getAllDevices()
        return devices.first(where: { $0.deviceId == id })
    }
    
    public func getAllDevices() throws -> [TrustedDevice] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode([TrustedDevice].self, from: data)
    }
    
    public func deleteDevice(id: String) throws {
        var devices = try getAllDevices()
        devices.removeAll(where: { $0.deviceId == id })
        let data = try JSONEncoder().encode(devices)
        try data.write(to: fileURL, options: .atomic)
    }
}
