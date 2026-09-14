import Foundation
import Combine

private struct TrustedDeviceEnvelope: Codable {
    let version: Int
    let devices: [TrustedDevice]
}

/// Hardened implementation of TrustedDeviceStore writing versioned JSON atomically to Application Support.
@MainActor
public final class FileTrustedDeviceStore: TrustedDeviceStore {
    private let fileURL: URL
    private let devicesSubject = CurrentValueSubject<[TrustedDevice], Never>([])
    
    public var devicesPublisher: AnyPublisher<[TrustedDevice], Never> {
        devicesSubject.eraseToAnyPublisher()
    }
    
    nonisolated public static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent("com.ecosystem.ContinuityMac", isDirectory: true)
            .appendingPathComponent("trusted_devices.json")
    }
    
    public init(fileURL: URL = FileTrustedDeviceStore.defaultFileURL()) {
        self.fileURL = fileURL
        createDirectoryIfNeeded()
        // Initialize subject with current devices
        let initial = (try? readDevicesFromDisk()) ?? []
        devicesSubject.send(initial)
    }
    
    private func createDirectoryIfNeeded() {
        let directoryURL = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }
    
    public func saveDevice(_ device: TrustedDevice) throws {
        var devices = try getAllDevices()
        if let index = devices.firstIndex(where: { $0.deviceId.lowercased() == device.deviceId.lowercased() }) {
            devices[index] = device
        } else {
            devices.append(device)
        }
        
        let envelope = TrustedDeviceEnvelope(version: 2, devices: devices)
        let data = try JSONEncoder().encode(envelope)
        try data.write(to: fileURL, options: .atomic)
        
        devicesSubject.send(devices)
    }
    
    public func getDevice(id: String) throws -> TrustedDevice? {
        let devices = try getAllDevices()
        return devices.first(where: { $0.deviceId.lowercased() == id.lowercased() })
    }
    
    public func getAllDevices() throws -> [TrustedDevice] {
        try readDevicesFromDisk()
    }
    
    public func deleteDevice(id: String) throws {
        var devices = try getAllDevices()
        devices.removeAll(where: { $0.deviceId.lowercased() == id.lowercased() })
        
        let envelope = TrustedDeviceEnvelope(version: 2, devices: devices)
        let data = try JSONEncoder().encode(envelope)
        try data.write(to: fileURL, options: .atomic)
        
        devicesSubject.send(devices)
    }
    
    private func readDevicesFromDisk() throws -> [TrustedDevice] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }
        
        let data = try Data(contentsOf: fileURL)
        if data.isEmpty { return [] }
        
        do {
            // First try versioned envelope (v2)
            let envelope = try JSONDecoder().decode(TrustedDeviceEnvelope.self, from: data)
            return envelope.devices
        } catch {
            // Fallback: try raw legacy array
            if let legacyDevices = try? JSONDecoder().decode([TrustedDevice].self, from: data) {
                // Auto-migrate to v2 envelope
                let envelope = TrustedDeviceEnvelope(version: 2, devices: legacyDevices)
                if let migratedData = try? JSONEncoder().encode(envelope) {
                    try? migratedData.write(to: fileURL, options: .atomic)
                }
                return legacyDevices
            }
            
            // File is corrupted: perform recovery backup
            print("[TrustedDeviceStore] Warning: File corrupted. Recovering...")
            let timestamp = Int(Date().timeIntervalSince1970)
            let backupURL = fileURL.appendingPathExtension("corrupted-\(timestamp).bak")
            try? FileManager.default.moveItem(at: fileURL, to: backupURL)
            return []
        }
    }
}
