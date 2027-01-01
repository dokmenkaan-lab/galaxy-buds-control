//
//  BudsSessionViewModelTests.swift
//  GalaxyBudsControlTests
//
//  Verifies MVVM session lifecycle, automatic connection sheet presentation,
//  multi-model capability dispatch (Buds2 Pro, Buds3 Pro, Buds4 Pro),
//  persistence, and all five local notification events.
//

import Foundation
import XCTest
@testable import GalaxyBudsControl

final class BudsSessionViewModelTests: XCTestCase {
    @MainActor
    func testDiscoveryPresentsConnectionSheetAndConnectTriggersNotification() async throws {
        let bluetooth = FakeBluetoothService()
        let store = InMemorySettingsStore()
        let notifications = RecordingNotificationService()
        let haptics = NoOpHaptics()

        let vm = BudsSessionViewModel(
            bluetoothService: bluetooth,
            settingsStore: store,
            notificationService: notifications,
            haptics: haptics
        )
        vm.start()

        let deviceID = UUID()
        bluetooth.emit(.discoveredDeviceUpdated(DiscoveredBudsDevice(
            id: deviceID,
            name: "Galaxy Buds2 Pro",
            model: .buds2Pro,
            rssi: -48,
            colorName: "Graphite",
            isCaseLidOpen: true
        )))

        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(vm.isConnectionSheetPresented)
        XCTAssertEqual(vm.activeCandidateDevice?.id, deviceID)
        XCTAssertEqual(vm.activeModel, .buds2Pro)

        bluetooth.emit(.deviceInfoUpdated(BudsDeviceInfo(
            peripheralID: deviceID,
            model: .buds2Pro,
            name: "Galaxy Buds2 Pro",
            firmwareVersion: "R510XXU0AZD1",
            colorName: "Graphite",
            hasSamsungControlPipe: true
        )))
        bluetooth.emit(.connectionStateChanged(.connected))

        try await Task.sleep(for: .milliseconds(150))
        XCTAssertTrue(vm.isConnected)
        XCTAssertEqual(store.lastConnectedPeripheralID, deviceID)
        XCTAssertEqual(store.lastConnectedModel, .buds2Pro)
        XCTAssertTrue(notifications.postedEvents.contains {
            if case .connected = $0 { return true }
            return false
        })

        // Dispatch EQ and ANC controls
        vm.setListeningMode(.ambient)
        vm.setEqualizerPreset(.trebleBoost)
        XCTAssertEqual(vm.controls.listeningMode, .ambient)
        XCTAssertEqual(vm.controls.equalizerPreset, .trebleBoost)
        XCTAssertEqual(bluetooth.sentFrames.count, 2)
        XCTAssertEqual(store.loadControlState(for: deviceID)?.equalizerPreset, .trebleBoost)

        vm.stop()
    }

    @MainActor
    func testBuds3ProAndBuds4ProMultiModelControlsAndClamping() async throws {
        let bluetooth = FakeBluetoothService()
        let store = InMemorySettingsStore()
        let notifications = RecordingNotificationService()
        let haptics = NoOpHaptics()

        let vm = BudsSessionViewModel(
            bluetoothService: bluetooth,
            settingsStore: store,
            notificationService: notifications,
            haptics: haptics
        )
        vm.start()

        let deviceID = UUID()
        bluetooth.emit(.deviceInfoUpdated(BudsDeviceInfo(
            peripheralID: deviceID,
            model: .buds3Pro,
            name: "Galaxy Buds3 Pro",
            firmwareVersion: "R630XXU0AXK1",
            colorName: "Silver",
            hasSamsungControlPipe: true
        )))
        bluetooth.emit(.connectionStateChanged(.connected))

        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(vm.activeModel, .buds3Pro)
        XCTAssertTrue(vm.capabilities.supportsAdaptiveMode)
        XCTAssertTrue(vm.capabilities.supportsBladeLights)
        XCTAssertTrue(vm.capabilities.supportsCustomEqualizer)

        // Dispatch Buds3 Pro exclusive controls
        vm.setListeningMode(.adaptive)
        vm.setANCStrength(3)
        vm.setSirenDetect(true)
        vm.setAdaptiveVolume(true)
        vm.setBladeLightStyle(.breathing)
        vm.setCustomEqualizerBand(index: 0, value: 6)

        XCTAssertEqual(vm.controls.listeningMode, .adaptive)
        XCTAssertEqual(vm.controls.ancStrength, 3)
        XCTAssertTrue(vm.controls.sirenDetectEnabled)
        XCTAssertTrue(vm.controls.adaptiveVolumeEnabled)
        XCTAssertEqual(vm.controls.touchControls.bladeLightStyle, .breathing)
        XCTAssertEqual(vm.controls.equalizerPreset, .custom)
        XCTAssertEqual(vm.controls.customEqualizerBands[0], 6)

        // Switching profile to Buds4 Pro preserves Adaptive & Custom EQ, disables Blade Lights
        vm.selectModelOverride(.buds4Pro)
        XCTAssertEqual(vm.activeModel, .buds4Pro)
        XCTAssertTrue(vm.capabilities.supportsAdaptiveMode)
        XCTAssertFalse(vm.capabilities.supportsBladeLights)
        XCTAssertEqual(vm.controls.listeningMode, .adaptive)
        XCTAssertEqual(vm.controls.equalizerPreset, .custom)

        // Switching profile to Buds2 clamps Adaptive -> ANC and Custom EQ -> Normal
        vm.selectModelOverride(.buds2)
        XCTAssertEqual(vm.controls.listeningMode, .anc)
        XCTAssertEqual(vm.controls.equalizerPreset, .normal)

        vm.stop()
    }

