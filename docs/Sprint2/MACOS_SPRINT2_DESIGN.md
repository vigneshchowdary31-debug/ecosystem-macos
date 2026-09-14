# macOS Sprint 2 Design Decision Document: Universal Clipboard

**Document Version:** 2.0.0
**Authoritative Protocol Specification:** `ecosystem-shared-docs/protocol/SYNC_CHANNEL_V1.md` (Single Source of Truth)
**Target Sprint:** Sprint 2 (Universal Clipboard)
**Target Platform:** macOS (Apple Silicon & Intel, macOS 14+)
**Companion Platform:** Android (API 26+, Samsung / Google Pixel)
**Status:** ALIGNED WITH SYNC_CHANNEL_V1.md

---

## 1. Network Architecture

### 1.1 Topology and Roles *(defined by SYNC_CHANNEL_V1.md §3.1)*
* **macOS Role:** **WebSocket Server** (`NWListener` via Apple's native `Network.framework`).
* **Android Role:** **WebSocket Client** (`OkHttp WebSocket`).
* **Network Medium:** **Local Wi-Fi / Local Area Network (LAN)** exclusively. Both devices must be on the same local subnet / broadcast domain.
* **Separation of Concerns (BLE vs. Wi-Fi):**
  * **Bluetooth Low Energy (BLE)**: Strictly restricted to Sprint 1 pairing and identity establishment.
  * **Wi-Fi / LAN**: Transports 100% of clipboard synchronization payloads, heartbeats, and acknowledgments.
  * **Normative Rule:** BLE GATT characteristics **must never** be used as a transport for clipboard data.

### 1.2 Single Sync-Enabled Device Rule *(defined by SYNC_CHANNEL_V1.md §12.2)*
* To prevent race conditions, ping-pong loops, and multi-peer broadcast storms, the Mac allows **at most one** paired Android device to have clipboard sync enabled at any given time.
* The Mac UI presents a dedicated per-device toggle: **"Allow Clipboard Sync"** (default: **OFF**).
* If the user toggles sync **ON** for Device B while Device A has sync enabled, the Mac automatically disables sync for Device A and terminates Device A's active session with Close Code `4003` (Revoked or sync disabled).
* Only one active WebSocket sync connection is accepted at a time. If an incoming connection arrives while another session is established, the Mac rejects the new connection with Close Code `4004` (Busy).

---

## 2. Device Discovery

```
┌────────────────────────────────────────────────────────────────────────┐
│                        Device Discovery Strategy                       │
│                                                                        │
│  Fast Path (Parallel with NSD):                                        │
│  Android ────────── TCP Connect (3.0s timeout) ──────────► Mac         │
│  1. Cached IP:Port (if known)                                          │
│  2. Fallback: lastKnownIpAddress:52790                                 │
│                                                                        │
│  mDNS / Bonjour (Parallel / Fallback):                                 │
│  Android ────────── NsdManager Scan ─────────────────────► Mac         │
│  Query: _connectflow._tcp.local. (Filtered by idh TXT record)          │
└────────────────────────────────────────────────────────────────────────┘
```

### 2.1 Bonjour / mDNS Service *(defined by SYNC_CHANNEL_V1.md §3.1, §3.2)*
* **Service Type:** `_connectflow._tcp`
* **Domain:** `local.`
* **Host Name:** Local Mac host name.
* **TXT Records (Strictly Limited to 2 Keys)**:
  | Key | Value | Description |
  |---|---|---|
  | `v` | `1` | Protocol channel version (`ASCII "1"`). |
  | `idh` | `16 lower-case hex` | Truncated HMAC identifier binding the service to the paired Mac device. |

* **Calculation of `idh` *(defined by SYNC_CHANNEL_V1.md §3.3)*:**
  $$\text{idh} = \text{first 8 bytes of } \text{HMAC-SHA256}(\text{key} = \text{ASCII "ConnectFlow-Sync/idh"}, \text{data} = \text{idM}) \text{ formatted as 16 lower-case hex digits}$$
  *(where $\text{idM}$ is the 16-byte raw UUID of the Mac identity established during Sprint 1).*
* **Privacy Requirement:** The TXT record **must not** contain the plaintext device ID, device name, or port number. The port is published solely in the DNS SRV record.

### 2.2 Port Selection *(defined by SYNC_CHANNEL_V1.md §3.4)*
* **Default Port:** `52790`.
* **Binding Strategy on macOS:**
  1. macOS `NWListener` attempts to bind to default TCP port `52790`.
  2. If port `52790` is already occupied, `NWListener` falls back to binding port `0` (ephemeral port assigned by kernel).
  3. The active bound port is published in the Bonjour SRV record.

### 2.3 Fast-Path Connection *(defined by SYNC_CHANNEL_V1.md §3.5)*
* Android initiates a **3.0-second TCP connect** to the cached IP:port (if available) and `lastKnownIpAddress:52790` in parallel with active mDNS discovery.
* If direct TCP connect succeeds, Android proceeds immediately with HTTP/WebSocket upgrade, cancelling active mDNS queries to minimize connection latency.
* If the fast-path connection fails or times out, Android resolves the service via mDNS, verifies matching `idh`, and connects to the SRV target.

---

## 3. WebSocket Transport Specification

### 3.1 HTTP Upgrade & Subprotocol *(defined by SYNC_CHANNEL_V1.md §4.1)*
* **Path:** `/connectflow/sync`
* **Subprotocol:** `connectflow.sync.v1`
* **Frame Type:** **Binary Frames** (`0x02`) exclusively. Text frames are prohibited; receiving a text frame closes the connection with code `1002` (Protocol Error).

### 3.2 Wire Framing *(defined by SYNC_CHANNEL_V1.md §5.1)*
All frames over WebSocket conform to the unified envelope:
```
 0                   1                   2                   3
 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
|  channelVer   |  messageType  |          payloadLen           |
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
|                            payload                            |
|                              ...                              |
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
```
* `channelVersion` (`1 byte`): Must be `0x01`. Any other value causes immediate close with code `4007`.
* `messageType` (`1 byte`):
  * `0x01` = C1 (Android Handshake Init)
  * `0x02` = S1 (Mac Handshake Response)
  * `0x03` = C2 (Android Handshake Confirm)
  * `0x10` = RECORD (Encrypted application record)
* `payloadLen` (`2 bytes`, Big-Endian UInt16): Byte length of the following payload.

### 3.3 Message Size Limits *(defined by SYNC_CHANNEL_V1.md §5.1, §9.3)*
* **Handshake Frames (C1, S1, C2):** Maximum `1,024 bytes`.
* **Record Frame Wire Size:** Maximum `263,168 bytes` (6-byte header + 263,146 bytes ciphertext + 16-byte AEAD tag). Frames exceeding this limit close the connection with WebSocket Close Code `1009` (Message Too Big).
* **Maximum Plaintext Text Payload:** `262,144 bytes` (256 KiB) of valid UTF-8.
* **Maximum URL Length:** `2,048 bytes`.

### 3.4 Connection Lifecycle & Timeouts *(defined by SYNC_CHANNEL_V1.md §4.4)*
* **Upgrade Timeout:** **5.0 seconds** from TCP accept to WebSocket upgrade completion.
* **Per-Step Handshake Timeout:** **5.0 seconds** maximum per handshake frame.
* **Establishment Timeout:** Total elapsed time from upgrade to secure channel establishment must not exceed **10.0 seconds**.
* **Heartbeat Ping / Pong:**
  * Android client emits WebSocket Ping (`0x09`) every **15 seconds**.
  * macOS server responds with Pong (`0x0A`) immediately (and MAY also emit pings).
* **Idle Timeout on macOS:** If no frame (data or ping) is received for **45 seconds**, macOS closes the connection with code `1006` (Abnormal Closure).
* **Maximum Session Lifetime:** **24 hours**. macOS gracefully terminates the connection after 24 hours with code `4005` (Channel Closing) to force ephemeral key renewal.

### 3.5 WebSocket Close Codes *(defined by SYNC_CHANNEL_V1.md §14.1)*
| Code | Name | Meaning |
|---|---|---|
| `1000` | Normal Closure | Clean shutdown |
| `1002` | Protocol Error | Framing violation, text frame received, or malformed data |
| `1006` | Abnormal Closure | Network drop or ping timeout (45s) |
| `1009` | Message Too Big | Frame exceeded wire length limit (1,024 B or 263,168 B) |
| `4001` | Auth Failed | Unknown device, untrusted key, or invalid Ed25519 signature |
| `4002` | Protocol/Framing Error | Invalid TLV, sequence gap/regression, or bad AEAD tag |
| `4003` | Revoked / Disabled | Paired device revoked or "Allow Clipboard Sync" toggle is OFF |
| `4004` | Busy | Another paired device is currently connected to Mac |
| `4005` | Channel Closing | Clean session termination or 24-hour limit reached |
| `4006` | Internal Error | Unhandled runtime or system exception |
| `4007` | Unsupported Version | `channelVersion != 0x01` |

---

## 4. Secure Channel & Cryptographic Handshake

> [!IMPORTANT]
> **Zero Key Reuse**: The ephemeral session key $K$ derived during Sprint 1 BLE pairing was wiped immediately at handshake completion. Sprint 2 **must never** reuse or resurrect Sprint 1 session keys.

### 4.1 Handshake Sequence *(defined by SYNC_CHANNEL_V1.md §6)*

```mermaid
sequenceDiagram
    autonumber
    participant A as Android (Client)
    participant M as macOS (Server)

    Note over A,M: WebSocket Upgrade (Path: /connectflow/sync, Subprotocol: connectflow.sync.v1)

    A->>M: C1 (idA, ephA, nonceA, targetIdM)
    Note over M: Verify targetIdM == idM<br/>Verify idA paired & sync enabled (else 4003)<br/>Verify no other active session (else 4004)<br/>Generate (skM, ephM), nonceM<br/>Compute SS = X25519(skM, ephA)<br/>Compute T, TH, and H<br/>Derive K_A2M, K_M2A via HKDF-SHA256<br/>Sign AuthInput_M with Ed25519 skM
    M->>A: S1 (idM, ephM, nonceM, sigM)

    Note over A: Verify idM == targetIdM<br/>Compute SS = X25519(skA, ephM)<br/>Compute T, TH, and H<br/>Verify sigM using stored pkM (else 4001)<br/>Derive K_A2M, K_M2A via HKDF-SHA256<br/>Sign AuthInput_A with Ed25519 skA
    A->>M: C2 (sigA)

    Note over M: Verify sigA using stored pkA (else 4001)<br/>Wipe ephemeral skM & SS<br/>Set seq_tx = 0, seq_rx = 0
    M->>A: RECORD(seq=0, appType=READY) [Encrypted under K_M2A]

    Note over A: Decrypt READY (seq=0)<br/>Set seq_tx = 0, seq_rx = 1
    Note over A,M: Secure Channel Established (AES-256-GCM)
```

### 4.2 Handshake TLV Message Payloads *(defined by SYNC_CHANNEL_V1.md §6.2, §6.3, §6.4)*
Every handshake message payload is composed of strictly encoded TLVs:
* **C1 (`messageType = 0x01`)**:
  * `0x10 idA`: 16 bytes (Android device UUID)
  * `0x11 ephA`: 32 bytes (Android ephemeral X25519 public key)
  * `0x12 nonceA`: 32 bytes (Android random nonce)
  * `0x13 targetIdM`: 16 bytes (Target Mac device UUID)
* **S1 (`messageType = 0x02`)**:
  * `0x20 idM`: 16 bytes (Mac device UUID)
  * `0x21 ephM`: 32 bytes (Mac ephemeral X25519 public key)
  * `0x22 nonceM`: 32 bytes (Mac random nonce)
  * `0x26 sigM`: 64 bytes (Ed25519 signature from Mac)
* **C2 (`messageType = 0x03`)**:
  * `0x16 sigA`: 64 bytes (Ed25519 signature from Android)

### 4.3 Transcript, Header H, and Signatures *(defined by SYNC_CHANNEL_V1.md §6.1)*
* **Handshake Transcript $T$**:
  $$T = \text{TLV}(0x10, \text{idA}) \parallel \text{TLV}(0x11, \text{ephA}) \parallel \text{TLV}(0x12, \text{nonceA}) \parallel \text{TLV}(0x13, \text{targetIdM}) \parallel \text{TLV}(0x20, \text{idM}) \parallel \text{TLV}(0x21, \text{ephM}) \parallel \text{TLV}(0x22, \text{nonceM}) \parallel \text{TLV}(0x30, \text{pkA}) \parallel \text{TLV}(0x31, \text{pkM})$$
  *(where $\text{pkA}$ and $\text{pkM}$ are the 32-byte Ed25519 identity public keys from Sprint 1).*
* **Transcript Hash $TH$**: $TH = \text{SHA-256}(T)$.
* **Common Header $H(purpose)$**:
  $$H(purpose) = \text{TLV}(0x01, \text{ASCII "ConnectFlow-Sync"}) \parallel \text{TLV}(0x02, 0x01) \parallel \text{TLV}(0x03, \text{purpose}) \parallel \text{TLV}(0x04, TH)$$
* **Signature Inputs**:
  * Mac Signature input: $H(\text{"mac-channel-auth"})$
  * Android Signature input: $H(\text{"android-channel-auth"})$
  * Verified using Ed25519 identity keys (`CryptoService.verify`).

### 4.4 Shared Secret & HKDF Derivation *(defined by SYNC_CHANNEL_V1.md §6.5)*
* Both sides compute $SS = \text{X25519}(sk_{ws}, pk_{peer\_ws})$ (reject if all zeros).
* **HKDF-SHA256 Derivation**:
  * `salt` = empty (`Data()`, zero-length).
  * `PRK` = $\text{HKDF-Extract}(\text{salt}=\emptyset, \text{IKM}=SS)$.
  * **Directional Symmetric Keys Derived**:
    * $K_{A \to M} = \text{HKDF-Expand}(\text{PRK}, \text{info} = H(\text{"key-android-to-mac"}), L = 32)$
    * $K_{M \to A} = \text{HKDF-Expand}(\text{PRK}, \text{info} = H(\text{"key-mac-to-android"}), L = 32)$
  * **Zero Extra Keys**: Exactly two 32-byte directional encryption keys are produced.

### 4.5 Data Encryption: AES-256-GCM *(defined by SYNC_CHANNEL_V1.md §7.2)*
* **Cipher:** **AES-256-GCM** (native in CryptoKit via `AES.GCM`).
* **Record Frame Wire Format (`messageType = 0x10`)**:
  ```
  [0..5]   channelVersion (0x01) || messageType (0x10) || payloadLen (UInt16)
  [6..13]  sequenceNumber (UInt64, Big-Endian)
  [14..N]  ciphertext (encrypted application record)
  [N..N+15] tag (16-byte Polyval authentication tag)
  ```
* **Nonce Construction (12 bytes / 96 bits)**:
  `0x00000000` (4 zero bytes) $\parallel$ `sequenceNumber` (8 bytes, Big-Endian UInt64).
* **Additional Authenticated Data (AAD, 10 bytes)**:
  First 10 wire bytes: `channelVersion (0x01) || messageType (0x10) || payloadLen (2 bytes) || sequenceNumber (8 bytes)`.
* **Sequence Counter Invariant *(defined by SYNC_CHANNEL_V1.md §7.1)*:**
  * Independent 64-bit sequence counters starting at `0` for each direction.
  * Receiver asserts: `receivedSeq == expectedSeq`.
  * **Strict Check:** Any gap, repeat, or regression closes the socket immediately with code `4002`.

---

## 5. Application Records: READY, CLIP, and ACK

### 5.1 Encrypted Record Structure *(defined by SYNC_CHANNEL_V1.md §8)*
Inside the decrypted record payload:
* `appType` (`1 byte`):
  * `0x01` = READY
  * `0x02` = CLIP
  * `0x03` = ACK
* `body`: AppType-specific payload.

### 5.2 READY Record (`appType = 0x01`) *(defined by SYNC_CHANNEL_V1.md §8.1)*
* Dispatched exclusively by macOS as its first encrypted record (`seq = 0`).
* `body` is empty (`0 bytes`).
* Confirms to Android that the secure channel is fully established. Android does not send application records until READY is decrypted.

### 5.3 CLIP Record (`appType = 0x02`) *(defined by SYNC_CHANNEL_V1.md §8.2)*
Contains TLV metadata followed by the raw UTF-8 string:
* `0x50 messageId`: 16 bytes (UUIDv4)
* `0x51 originDeviceId`: 16 bytes (originating device UUID)
* `0x52 lamport`: 8 bytes (UInt64, high bit must be `0`)
* `0x53 createdAt`: 8 bytes (UInt64, epoch ms, high bit must be `0`)
* `0x54 kind`: 1 byte (`0x01` = TEXT, `0x02` = URL)
* `0x55 contentHash`: 32 bytes (SHA-256 of text bytes)
* Followed immediately by raw UTF-8 text bytes (`length <= 262,144 bytes`).

### 5.4 ACK Record (`appType = 0x03`) *(defined by SYNC_CHANNEL_V1.md §8.3)*
Every received `CLIP` record is acknowledged by sending an ACK:
* `0x50 messageId`: 16 bytes (matches the `CLIP` record's `messageId`)
* `0x57 result`: 1 byte result code:
  | Code | Name | Meaning |
  |---|---|---|
  | `0x00` | `APPLIED` | Content written to system clipboard. |
  | `0x01` | `DUPLICATE` | Identical `contentHash` or ordering tuple already applied. |
  | `0x02` | `SUPERSEDED` | Item is older than current synced state $C$ via Lamport ordering. |
  | `0x03` | `TOO_LARGE` | Text payload exceeded 262,144 bytes. |
  | `0x04` | `INVALID` | Malformed UTF-8, contains NUL, invalid URL, or hash mismatch. |
  | `0x05` | `NOT_ACCEPTED` | Receiver has clipboard sync paused. |

---

## 6. Clipboard Content Validation & Ordering

### 6.1 Content Validation Rules *(defined by SYNC_CHANNEL_V1.md §9)*
* **Text Limits:** Maximum `262,144 bytes` (256 KiB) of valid UTF-8. Must not contain NUL (`0x00`) characters.
* **URL Classification (`kind = 0x02`)**:
  * Must be `<= 2,048 bytes`.
  * Must be an absolute ASCII URI with scheme `http` or `https` and non-empty host.
  * If a payload has `kind = 0x02` but fails URL parsing, it is rejected with ACK `INVALID`.
* **Security Rule:** macOS **never automatically opens** received URLs. It writes them strictly to `NSPasteboard.general` as plain text / URL.

### 6.2 Lamport Clocks & Concurrent Edit Ordering *(defined by SYNC_CHANNEL_V1.md §10, §11)*
* **Local Lamport State:** Each device maintains a 64-bit integer `L`.
  * On local copy: $L = L + 1$.
  * On remote CLIP receive: $L = \max(L, L_{remote}) + 1$.
* **Ordering Tuple:** $(lamport, createdAt, originDeviceId)$
  1. Primary: higher `lamport` wins.
  2. Tie-break 1: higher `createdAt` timestamp wins.
  3. Tie-break 2: lexicographically higher 16-byte `originDeviceId` wins.
  4. If all 3 are identical: `DUPLICATE`.
* **Current Synced State $C$**: macOS maintains $C = (hash, lamport, createdAt, originDeviceId)$ representing the current active clipboard state.
* If incoming CLIP tuple is older than $C$, macOS rejects it with ACK `SUPERSEDED` without touching `NSPasteboard`.

---

## 7. Loop & Duplicate Prevention

### 7.1 Normative Wire Rules *(defined by SYNC_CHANNEL_V1.md §10.3)*
1. **Self-Origin Filter:** If incoming CLIP record has `originDeviceId == localDeviceId`, drop immediately and reply ACK `DUPLICATE`.
2. **Recent Message ID Deduplication:** Maintain a ring buffer of the last **256 seen `messageId`s** per peer. If received ID is in the buffer, reply ACK `DUPLICATE`.
3. **Current State Hash Match:** If `contentHash == C.hash`, reply ACK `DUPLICATE` and do not write to pasteboard.

### 7.2 macOS-Specific Inbound Echo Suppression (Pasteboard Level)
To prevent the local macOS pasteboard monitor from echoing an incoming remote item back to Android:
1. When `ReceiveRemoteClipboardUseCase` writes accepted text to `NSPasteboard.general`:
   * It immediately records `contentHash` in `recentlyWrittenHashes: [String: Date]` (TTL: **5.0 seconds**).
   * It updates local synced state $C$.
2. When the background pasteboard polling timer detects a `changeCount` increment:
   * It computes `SHA256(currentPasteboardText)`.
   * If `recentlyWrittenHashes.contains(hash)`, **outbound sync is suppressed**.
   * If `hash == lastLocalHash`, **outbound sync is suppressed** (local duplicate filter).

### 7.3 Sensitive & Concealed Data Protection *(defined by SYNC_CHANNEL_V1.md §9.5)*
Before reading or broadcasting any clipboard change, macOS inspects `NSPasteboard.general.types`.
If **any** of the following standard privacy markers are present, synchronization is **completely suppressed**:
* `org.nspasteboard.TransientType` (Auto-clearing sensitive data)
* `org.nspasteboard.ConcealedType` (Passwords, sensitive tokens)
* `org.nspasteboard.AutoGeneratedType` (Password managers like 1Password, Bitwarden, Keychain)

---

## 8. Offline & Reconnection Behavior

### 8.1 Outbox Buffering: Single-Item with 120s TTL *(defined by SYNC_CHANNEL_V1.md §15)*
* If user copies text on Mac while Android is offline/disconnected:
  * macOS buffers **at most ONE item** (the latest clipboard copy).
  * The pending item is assigned a **strict TTL of 120 seconds** (computed against `createdAt`).
  * If Android connects and authenticates within 120 seconds, the pending item is pushed immediately.
  * If the connection is not restored within 120 seconds, the pending item is permanently purged.

### 8.2 Network Interface Monitoring
* macOS uses `NWPathMonitor` on a dedicated queue.
* If Wi-Fi drops: `NWListener` pauses, active client sockets close, UI transitions to `.offline`.
* If Wi-Fi interface regains connectivity: `NWListener` re-binds to `52790` (or ephemeral port), updates Bonjour advertisement, and UI transitions to `.listening`.

---

## 9. Clipboard History Specification

* **Maximum Capacity:** **50 entries** *(defined by SYNC_CHANNEL_V1.md §16)*.
* **Retention Window:** **24 hours** *(defined by SYNC_CHANNEL_V1.md §16)*. Entries older than 24 hours are automatically purged.
* **Storage Location:** Application Support directory:
  `~/Library/Application Support/com.ecosystem.ContinuityMac/clipboard_history.json`
* **Storage Security:** Saved atomically (`NSData.WritingOptions.atomic`) with `NSFileProtectionCompleteUntilFirstUserAuthentication`.
* **User Controls:** UI provides a prominent "Clear History" action which permanently deletes the history file and resets memory state.

---

## 10. Key Fingerprint Verification *(defined by SYNC_CHANNEL_V1.md §12.3)*

To allow users to verify peer identity out-of-band:
* **Fingerprint Format:** 12 lower-case hex characters grouped `xxxx-xxxx-xxxx`.
* **Algorithm:**
  $$\text{fingerprint} = \text{first 6 bytes of } \text{SHA-256}(\text{ASCII "ConnectFlow-Fingerprint/v1"} \parallel \text{pk}) \text{ formatted as hex}$$
* Both macOS and Android settings UI display this fingerprint next to the device name.

---

## 11. Proposed macOS Architecture & Module Structure

```
ContinuityMac/
├── App/
│   └── AppDIContainer.swift (Registers Clipboard & Transport dependencies)
│
├── Modules/
│   ├── Clipboard/
│   │   ├── Domain/
│   │   │   ├── Models/
│   │   │   │   ├── ClipboardItem.swift
│   │   │   │   ├── ClipKind.swift
│   │   │   │   ├── AckResult.swift
│   │   │   │   └── SyncedClipboardState.swift
│   │   │   ├── Interfaces/
│   │   │   │   ├── ClipboardMonitor.swift
│   │   │   │   └── ClipboardHistoryStore.swift
│   │   │   └── UseCases/
│   │   │       ├── MonitorClipboardUseCase.swift
│   │   │       ├── SyncOutboundClipboardUseCase.swift
│   │   │       ├── ReceiveInboundClipboardUseCase.swift
│   │   │       └── ManageClipboardHistoryUseCase.swift
│   │   ├── Data/
│   │   │   ├── Services/
│   │   │   │   └── MacPasteboardMonitorImpl.swift
│   │   │   └── Repositories/
│   │   │       └── FileClipboardHistoryStore.swift
│   │   └── Presentation/
│   │       ├── ViewModels/
│   │       │   └── ClipboardDashboardViewModel.swift
│   │       └── Views/
│   │           └── ClipboardHistoryView.swift
│   │
│   └── Transport/
│       ├── Domain/
│       │   ├── Models/
│       │   │   ├── SyncWireFrame.swift
│       │   │   ├── HandshakeMessages.swift
│       │   │   ├── RecordPayload.swift
│       │   │   └── SyncChannelState.swift
│       │   └── Interfaces/
│       │       ├── SyncWebSocketServer.swift
│       │       ├── BonjourAdvertiser.swift
│       │       └── SecureChannelCipher.swift
│       └── Data/
│           ├── WebSocket/
│           │   ├── NWWebSocketServerImpl.swift
│           │   └── NWWebSocketSession.swift
│           ├── Discovery/
│           │   └── BonjourAdvertiserImpl.swift
│           └── Security/
│               ├── ChannelHandshakeHandler.swift
│               └── AesGcmCipherSession.swift
```

---

## 12. macOS Permissions & Configuration

### 12.1 Entitlements (`ContinuityMac.entitlements`)
* `com.apple.security.app-sandbox` = `true` (Enabled)
* `com.apple.security.network.client` = `true` (Enabled)
* `com.apple.security.network.server` = `true` (Enabled)

### 12.2 Required `Info.plist` Additions
```xml
<key>NSLocalNetworkUsageDescription</key>
<string>Continuity requires local network access to synchronize clipboard data with trusted devices.</string>
<key>NSBonjourServices</key>
<array>
    <string>_connectflow._tcp</string>
</array>
```

---

## 13. Verification & Testing Strategy

1. **Protocol Vectors Test**: Implement vector verification in `ContinuityMacTests` validating exact byte-level generation of C1, S1, C2, $T$, $TH$, $H$, HKDF keys, AES-256-GCM framing, CLIP, and ACK matching `SYNC_CHANNEL_V1.md`.
2. **Unit Tests**:
   * `MacPasteboardMonitorTests`: 400ms polling, 100ms coalescing, suppression on `TransientType`/`ConcealedType`.
   * `LamportOrderingTests`: Verify $(lamport, createdAt, originDeviceId)$ tie-breaking and `SUPERSEDED` / `DUPLICATE` transitions.
   * `SequenceCounterTests`: Assert `seq == expectedSeq`; any gap or repeat closes socket with code `4002`.
   * `AesGcmCipherTests`: Encrypt/decrypt roundtrips, AAD validation, tag mismatch rejection.
   * `HistoryStoreTests`: 50-entry cap, 24-hour TTL expiration, atomic JSON persistence.
3. **Loopback Integration Tests**: Connect mock client to `NWWebSocketServerImpl`. Execute full C1->S1->C2->READY flow, ping/pong heartbeats, and close code assertions.
4. **Physical Samsung Android ↔ Mac Test**: Verify end-to-end sync latency (< 300 ms), loop suppression, Wi-Fi toggle recovery, and "Allow Clipboard Sync" toggle revocation.
