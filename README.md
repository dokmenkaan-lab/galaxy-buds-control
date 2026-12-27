# Galaxy Buds Control

A native iOS application for controlling **Samsung Galaxy Buds2 Pro (`SM-R510`)** directly over **Bluetooth Low Energy (BLE)** using exclusively public Apple APIs.

Designed with strict Apple Human Interface minimalism: pure **White** and **Black** monochrome modes, generous whitespace, display-scale hairline separators, refined typography, fluid spring physics, and a bespoke animated connection sheet.

---

## Highlights

- **Monochrome Design System** — Strictly **White (`#FFFFFF`)** and **Black (`#000000`)** appearance modes. Zero chromatic themes, zero boxed dashboard cards, custom monochrome toggles, full-width controls, and 1-physical-pixel Retina hairlines.
- **Signature Connection Experience** — Custom spring-animated bottom sheet triggered automatically when Galaxy Buds2 Pro are discovered nearby:
  - Procedural vector illustration of Galaxy Buds2 Pro (`SM-R510`) and its clamshell charging case with animated lid-opening kinematics
  - Live device name, Bluetooth RSSI signal bars, and Left / Right / Case battery telemetry
  - Smooth spring transition to an animated green checkmark + **Connected** state, immediately revealing Active Noise Control and live battery indicators
  - Interactive swipe-to-dismiss gesture with rubber-band physics
- **Direct BLE Communication (`CoreBluetooth`)**
  - Automatic discovery (Samsung `0x0075` Easy Setup advertisements, `A7A473E9` service data, and system-paired peripheral retrieval)
  - Automatic reconnection to your last paired peripheral
  - Live RSSI polling & signal history sparkline
  - Live Left, Right, and Case battery levels & charging state tracking
  - Firmware, model, hardware/software revision, and color finish detection
  - Live filterable & exportable BLE/protocol TX/RX hex diagnostic logs
- **Complete Galaxy Buds2 Pro Controls**
  - **Active Noise Cancellation (ANC)**, **Ambient Sound**, and **Off**
  - **ANC with One Earbud**
  - **Ambient Sound Level** (Low / Medium / High), **Extra High Ambient Volume**, and **Ambient Sound During Calls**
  - **Voice Detect** (on/off + conversation end timer: 5s / 10s / 15s)
  - **Equalizer** — Normal, Bass Boost, Soft, Dynamic, Clear, Treble Boost with live active preset display & minimalist monochrome contour preview
  - **Touch Controls** — Master touch lock, 6 individual gesture toggles, Left/Right Touch & Hold action mapping, noise-mode cycle selection, and Double-Tap Earbud Edge for Volume
  - **Find My Earbuds** — Audible chirp start/stop with independent Left/Right mute controls
  - **Device Reset** — Factory reset (`0x50`) with mandatory two-step confirmation
- **Local Notifications (`UserNotifications`)**
  - Connected, Disconnected, Low Battery (debounced at 20%), Charging Started, and Charging Completed

---

## Architecture

Built with **Swift 6** (`SWIFT_STRICT_CONCURRENCY = complete`), **SwiftUI**, **Observation (`@Observable`)**, **CoreBluetooth**, **Async/Await**, **Clean Architecture**, and **MVVM**.

```text
GalaxyBudsControl/
├── App/                  # @main entry point, AppContainer (DI), RootView
├── Domain/
│   ├── Models/           # Immutable Sendable value types (Battery, Controls, DeviceInfo, Logs, Theme)
│   └── Protocols/        # Protocol abstractions for BLE, Settings, Notifications, Haptics
├── Core/
│   ├── Protocol/         # Verified GATT UUIDs, CRC-16/XMODEM, FD…DD codec, Buds2 Pro commands & parsers
│   ├── Bluetooth/        # Swift 6 CoreBluetoothService + BAS 0x2BED / trend charging tracker
│   └── Services/         # LocalNotificationService, UserDefaultsSettingsStore, HapticEngine
├── DesignSystem/         # MonochromeTheme, HairlineDivider, MonochromeStyles, GalaxyBudsIllustrationView
├── ViewModels/           # BudsSessionViewModel, DeviceDiagnosticsViewModel, SettingsViewModel
└── Views/
    ├── Connection/       # Signature animated ConnectionBottomSheet
    ├── Home/             # Minimalist artwork, connection status, battery levels, listening mode
    ├── Controls/         # ANC, Ambient, Voice Detect, Equalizer, Touch Controls, Find My Earbuds, Reset
    ├── Device/           # Firmware, Bluetooth GATT info, RSSI + sparkline, live device logs
    └── Settings/         # Strictly Appearance (White/Black), Auto Reconnect, Notifications, About
```

---

## BLE Wire Protocol & iOS Platform Limitations

Galaxy Buds Control uses **zero private Apple APIs** and communicates solely through Apple's public `CoreBluetooth` framework.

### What Works Over Public iOS BLE

