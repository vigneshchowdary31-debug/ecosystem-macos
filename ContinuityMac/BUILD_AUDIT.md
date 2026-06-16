# Build Audit — Continuity macOS (Sprint 1)

This report details compilation warnings, potential runtime crash risks, incorrect patterns, and security risks identified in the current macOS codebase.

---

## 1. Compilation Status

- **Status**: Successful Build
- **Errors**: 0 (The missing `Combine` import in `QrPairingViewModel.swift` was resolved)
- **Warnings**: 1 (Harmless AppIntents metadata warnings in Xcode build logs: `warning: Metadata extraction skipped. No AppIntents.framework dependency found.`)

---

## 2. Identified Warnings & Runtime Crash Risks

### Issue 1: Force Unwrap Crash Risk in File Device Store
- **File**: [FileTrustedDeviceStore.swift](file:///Users/vigneshchowdary/Projects/EcosystemProject/ecosystem-macos/ContinuityMac/ContinuityMac/Modules/TrustedDevices/Data/Repositories/FileTrustedDeviceStore.swift)
- **Line**: 8
- **Severity**: HIGH
- **Root Cause**: Force-unwrapping the directory list using `.first!` on `urls(for: .applicationSupportDirectory, in: .userDomainMask)` will crash the process if the array is empty. Although rare, this can occur in sandboxed configurations or fresh test suites lacking standard paths.
- **Fix Recommendation**: Use a safe optional binding fallback:
  ```swift
  guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
      fatalError("Application Support directory not available.")
  }
  ```

### Issue 2: Dormant CoreData Initialization Crash Risk
- **File**: [CoreDataStack.swift](file:///Users/vigneshchowdary/Projects/EcosystemProject/ecosystem-macos/ContinuityMac/ContinuityMac/Modules/TrustedDevices/Data/DataSources/Database/CoreDataStack.swift)
- **Line**: 11-15
- **Severity**: MEDIUM (Dormant)
- **Root Cause**: The lazy property `persistentContainer` instantiates an `NSPersistentContainer` but does not invoke `loadPersistentStores` with a completion handler. If a client attempts to read/write using `viewContext` or save context, CoreData operations will crash because the persistent store was never loaded.
- **Fix Recommendation**: Load the persistent store inside the initialization closure or constructor, checking for errors. Since the application currently utilizes `FileTrustedDeviceStore` (JSON file storage) instead, this Core Data stack is registered in DI but never resolved. It should be fully implemented or removed.

### Issue 3: Concurrent Ephemeral Key Agreement State Pollution
- **File**: [CryptoServiceImpl.swift](file:///Users/vigneshchowdary/Projects/EcosystemProject/ecosystem-macos/ContinuityMac/ContinuityMac/Modules/Security/Data/Services/CryptoServiceImpl.swift)
- **Line**: 10, 50-62
- **Severity**: HIGH (Concurrency Risk)
- **Root Cause**: The ephemeral Curve25519 private key is held in a single instance variable: `private var activeEphemeralPrivateKey: Curve25519.KeyAgreement.PrivateKey?`. If multiple peer devices attempt pairing concurrently, a subsequent handshake will overwrite this field, causing the initial handshake to fail when resolving `agreeSessionKey`.
- **Fix Recommendation**: Return both private and public keys from the generation method or pass the generated private key reference into the agreement method. Ephemeral states must be stored in association with the connection transaction context (e.g., indexed by peripheral/central UUID) rather than stored globally on the singleton service.

### Issue 4: Concurrent GATT Write Packet Corruption
- **File**: [BleAdvertiserImpl.swift](file:///Users/vigneshchowdary/Projects/EcosystemProject/ecosystem-macos/ContinuityMac/ContinuityMac/Modules/Discovery/Data/Ble/BleAdvertiserImpl.swift)
- **Line**: 36, 164-175
- **Severity**: HIGH (Data Corruption Risk)
- **Root Cause**: The advertiser handles multi-packet MTU writes by appending fragments to a single `private var activeWriteBuffer = Data()` variable. If multiple Central devices attempt to write simultaneously, their write buffers will interleave and corrupt the received payload.
- **Fix Recommendation**: Map incoming write buffers by the writing client's identifier: `private var activeWriteBuffers = [UUID: Data]()` keyed on `request.central.identifier`.

---

## 3. Architecture & Patterns Review

### SwiftUI State Consistency
- In `ContentView.swift`, the `trustedDevices` array is loaded on `.task` launch but does not observe local changes. If a user deletes a trusted device, the UI does not dynamically refresh the grid list. It is recommended to use `@StateObject` with an repository publisher to automatically update.

### CPU Blocking on MainActor
- `CryptoServiceImpl.swift` is isolated to `@MainActor`. Cryptographic calculations (Ed25519 signature computation, ECDH key agreements) are CPU-bound and block the Main actor's execution loop.
- **Fix**: Make `CryptoService` methods non-isolated or move them to a separate background actor (`globalActor` or standard Swift concurrency task pool).
