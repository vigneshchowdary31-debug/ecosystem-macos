# Project Inventory — Continuity macOS (Sprint 1)

This document provides a detailed inventory of the folder structure, source files, classes, interfaces, and dependency injections established in the `ContinuityMac` project.

---

## 1. Directory Structure

```text
ContinuityMac/
├── App/
│   └── AppDIContainer.swift               # Registers dependencies in the Service Locator registry
├── Assets.xcassets                        # Colors, icons, and styling assets
├── ContinuityMacApp.swift                 # Application entry point
├── ContentView.swift                      # Main control center dashboard and debug logs view
├── Core/
│   ├── DI/
│   │   └── DependencyInjector.swift       # Custom service locator and `@Inject` property wrapper
│   └── PackageDependencies.swift          # Architectural documentation of framework dependencies
├── DesignSystem/
│   └── Theme/
│       ├── Color+Theme.swift              # Visual color design tokens
│       └── Font+Theme.swift               # HIG typography design tokens
└── Modules/
    ├── Discovery/
    │   ├── Data/
    │   │   └── Ble/
    │   │       └── BleAdvertiserImpl.swift # CBPeripheralManager wrapper & GATT Database setup
    │   ├── Domain/
    │   │   ├── Interfaces/
    │   │   │   └── BleAdvertiser.swift    # Bluetooth advertiser/GATT server domain interface
    │   │   ├── Models/
    │   │   │   └── DiscoveredDevice.swift # Data model representing discovered peer devices (unused)
    │   │   └── UseCases/
    │   │       └── StartBleAdvertisingUseCase.swift # Starts BLE advertising domain action
    │   └── Presentation/
    │       └── ViewModels/
    │           └── DiscoveryViewModel.swift # ViewModel binding BLE updates to UI console log
    ├── Identity/
    │   ├── Data/
    │   │   ├── DataSources/
    │   │   │   ├── SecureStorage.swift     # Interface defining CRUD for keychain values
    │   │   │   └── KeychainSecureStorage.swift # Implementation wrapping Apple's SecItem APIs
    │   │   └── Repositories/
    │   │       ├── IdentityManagerImpl.swift # Generates, loads, and updates local device profile
    │   │       └── IdentityRepositoryImpl.swift # Unused repository stub
    │   ├── Domain/
    │   │   ├── Interfaces/
    │   │   │   ├── IdentityManager.swift   # Profile generation interface
    │   │   │   └── IdentityRepository.swift # Unused repository contract
    │   │   ├── Models/
    │   │   │   └── DeviceIdentity.swift    # Holds Device UUID, Ad ID, public keys, and local names
    │   │   └── UseCases/
    │   │       └── GetIdentityUseCase.swift # Action wrapper to obtain device credentials
    │   └── Presentation/
    │       └── ViewModels/
    │           └── IdentityViewModel.swift # ViewModel wrapping identity fetching
    ├── Pairing/
    │   ├── Data/
    │   │   └── Services/
    │   │       └── PairingServiceImpl.swift # Unimplemented placeholder service
    │   ├── Domain/
    │   │   ├── Interfaces/
    │   │   │   └── PairingService.swift    # Handshake orchestration interface
    │   │   ├── Models/
    │   │   │   ├── PairingState.swift      # Multi-step state machine enum for pairing
    │   │   │   └── QrPairingPayload.swift  # Model parsed from Android scanned QR codes
    │   │   └── UseCases/
    │   │       └── PerformPairingHandshakeUseCase.swift # Cryptographic pairing handshake stub
    │   └── Presentation/
    │       └── ViewModels/
    │           ├── PairingViewModel.swift  # Orchestration ViewModel (unused by views)
    │           └── QrPairingViewModel.swift # Formulates payload and generates QR Code NSImage
    │       └── Views/
    │           └── QrPairingView.swift     # Fullscreen glassmorphic modal displaying the QR card
    ├── Security/
    │   ├── Data/
    │   │   └── Services/
    │   │       └── CryptoServiceImpl.swift # CryptoKit wrapper for Ed25519, X25519 ECDH, HKDF, HMAC
    │   ├── Domain/
    │   │   ├── Interfaces/
    │   │   │   └── CryptoService.swift     # Primitives contract (signing, DH agreement, proofs)
    │   │   ├── Models/
    │   │   │   ├── SessionKeys.swift       # Holds agreed symmetric key data
    │   │   │   └── SessionProof.swift      # Challenge bytes and calculated signature proofs
    │   │   └── UseCases/
    │   │       ├── AgreeKeysUseCase.swift  # Computes X25519 keys
    │   │       ├── GenerateKeyPairUseCase.swift # Computes ephemeral keys
    │   │       └── VerifyProofUseCase.swift # Validates peer proofs
    └── TrustedDevices/
        ├── Data/
        │   ├── DataSources/
        │   │   └── Database/
        │   │       └── CoreDataStack.swift # Unused local database persistent container stub
        │   └── Repositories/
        │       ├── FileTrustedDeviceStore.swift # Write/Reads trusted devices json atomically
        │       └── TrustedDevicesRepositoryImpl.swift # Delegates persistence to FileTrustedDeviceStore
        ├── Domain/
        │   ├── Interfaces/
        │   │   ├── TrustedDeviceStore.swift # persistence storage interface
        │   │   └── TrustedDevicesRepository.swift # domain repository contract
        │   ├── Models/
        │   │   └── TrustedDevice.swift     # Metadata model representing paired trusted devices
        │   └── UseCases/
        │       ├── FetchTrustedDevicesUseCase.swift # Retrieves trusted devices
        │       └── RegisterTrustedDeviceUseCase.swift # Inserts new trusted devices
```

