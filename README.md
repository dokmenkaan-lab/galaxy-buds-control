# Galaxy Buds Control

**Native iOS, macOS & Windows Controller for Samsung Galaxy Buds 2, 3, 4, FE, Core & Pro Series**

- **Website:** [dokmenkaan-lab.github.io/galaxy-buds-control](https://dokmenkaan-lab.github.io/galaxy-buds-control/)
- **iOS IPA (`v2.4`):** [Download `GalaxyBudsControl.ipa`](https://github.com/dokmenkaan-lab/galaxy-buds-control/releases/download/v2.4/GalaxyBudsControl.ipa)
- **macOS Universal DMG (Apple Silicon & Intel):** [Download `GalaxyBudsControl-macOS.dmg`](https://github.com/dokmenkaan-lab/galaxy-buds-control/releases/download/v2.4/GalaxyBudsControl-macOS.dmg)
- **Windows 10/11 Portable EXE (x64):** [Download `GalaxyBudsControl-Windows-x64.exe`](https://github.com/dokmenkaan-lab/galaxy-buds-control/releases/download/v2.4/GalaxyBudsControl-Windows-x64.exe)
- **AltStore / SideStore / Feather Source:** `https://raw.githubusercontent.com/dokmenkaan-lab/galaxy-buds-control/main/altstore-source.json`

---

## Design Philosophy

- **Strict Monochrome (White & Black Only):** Pure White (`#FFFFFF`) and Pure Black (`#000000`) appearance modes across iOS, macOS, Windows, and the website — zero blue/green/purple/accent themes, zero Material Design, zero Samsung One UI styling.
- **Zero Boxed Cards:** No rounded dashboard card grids; built around generous whitespace, 1px hairline separators, large clean typography, and full-width native controls.
- **Signature Connection Sheet:** Spring-animated bottom sheet with procedural **Pebble** and **Blade-Stem** earbud artwork, case lid opening animation, live Left/Right/Case battery telemetry, signal readout, and smooth connected transition revealing ANC & battery controls.
- **100% Native Per-Platform Architecture:**
  - **iOS (`GalaxyBudsControl/`):** Swift 6, SwiftUI, MVVM, CoreBluetooth BLE (`A7A473E9` + `180F` + `180A` + `0x0075`), public Apple APIs only.
  - **macOS (`macOS/` + `Package.swift`):** Universal (`arm64` + `x86_64`) Swift 6 / SwiftUI desktop app + Menu Bar popover using **IOBluetooth Classic RFCOMM/SPP (`2E73A4AD` / `00001101`)** + **CoreBluetooth BLE** fallback.
  - **Windows (`windows/`):** Native .NET 8 WPF single-file portable app + System Tray using **WinRT Bluetooth Classic RFCOMM/SPP** + **BLE GATT** + `0x0075` advertisement watcher.

---

## Supported Models (10 Models)

| Model | Code | Form Factor | ANC / Ambient / Adaptive | Equalizer | Extra Features |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Galaxy Buds Pro** | `SM-R190` | Pebble | ANC (2-step), Ambient (4-step) | 6 Presets | Voice Detect, Edge Double-Tap Volume |
| **Galaxy Buds2** | `SM-R177` | Pebble | ANC, Ambient (3-step) | 6 Presets | Per-Gesture Touch Lock, Edge Double-Tap Volume (Full RFCOMM on Mac/Win) |
| **Galaxy Buds2 Pro** | `SM-R510` | Pebble | ANC, Ambient (3-step + Extra High) | 6 Presets | Voice Detect, Per-Gesture Touch Lock, Edge Volume |
| **Galaxy Buds FE** | `SM-R400N` | Pebble | ANC, Ambient (3-step) | 6 Presets | Per-Gesture Touch Lock (Full RFCOMM on Mac/Win) |
| **Galaxy Buds Core** | `SM-R410` | Pebble | ANC, Ambient (3-step) | 6 Presets | Per-Gesture Touch Lock, BLE & RFCOMM |
| **Galaxy Buds3** | `SM-R530` | Blade-Stem | ANC (5-step), Ambient (3-step) | 6 Presets + 9-Band Custom | Pinch & Swipe Volume, Pause When Removed |
| **Galaxy Buds3 Pro** | `SM-R630` | Blade-Stem | ANC (5-step), Ambient (5-step + Extra), Adaptive | 6 Presets + 9-Band Custom | Voice & Siren Detect, Adaptive Volume, **Blade Lights**, Pinch & Swipe |
| **Galaxy Buds3 FE** | `SM-R420` | Blade-Stem | ANC (5-step), Ambient (3-step) | 6 Presets + 9-Band Custom | Pinch & Swipe Volume, Pause When Removed (Full RFCOMM on Mac/Win) |
| **Galaxy Buds4** | `SM-R540` | Blade-Stem | ANC (5-step), Ambient (3-step) | 6 Presets + 9-Band Custom | Adaptive Volume, Pinch & Swipe Volume, Pause When Removed |
| **Galaxy Buds4 Pro** | `SM-R640` | Blade-Stem | ANC (5-step), Ambient (5-step + Extra), Adaptive | 6 Presets + 9-Band Custom | Voice & Siren Detect, Adaptive Volume, Pinch & Swipe |

---

## Installation

### iPhone (AltStore, SideStore, Feather)
1. Copy `https://raw.githubusercontent.com/dokmenkaan-lab/galaxy-buds-control/main/altstore-source.json` into **Sources → +**, or sideload `GalaxyBudsControl.ipa` directly.
2. Pair your earbuds in **iOS Settings → Bluetooth**, open the case, and launch **Galaxy Buds Control**.

### macOS (Apple Silicon & Intel, macOS 14+)
1. Download [`GalaxyBudsControl-macOS.dmg`](https://github.com/dokmenkaan-lab/galaxy-buds-control/releases/download/v2.4/GalaxyBudsControl-macOS.dmg) and drag **Galaxy Buds Control** into **Applications**.
2. On first launch of an ad-hoc signed open-source app, right-click → **Open** (or allow in System Settings → Privacy & Security).
3. Pair your earbuds in **macOS System Settings → Bluetooth** for full bidirectional RFCOMM/SPP + BLE control and Menu Bar access.

### Windows 10 / 11 (x64)
1. Download [`GalaxyBudsControl-Windows-x64.exe`](https://github.com/dokmenkaan-lab/galaxy-buds-control/releases/download/v2.4/GalaxyBudsControl-Windows-x64.exe) and double-click to run (self-contained single-file executable, no runtime install required).
2. Pair your earbuds in **Windows Settings → Bluetooth & devices** for full bidirectional RFCOMM/SPP + BLE control and System Tray quick switching.

---

## Building from Source

- **iOS:** See [BUILD.md](BUILD.md) (`./scripts/build_ipa.sh`).
- **macOS:** `swift test && ./scripts/build_macos_dmg.sh`
- **Windows:** `dotnet test windows/GalaxyBudsControl.Tests/GalaxyBudsControl.Tests.csproj -c Release` and `dotnet publish windows/GalaxyBudsControl.App/GalaxyBudsControl.App.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true`

## License

MIT — see [LICENSE](LICENSE). Independent open-source project, not affiliated with Samsung Electronics, Apple Inc., or Microsoft.