    @MainActor
    func testBatteryAndChargingTransitionsFireAllBatteryNotifications() async throws {
        let bluetooth = FakeBluetoothService()
        let store = InMemorySettingsStore()
        let notifications = RecordingNotificationService()
        let haptics = NoOpHaptics()

        let vm = BudsSessionViewModel(
            bluetoothService: bluetooth,
            settingsStore: store,
            notificationService: notifications,
            haptics: haptics
        )
        vm.start()

        // Drop left bud to 18% -> Low Battery
        bluetooth.emit(.batteryUpdated(BudsBatteryState(
            left: BatteryComponent(percentage: 18, chargingState: .discharging),
            right: BatteryComponent(percentage: 80, chargingState: .discharging),
            chargingCase: BatteryComponent(percentage: 60, chargingState: .discharging),
            source: .gattBatteryService
        )))

        // Start charging left bud -> Charging Started
        bluetooth.emit(.batteryUpdated(BudsBatteryState(
            left: BatteryComponent(percentage: 22, chargingState: .charging),
            right: BatteryComponent(percentage: 80, chargingState: .discharging),
            chargingCase: BatteryComponent(percentage: 60, chargingState: .discharging),
            source: .gattBatteryService
        )))

        // Complete charging -> Charging Completed
        bluetooth.emit(.batteryUpdated(BudsBatteryState(
            left: BatteryComponent(percentage: 100, chargingState: .fullyCharged),
            right: BatteryComponent(percentage: 80, chargingState: .discharging),
            chargingCase: BatteryComponent(percentage: 60, chargingState: .discharging),
            source: .gattBatteryService
        )))

        try await Task.sleep(for: .milliseconds(100))

        XCTAssertTrue(notifications.postedEvents.contains {
            if case .lowBattery("Left Earbud", 18) = $0 { return true }
            return false
        })
        XCTAssertTrue(notifications.postedEvents.contains {
            if case .chargingStarted("Left Earbud", 22) = $0 { return true }
            return false
        })
        XCTAssertTrue(notifications.postedEvents.contains {
            if case .chargingCompleted("Left Earbud") = $0 { return true }
            return false
        })

        vm.stop()
    }

