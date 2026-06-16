# Android Compatibility Report — Continuity macOS

This report reviews the compatibility of the Continuity macOS implementation with the companion Android client requirements.

---

## 1. GATT UUID Configuration Compatibility

The GATT Service database configuration on macOS matches Android specifications exactly:

| Attribute | Expected UUID | macOS Code Value | Status |
|---|---|---|---|
| **Service UUID** | `4F101A2B-3C4D-5E6F-7A8B-9C0D1E2F3A4B` | `4F101A2B-3C4D-5E6F-7A8B-9C0D1E2F3A4B` | **COMPATIBLE** |
| **Write Characteristic** | `4F101A2C-3C4D-5E6F-7A8B-9C0D1E2F3A4B` | `4F101A2C-3C4D-5E6F-7A8B-9C0D1E2F3A4B` | **COMPATIBLE** |
| **Notify Characteristic**| `4F101A2D-3C4D-5E6F-7A8B-9C0D1E2F3A4B` | `4F101A2D-3C4D-5E6F-7A8B-9C0D1E2F3A4B` | **COMPATIBLE** |

- **Properties & Permissions**:
  - The Write characteristic supports `.write` and `.writeWithoutResponse` with `.writeable` permissions.
  - The Notify characteristic supports `.notify` properties with `.readable` permissions.
  - This configuration matches Android client expectations for full-duplex GATT messaging.

---

## 2. QR Code Payload Compatibility

- **Format**: `identity_continuity:<deviceId>,<name>,<advertisingIdentifier>,<publicKeyEd25519>`
- **macOS Generation**:
  ```swift
  let payload = "identity_continuity:\(identity.deviceId),\(identity.name),\(identity.advertisingIdentifier),\(identity.publicKeyEd25519)"
  ```
- **Status**: **COMPATIBLE**
- **Analysis**: The generated CSV layout matches the expected Android QR reader parser format exactly. Field offsets (0: deviceId, 1: name, 2: advertisingIdentifier, 3: publicKeyEd25519) are identical.

---

## 3. BLE Advertising & Discovery Incompatibility (CRITICAL)

- **Expected Behavior**: The macOS app advertises its stable `advertisingIdentifier` (UUID) in the BLE manufacturer data. The Android client scans for this manufacturer data, matches it against the scanned QR code payload, and connects to the correct physical device.
- **macOS Implementation**:
  ```swift
  let adUUID = UUID(uuidString: advertisingIdentifier)!
  let uuidData = withUnsafeBytes(of: adUUID.uuid) { Data($0) }
  var manufacturerData = Data()
  manufacturerData.append(0xFF)
  manufacturerData.append(0xFF)
  manufacturerData.append(uuidData)
  
  let adData: [String: Any] = [
      CBAdvertisementDataServiceUUIDsKey: [serviceUUID],
      CBAdvertisementDataManufacturerDataKey: manufacturerData
  ]
  peripheralManager?.startAdvertising(adData)
  ```
- **Incompatibility**: **NOT COMPATIBLE (OS LIMITATION)**
- **Root Cause**: On Apple platforms (iOS/macOS), the `CBPeripheralManager` **ignores** `CBAdvertisementDataManufacturerDataKey` when broadcasting in peripheral mode. Only service UUID arrays and local names are allowed in the broadcast packet. Therefore, the Android client's BLE scanner will find a device advertising the service UUID, but the manufacturer data field will be missing.
- **Mitigation Recommendation**:
  1. The Android client connects to any candidate peripheral advertising the Continuity Service UUID, reads an identity characteristic, or challenges it to prove ownership.
  2. The macOS app broadcasts its `advertisingIdentifier` in the Local Name field (if short enough, though names are limited to 26-29 bytes) instead of manufacturer data.

---

## 4. Cryptographic Compatibility

### Ed25519 Public Keys & Signatures
- **Format**: Raw 32-byte public key representation base64-encoded.
- **Status**: **COMPATIBLE**
- **Analysis**: Apple CryptoKit `Curve25519.Signing` uses raw bytes (32-byte representation), which is the standard format for Ed25519 public keys. Android libraries (such as Tink or Tink-adjacent security libraries) match this formatting.

### X25519 Ephemeral Key Agreements & HKDF
- **Format**: Curve25519 key agreements using HKDF SHA-256 derivation.
- **Status**: **CONDITIONAL COMPATIBILITY**
- **Analysis**:
  - macOS calculates shared secrets and derives keys via:
    ```swift
    let sessionKey = sharedSecret.hkdfDerivedSymmetricKey(
        using: SHA256.self,
        salt: Data(),
        sharedInfo: Data(),
        outputByteCount: 32
    )
    ```
  - This uses **empty salt** (`Data()`) and **empty sharedInfo** (`Data()`).
  - **Incompatibility Risk**: If the Android Tink/Crypto implementation specifies a custom salt or info parameter, the resulting derived key will differ! Both platforms must align on using empty salt and info parameters.

### HMAC Session Proofs
- **Format**: HMAC-SHA256 computed over the 16-byte random challenge, using the derived session key.
- **Status**: **COMPATIBLE**
- **Analysis**: Both platforms use standard HMAC-SHA256 signatures, encoded as Base64.
