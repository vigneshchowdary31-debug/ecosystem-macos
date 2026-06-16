# BLE Readiness Report — Continuity macOS

This report assesses the readiness of the macOS CoreBluetooth GATT server and advertiser implementations for Sprint 1.

---

## 1. Technical Evaluation

| BLE Capability | Implementation Status | Core Code References | Verification / Risks |
|---|---|---|---|
| **Peripheral Manager Setup** | **READY** | `init()` in `BleAdvertiserImpl.swift` | Instantiated cleanly on the Main queue, assigning the `CBPeripheralManagerDelegate`. |
| **Service Publication** | **READY** | `peripheralManagerDidUpdateState(_:)` | Service `4F101A2B-3C4D-5E6F-7A8B-9C0D1E2F3A4B` successfully added upon `.poweredOn` state. |
| **Characteristics DB** | **READY** | `peripheralManagerDidUpdateState(_:)` | Correctly creates write characteristic (properties: `.write, .writeWithoutResponse`, permissions: `.writeable`) and notify characteristic (properties: `.notify`, permissions: `.readable`). |
| **Advertising Launch** | **READY** | `startAdvertising(...)` | Starts advertising service UUID on command. Logs states to the terminal console view. |
| **Notification Dispatches** | **READY** | `sendNotification(message:)` | Calls `updateValue(_:for:onSubscribedCentrals:)` to broadcast events to subscribed clients. |
| **Long Write Assembly** | **PARTIAL** | `peripheralManager(_:didReceiveWrite:)` | Assembles multi-packet writes using offset tracking. Clears buffer only when payload matches a full authentication block. **Risk**: Shared write buffer gets corrupted if two devices write concurrently. |
| **MTU Fragmentation** | **READY** | `peripheralManager(_:didReceiveWrite:)` | CoreBluetooth handles MTU link negotiation automatically. The offset-based logic successfully re-packs fragmented packets. |
| **Discovery Compatibility** | **BLOCKED** | `startAdvertising(...)` | macOS silently discards custom manufacturer data parameters. Android scanner cannot correlate the advertiser identity out-of-band. |

---

## 2. Long Write Assembly Code Audit

```swift
    public func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests {
            if request.characteristic.uuid == writeCharacteristic?.uuid {
                if request.offset == 0 {
                    activeWriteBuffer = request.value ?? Data()
                } else {
                    if let value = request.value {
                        activeWriteBuffer.append(value)
                    }
                }
            }
        }
        ...
```

- **Strengths**: Re-assembles byte-offsets properly, matching the MTU limits.
- **Weaknesses**:
  - Lacks a timeout. If a client disconnects halfway through a long write, the buffer remains polluted indefinitely.
  - Multi-client collision. A single `activeWriteBuffer` is shared globally. Two Central devices writing concurrently will cause interleaved data corruption.

---

## 3. Overall BLE Readiness Rating

### **70%**

#### Rationale:
- The GATT database layout, service initialization, connection subscriptions, notifications, and single-device long write assemblies are fully coded, tested, and working.
- **Deductions**:
  - `-15%` due to the lack of concurrent buffer protection in long writes (data corruption under multi-client loads).
  - `-15%` due to OS-level limitations blocking custom manufacturer data advertising, requiring a change in discovery design (e.g., connecting to resolve identity or utilizing local names).
