# Build & Sideload Instructions

Galaxy Buds Control is engineered to build cleanly in **Xcode 16+ (Swift 6)** and package into an **unsigned `.ipa`** compatible with **AltStore**, **SideStore**, **Feather**, and **Sideloadly**.

Because the project uses **no restricted entitlements** (no App Groups, no Extensions, no Push Notifications entitlement), it requires only **1 App ID** on a free Apple ID.

---

## Prerequisites

- **macOS 14.5+** with **Xcode 16.0 or later** (Swift 6.0 toolchain, iOS 17.0+ SDK)
- Physical **iPhone** running **iOS 17.0 or later** (CoreBluetooth BLE scanning/connection requires physical iOS hardware; unit tests run on iOS Simulator)

---

## Option 1: Build & Run Directly in Xcode

1. Open `GalaxyBudsControl.xcodeproj` in Xcode.
   - *(Optional)* If you prefer regenerating the project with [XcodeGen](https://github.com/yonaskolb/XcodeGen), run `xcodegen generate` from the repository root using the included `project.yml`.
2. Select the **GalaxyBudsControl** scheme.
3. Open target **GalaxyBudsControl → Signing & Capabilities**:
   - Select your Apple ID / Team under **Team**.
   - Change **Bundle Identifier** if needed (for example, `com.yourname.galaxybudscontrol`).
4. Connect your iPhone and press **Cmd + R** to build and run.
5. Run unit tests on iOS Simulator with **Cmd + U**.

---

## Option 2: Build an Unsigned `.ipa` via Command Line (Recommended for Sideloading)

Run the included build script on macOS:

```bash
chmod +x scripts/build_ipa.sh
./scripts/build_ipa.sh
```

This runs `xcodebuild archive` for `generic/platform=iOS` (`arm64`) with code signing disabled and outputs:

```text
build/GalaxyBudsControl.ipa
```

You can also inspect or run the underlying `xcodebuild` command directly:

```bash
xcodebuild \
  -project GalaxyBudsControl.xcodeproj \
  -scheme GalaxyBudsControl \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -archivePath build/GalaxyBudsControl.xcarchive \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  AD_HOC_CODE_SIGNING_ALLOWED=NO \
  archive
```

Then package `Payload/GalaxyBudsControl.app` into `GalaxyBudsControl.ipa`:

```bash
mkdir -p build/Payload
cp -R build/GalaxyBudsControl.xcarchive/Products/Applications/GalaxyBudsControl.app build/Payload/
(cd build && zip -qry GalaxyBudsControl.ipa Payload)
```

---

## Option 3: Build Unsigned `.ipa` Automatically on GitHub Actions (No Mac Required)

Push this repository to GitHub. The workflow at `.github/workflows/build-ipa.yml` runs on Apple Silicon `macos-latest` runners, executes the full `GalaxyBudsControlTests` unit test suite on iOS Simulator, builds `build/GalaxyBudsControl.ipa`, publishes Release `v1.0`, and updates `altstore-source.json` with the exact `.ipa` file size and download URL.

---

## Installing the `.ipa` on iPhone

### AltStore
1. Transfer `GalaxyBudsControl.ipa` to your iPhone (AirDrop, iCloud Drive, or Files).
2. Open **AltStore** → **My Apps** → tap **`+`** in the top-left corner.
3. Select `GalaxyBudsControl.ipa` and wait for AltStore to sign and install it.

### SideStore
1. Ensure WireGuard / StosVPN is active per SideStore setup.
2. Open **SideStore** → **My Apps** → tap **`+`**.
3. Pick `GalaxyBudsControl.ipa` to sign and install directly on-device.

### Feather
1. Import your distribution/development `.p12` certificate and `.mobileprovision` profile in **Feather**.
2. Open **Library** → tap **`+`** → import `GalaxyBudsControl.ipa`.
3. Tap **Sign & Install**.

---

## First-Time Connection Checklist

1. Pair your **Samsung Galaxy Buds2 Pro** normally in **iOS Settings → Bluetooth** so iOS routes audio over A2DP/HFP.
2. Launch **Galaxy Buds Control** and grant **Bluetooth** permission when prompted.
3. Open the charging case near your iPhone — the animated connection sheet appears automatically, or tap the top-right radar icon on the **Home** screen to scan and connect manually.