    @MainActor
    func testConnectableDeviceReplacesBroadcastPlaceholderAndFiltersNearbyDevices() async throws {
        let bluetooth = FakeBluetoothService()
        let store = InMemorySettingsStore()
        let notifications = RecordingNotificationService()
        let haptics = NoOpHaptics()

        let vm = BudsSessionViewModel(
            bluetoothService: bluetooth,
            settingsStore: store,
            notificationService: notifications,
            haptics: haptics
        )
        vm.start()

        let broadcastID = UUID()
        let pairedID = UUID()
        let genericID = UUID()

        // 1. Non-connectable 0x0075 beacon arrives first
        bluetooth.emit(.discoveredDeviceUpdated(DiscoveredBudsDevice(
            id: broadcastID,
            name: "Galaxy Buds3 Pro",
            model: .buds3Pro,
            rssi: -46,
            colorName: "Silver",
            isCaseLidOpen: true,
            isSystemConnected: false,
            isConnectable: false,
            isConfirmedSamsung: true
        )))

        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(vm.activeCandidateDevice?.id, broadcastID)
        XCTAssertEqual(vm.activeCandidateDevice?.isConnectable, false)

        // 2. Real system-connected GATT peripheral arrives -> replaces placeholder and upgrades selection!
        bluetooth.emit(.discoveredDeviceUpdated(DiscoveredBudsDevice(
            id: pairedID,
            name: "Kaan's Buds",
            model: .buds3Pro,
            rssi: -50,
            isCaseLidOpen: true,
            isSystemConnected: true,
            isConnectable: true,
            isConfirmedSamsung: true
        )))

        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(vm.discoveredDevices.count, 1)
        XCTAssertEqual(vm.activeCandidateDevice?.id, pairedID)
        XCTAssertEqual(vm.activeCandidateDevice?.isConnectable, true)

        // 3. Generic nearby BLE device is hidden from visibleDiscoveredDevices while a connectable Samsung bud is present,
        //    and revealed when Show All Nearby Devices is toggled on
        let genericDevice = DiscoveredBudsDevice(
            id: genericID,
            name: "Custom Renamed Audio",
            model: .buds2Pro,
            rssi: -60,
            isConnectable: true,
            isConfirmedSamsung: false
        )
        bluetooth.emit(.discoveredDeviceUpdated(genericDevice))
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(vm.visibleDiscoveredDevices.count, 1)

        vm.setShowAllNearbyDevices(true)
        XCTAssertEqual(vm.visibleDiscoveredDevices.count, 2)

        vm.setShowAllNearbyDevices(false)
        XCTAssertEqual(vm.visibleDiscoveredDevices.count, 1)

        vm.stop()
    }

    @MainActor
    func testMissingControlPipeTriggersRetryAndWriteStatusUpdates() async throws {
        let bluetooth = FakeBluetoothService()
        let store = InMemorySettingsStore()
        let notifications = RecordingNotificationService()
        let haptics = NoOpHaptics()

        let vm = BudsSessionViewModel(
            bluetoothService: bluetooth,
            settingsStore: store,
            notificationService: notifications,
            haptics: haptics
        )
        vm.start()

        // Connected battery-only (missing A7A473E9)
        let id = UUID()
        bluetooth.emit(.deviceInfoUpdated(BudsDeviceInfo(
            peripheralID: id,
            model: .buds2Pro,
            name: "Galaxy Buds2 Pro",
            hasSamsungControlPipe: false,
            discoveredServiceUUIDs: ["180F"]
        )))
        bluetooth.emit(.connectionStateChanged(.connected))
        try await Task.sleep(for: .milliseconds(80))

        // Tapping ANC triggers control pipe retry & surfaces clear error instead of silent no-op
        vm.setListeningMode(.anc)
        XCTAssertEqual(bluetooth.retryControlPipeCalls, 1)
        XCTAssertNotNil(vm.lastErrorMessage)
        XCTAssertEqual(vm.lastWriteSucceeded, false)

        // Switching BLE write mode forwards directly to Bluetooth service
        vm.setBLEWriteMode(.withoutResponse)
        XCTAssertEqual(bluetooth.bleWriteMode, .withoutResponse)

        // Write status updates propagate cleanly to ViewModel
        bluetooth.emit(.writeStatusUpdated(succeeded: true, detail: "Confirmed: Set Listening Mode -> Noise Cancellation"))
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(vm.lastWriteSucceeded, true)
        XCTAssertEqual(vm.lastWriteFeedback, "Confirmed: Set Listening Mode -> Noise Cancellation")

        // Verify Buds Core color ID (322)
        XCTAssertEqual(GalaxyBudsModel.identify(modelColorID: 322)?.model, .budsCore)

        vm.stop()
    }