---

## 2. Major Classes & Components

| Component | Responsibility | Scope / Lifecycle |
|---|---|---|
| `DependencyContainer` | Custom registry implementing Service Locator; provides registration and retrieval of modules. | Singleton (`shared`) |
| `KeychainSecureStorage` | Directly executes Keychain `SecItem` services (Add, Delete, CopyMatching) for device keys and UUIDs. | Shared instance |
| `CryptoServiceImpl` | Generates Ed25519 signing keys, generates X25519 key agreements, performs ECDH, runs HKDF SHA256, and creates HMAC proofs. | Shared instance |
| `IdentityManagerImpl` | Checks Keychain for existing credentials; generates and writes UUIDs and Host localized names if missing. | Shared instance |
| `BleAdvertiserImpl` | Drives OS `CBPeripheralManager` delegate; configures GATT database services/characteristics; handles MTU writes. | Shared instance |
| `FileTrustedDeviceStore` | Resolves JSON serialization of trusted devices locally in `~/Library/Application Support/com.ecosystem.ContinuityMac/`. | Shared instance |
| `QrPairingViewModel` | Dynamically triggers identity loading, compiles the CSV string, and creates high-contrast `NSImage` QR codes. | View lifecycle |

---

## 3. Dependency Relationships

The diagram below represents how modules interact under Clean Architecture boundaries:

```mermaid
graph TD
    subgraph Presentation Layer
        ContentView[ContentView.swift]
        QrPairingView[QrPairingView.swift]
        DiscoveryViewModel[DiscoveryViewModel]
        QrPairingViewModel[QrPairingViewModel]
        IdentityViewModel[IdentityViewModel]
    end

    subgraph Domain Layer (Contracts & UseCases)
        GetIdentityUseCase[GetIdentityUseCase]
        StartBleAdvertisingUseCase[StartBleAdvertisingUseCase]
        FetchTrustedDevicesUseCase[FetchTrustedDevicesUseCase]
        
        IdentityManager[IdentityManager Contract]
        BleAdvertiser[BleAdvertiser Contract]
        TrustedDeviceStore[TrustedDeviceStore Contract]
        CryptoService[CryptoService Contract]
    end

    subgraph Data Layer (Implementations)
        IdentityManagerImpl[IdentityManagerImpl]
        BleAdvertiserImpl[BleAdvertiserImpl]
        FileTrustedDeviceStore[FileTrustedDeviceStore]
        CryptoServiceImpl[CryptoServiceImpl]
        KeychainSecureStorage[KeychainSecureStorage]
    end

    %% Presentation to UseCase links
    ContentView --> DiscoveryViewModel
    ContentView --> IdentityViewModel
    QrPairingView --> QrPairingViewModel
    
    DiscoveryViewModel --> BleAdvertiser
    DiscoveryViewModel --> IdentityManager
    QrPairingViewModel --> IdentityManager
    IdentityViewModel --> GetIdentityUseCase

    %% UseCase to Interface links
    GetIdentityUseCase --> IdentityManager
    StartBleAdvertisingUseCase --> BleAdvertiser
    FetchTrustedDevicesUseCase --> TrustedDeviceStore

    %% Interface implementations
    IdentityManagerImpl -.-> IdentityManager
    BleAdvertiserImpl -.-> BleAdvertiser
    FileTrustedDeviceStore -.-> TrustedDeviceStore
    CryptoServiceImpl -.-> CryptoService

    %% Details
    IdentityManagerImpl --> KeychainSecureStorage
    IdentityManagerImpl --> CryptoService
    CryptoServiceImpl --> KeychainSecureStorage
```