| Capability | BLE Channel / Standard | Direction |
| --- | --- | --- |
| ANC, Ambient, Voice Detect, EQ, Touch Controls, Find My Earbuds, Reset | Samsung Vendor GATT Pipe (`A7A473E9-19C6-491B-AEA6-7EA92B8F043A`, Write `A7A48311-…`) using `FD \| size(2, LE) \| msgID \| payload \| CRC16-XMODEM(2, LE) \| DD` | iPhone → Buds2 Pro |
| Left, Right & Case Battery Levels | Standard GATT Battery Service (`0x180F` / `0x2A19` + `0x2904` location descriptors `0x010D` / `0x010E` / `0x0110`) & Samsung Easy Setup BLE Advertisements (Company ID `0x0075`) | Buds2 Pro → iPhone (Live) |
| Charging State | Bluetooth BAS v1.1 (`0x2BED`) when exposed, Samsung `0x60`/`0x61` charging bitmask when emitted, and monotonic battery-delta inference | Buds2 Pro → iPhone |
| Model, Firmware & Revisions | Standard GATT Device Information Service (`0x180A`: `0x2A24`–`0x2A29`) + Samsung `0x63` request | Buds2 Pro → iPhone |
| Signal Strength & Lid-Open Popup | Live `CBPeripheral.readRSSI()` + Samsung `0x0075` Easy Setup popup/scan-response frames | Buds2 Pro → iPhone (Live) |

### Documented Protocol Limitations on iOS

Due to architectural boundaries between Samsung's Galaxy Buds2 Pro firmware and iOS's public Bluetooth sandbox, the following behaviors cannot be bypassed without private APIs or MFi entitlements:

1. **Inbound Control-State Readback (RFCOMM/SPP-Only on Current Firmware)**
   - Samsung's Buds2 Pro firmware executes incoming `FD … DD` settings written to `A7A48311`, but emits asynchronous state snapshots (`0x60` Status Updated, `0x61` Extended Status Updated, `0x42` Universal ACK, `0x77` Noise Control Update) exclusively over Bluetooth Classic RFCOMM/SPP (`2e73a4ad-332d-41fc-90e2-16bef06523f2`).
   - Apple restricts Classic RFCOMM on iOS to MFi-certified accessories via `ExternalAccessory`.
   - **How Galaxy Buds Control handles this:** The app still subscribes to `A7A48322` notifications and includes a complete `FD … DD` frame reassembler and status parser (`Buds2ProStatusParser`) for forward compatibility, while persistently caching your last applied control state per peripheral UUID. Changes made physically via the earbud touchpads cannot be read back until Bluetooth Classic SPP is available.
2. **Bluetooth Classic Audio Pairing (A2DP / HFP)**
   - Public `CoreBluetooth` manages BLE data connections only. Initial audio pairing must be performed in **iOS Settings → Bluetooth** so iOS routes audio to the earbuds.
3. **Factory Reset Over BLE (`0x50`)**
   - The app implements and sends the exact Samsung `0x50` reset frame behind a mandatory confirmation dialog. Depending on firmware build (e.g., `R510XXU0AZD1`), the earbuds may ignore `0x50` outside an authenticated Classic SPP session. In that case, use the hardware reset fallback (place both earbuds in the charging case and press and hold both touchpads for 7+ seconds).
4. **Charging State Granularity**
   - When a firmware revision does not expose Bluetooth BAS v1.1 `0x2BED` or emit `0x60`/`0x61` frames over BLE, charging state is inferred from successive battery level deltas rather than instantaneous pin-contact events.
5. **Unsupported Proprietary Samsung Features**
   - **Firmware Updates (FOTA):** Requires Classic SPP binary streaming and Samsung's signed FOTA pipeline.
   - **Samsung Seamless Codec (SSC) 24-bit Audio & 360 Audio Head Tracking:** Exclusive to Samsung Galaxy phones running One UI; iOS streams standard AAC over A2DP.

---

## AltStore / SideStore / Feather Source

Add this source URL in **Sources → `+`** inside **AltStore**, **SideStore**, or **Feather**:

```text
https://raw.githubusercontent.com/dokmenkaan-lab/galaxy-buds-control/main/altstore-source.json
```

See **[BUILD.md](BUILD.md)** for full Xcode, command-line unsigned `.ipa` packaging (`scripts/build_ipa.sh`), GitHub Actions CI, and sideloading instructions for **AltStore**, **SideStore**, and **Feather**.

The app requires **zero special entitlements** (no App Groups, no Push Notification entitlement, no App Extensions), so it installs smoothly with a single free Apple ID App ID.

---

## Disclaimer & License

Released under the [MIT License](LICENSE).

Galaxy Buds Control is an independent, unofficial open-source project. It is not affiliated with, endorsed by, or sponsored by Samsung Electronics or Apple Inc. *Samsung* and *Galaxy Buds* are trademarks of Samsung Electronics Co., Ltd.