    @MainActor
    func testProtocolProbeSMEPAndModelOverridePreservation() async throws {
        let bluetooth = FakeBluetoothService()
        let store = InMemorySettingsStore()
        let notifications = RecordingNotificationService()
        let haptics = NoOpHaptics()

        let vm = BudsSessionViewModel(
            bluetoothService: bluetooth,
            settingsStore: store,
            notificationService: notifications,
            haptics: haptics
        )
        let diagnostics = DeviceDiagnosticsViewModel(session: vm)
        vm.start()

        let id = UUID()
        bluetooth.emit(.deviceInfoUpdated(BudsDeviceInfo(
            peripheralID: id,
            model: .buds2Pro,
            name: "Galaxy Buds2 Pro",
            firmwareVersion: "R510XXU0AZD1",
            hasSamsungControlPipe: true,
            hasSecondarySamsungPipe: true,
            isControlPipeNotifying: true,
            activeControlHandleCount: 2
        )))
        bluetooth.emit(.connectionStateChanged(.connected))
        try await Task.sleep(for: .milliseconds(80))

        // Trigger hardware protocol probe
        vm.runProtocolProbe()
        XCTAssertEqual(bluetooth.runProtocolProbeCalls, 1)

        // Verify diagnostic report includes CCCD, handle count, and 8FE1 pipe
        let report = diagnostics.buildDiagnosticReport()
        XCTAssertTrue(report.contains("BES Notify CCCD (A7A48322): Subscribed"))
        XCTAssertTrue(report.contains("Active Control Handles: 2 earbud(s)"))
        XCTAssertTrue(report.contains("Secondary Samsung Pipe (8FE1): Present"))

        // Verify manual model override survives subsequent DIS updates for the same peripheral
        vm.selectModelOverride(.buds3Pro)
        bluetooth.emit(.deviceInfoUpdated(BudsDeviceInfo(
            peripheralID: id,
            model: .buds2Pro,
            name: "Galaxy Buds2 Pro",
            firmwareVersion: "R510XXU0AZD1",
            hasSamsungControlPipe: true
        )))
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(vm.activeModel, .buds3Pro)

        // Verify SMEP FC...CC alternate ANC frame preserves length + CRC bytes
        let smepANC = SamsungPacketCodec.encodeAlternateSMEP(messageID: .noiseControls, payload: [ListeningMode.anc.rawValue])
        XCTAssertEqual(smepANC.hexDescription, "FC 04 00 78 01 D1 91 CC")

        vm.stop()
    }
}

// MARK: - Protocol Test Doubles

@MainActor
private final class FakeBluetoothService: BudsBluetoothServiceProtocol {
    let events: AsyncStream<BluetoothServiceEvent>
    private let continuation: AsyncStream<BluetoothServiceEvent>.Continuation
    var currentConnectionState: ConnectionState = .idle
    var includeAllNearbyDevices: Bool = false
    var bleWriteMode: BLEWriteMode = .automatic
    var retryControlPipeCalls: Int = 0
    var runProtocolProbeCalls: Int = 0
    var sentFrames: [(Data, String)] = []

    init() {
        let (stream, continuation) = AsyncStream<BluetoothServiceEvent>.makeStream()
        self.events = stream
        self.continuation = continuation
    }

    func emit(_ event: BluetoothServiceEvent) {
        if case .connectionStateChanged(let state) = event {
            currentConnectionState = state
        }
        continuation.yield(event)
    }

    func startScanning() {}
    func stopScanning() {}
    func connect(to peripheralID: UUID) {}
    func attemptAutoReconnect(to peripheralIDs: [UUID]) {}
    func disconnect() {}
    func refreshRSSI() {}
    func refreshTelemetry() {}
    func retryControlPipeDiscovery() {
        retryControlPipeCalls += 1
    }

    func runProtocolProbe() {
        runProtocolProbeCalls += 1
    }

    func sendFrame(_ frame: Data, description: String) throws {
        sentFrames.append((frame, description))
    }
}

@MainActor
private final class InMemorySettingsStore: SettingsStoreProtocol {
    var appearanceMode: AppearanceMode = .white
    var autoReconnectEnabled: Bool = true
    var notificationPreferences: NotificationPreferences = NotificationPreferences()
    var lastConnectedPeripheralID: UUID?
    var knownPeripheralIDs: [UUID] = []
    var lastConnectedDeviceName: String?
    var lastConnectedModel: GalaxyBudsModel?
    private var controlStates: [UUID: BudsControlState] = [:]

    func rememberPeripheralID(_ id: UUID) {
        knownPeripheralIDs.removeAll { $0 == id }
        knownPeripheralIDs.insert(id, at: 0)
    }

    func loadControlState(for peripheralID: UUID) -> BudsControlState? {
        controlStates[peripheralID]
    }

    func saveControlState(_ state: BudsControlState, for peripheralID: UUID) {
        controlStates[peripheralID] = state
    }

    func forgetDevice(peripheralID: UUID?) {
        if let peripheralID {
            controlStates.removeValue(forKey: peripheralID)
        }
        knownPeripheralIDs.removeAll()
        lastConnectedPeripheralID = nil
        lastConnectedDeviceName = nil
        lastConnectedModel = nil
    }
}

@MainActor
private final class RecordingNotificationService: NotificationServiceProtocol {
    var postedEvents: [BudsNotificationEvent] = []
    func configure() {}
    func authorizationStatus() async -> NotificationAuthStatus { .authorized }
    func requestAuthorization() async -> Bool { true }
    func post(event: BudsNotificationEvent, preferences: NotificationPreferences) async {
        postedEvents.append(event)
    }
}

@MainActor
private final class NoOpHaptics: HapticFeedbackProtocol {
    func trigger(_ event: HapticEvent) {}
}
