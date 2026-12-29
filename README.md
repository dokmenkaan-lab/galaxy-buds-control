# Galaxy Buds Control

**Native iOS BLE Controller for Samsung Galaxy Buds 2, 3, 4, FE & Pro Series**

Website: **[dokmenkaan-lab.github.io/galaxy-buds-control](https://dokmenkaan-lab.github.io/galaxy-buds-control/)**  
AltStore / SideStore / Feather Source: `https://raw.githubusercontent.com/dokmenkaan-lab/galaxy-buds-control/main/altstore-source.json`  
Latest IPA (`v2.2`): [Download `GalaxyBudsControl.ipa`](https://github.com/dokmenkaan-lab/galaxy-buds-control/releases/download/v2.2/GalaxyBudsControl.ipa)

---

## Design Philosophy

- **Strict Monochrome (White & Black Only):** Pure White (`#FFFFFF`) and Pure Black (`#000000`) appearance modes — zero blue/green/purple/accent themes, zero Material Design, zero Samsung One UI styling.
- **Zero Boxed Cards:** No rounded dashboard card grids; built around generous whitespace, 1px hairline separators, large Apple typography, and full-width native controls.
- **Signature Connection Sheet:** Spring-animated bottom sheet with procedural **Pebble** and **Blade-Stem** earbud artwork, case lid opening animation, live Left/Right/Case battery telemetry, RSSI signal, and smooth connected transition revealing ANC & battery controls.
- **100% Public Apple APIs:** Swift 6 (`SWIFT_STRICT_CONCURRENCY = complete`), SwiftUI, MVVM, CoreBluetooth, Async/Await, UserNotifications, zero private APIs, zero special entitlements.

---

## Supported Models

| Model | Code | Form Factor | ANC / Ambient / Adaptive | Equalizer | Extra Features |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Galaxy Buds Pro** | `SM-R190` | Pebble | ANC (2-step), Ambient (4-step) | 6 Presets | Voice Detect, Edge Double-Tap Volume |
| **Galaxy Buds2** | `SM-R177` | Pebble | ANC, Ambient (3-step) | 6 Presets | Per-Gesture Touch Lock, Edge Double-Tap Volume |
| **Galaxy Buds2 Pro** | `SM-R510` | Pebble | ANC, Ambient (3-step + Extra High) | 6 Presets | Voice Detect, Per-Gesture Touch Lock, Edge Volume |
| **Galaxy Buds FE** | `SM-R400N` | Pebble | ANC, Ambient (3-step) | 6 Presets | Per-Gesture Touch Lock, Edge Double-Tap Volume |
| **Galaxy Buds3** | `SM-R530` | Blade-Stem | ANC (5-step), Ambient (3-step) | 6 Presets + 9-Band Custom | Pinch & Swipe Volume, Pause When Removed |
| **Galaxy Buds3 Pro** | `SM-R630` | Blade-Stem | ANC (5-step), Ambient (5-step + Extra), Adaptive | 6 Presets + 9-Band Custom | Voice & Siren Detect, Adaptive Volume, **Blade Lights**, Pinch & Swipe |
| **Galaxy Buds3 FE** | `SM-R420` | Blade-Stem | ANC (5-step), Ambient (3-step) | 6 Presets + 9-Band Custom | Pinch & Swipe Volume, Pause When Removed |
| **Galaxy Buds4** | `SM-R540` | Blade-Stem | ANC (5-step), Ambient (3-step) | 6 Presets + 9-Band Custom | Adaptive Volume, Pinch & Swipe Volume, Pause When Removed |
| **Galaxy Buds4 Pro** | `SM-R640` | Blade-Stem | ANC (5-step), Ambient (5-step + Extra), Adaptive | 6 Presets + 9-Band Custom | Voice & Siren Detect, Adaptive Volume, Pinch & Swipe |

---

## Installation (AltStore, SideStore, Feather)

1. Copy the AltStore Source URL:
   ```
   https://raw.githubusercontent.com/dokmenkaan-lab/galaxy-buds-control/main/altstore-source.json
   ```
2. Open **AltStore**, **SideStore**, or **Feather** → **Sources** → **+** → paste the URL and install **Galaxy Buds Control**.
3. Alternatively, download `GalaxyBudsControl.ipa` directly from [GitHub Releases](https://github.com/dokmenkaan-lab/galaxy-buds-control/releases/latest) and sideload it manually.
4. Pair your earbuds for audio in **iOS Settings → Bluetooth**, then open **Galaxy Buds Control** for direct BLE telemetry and controls.

---

## iOS BLE Protocol Notes

- **Supported over Direct BLE GATT (`A7A473E9` / `A7A48311`):** Listening Mode (`0x78`), ANC Strength (`0x83`), ANC with One Earbud (`0x6F`), Ambient Volume (`0x84`), Extra High Ambient (`0x96`), Ambient During Calls (`0x8B`), Voice Detect (`0x7A`/`0x7B`), Siren Detect (`0xDE`), Adaptive Volume (`0xD9`), Pause Media When Removed (`0x6C`), Equalizer (`0x86`), 9-Band Custom EQ (`0x89`), Touch/Pinch Controls & Blade Lights (`0x90`), Hold Actions (`0x92`), Hold Noise Cycle (`0x79`), Edge Double-Tap Volume (`0x95`), Find My Earbuds (`0xA0`/`0xA1`/`0xA2`), and Factory Reset (`0x50`).
- **Live Telemetry:** Battery levels via Bluetooth Battery Service (`0x180F` + `0x2904` + BAS v1.1 `0x2BED`) and Samsung Easy Setup BLE advertisements (`0x0075`); model & firmware via Device Information Service (`0x180A`); live RSSI graph.
- **Platform Boundary:** Samsung firmware broadcasts live inbound settings sync (`0x60`/`0x61`) over Bluetooth Classic RFCOMM/SPP (restricted to MFi on iOS). The app subscribes to `A7A48322` for forward compatibility and caches applied settings per peripheral UUID.

---

## Building from Source

See [BUILD.md](BUILD.md) for Xcode build instructions and unsigned `.ipa` packaging (`scripts/build_ipa.sh`).

## License

MIT — see [LICENSE](LICENSE). Independent open-source project, not affiliated with Samsung Electronics or Apple Inc.
