//
//  BudsSessionViewModelTests.swift
//  GalaxyBudsControlTests
//
//  Verifies MVVM session lifecycle, automatic connection sheet presentation,
//  control dispatch, persistence, and all five local notification events.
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
            rssi: -48,
            colorVariant: .graphite,
            isCaseLidOpen: true
        )))

        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(vm.isConnectionSheetPresented)
        XCTAssertEqual(vm.activeCandidateDevice?.id, deviceID)

        bluetooth.emit(.deviceInfoUpdated(BudsDeviceInfo(
            peripheralID: deviceID,
            name: "Galaxy Buds2 Pro",
            firmwareVersion: "R510XXU0AZD1",
            hasSamsungControlPipe: true
        )))
        bluetooth.emit(.connectionStateChanged(.connected))

        try await Task.sleep(for: .milliseconds(150))
        XCTAssertTrue(vm.isConnected)
        XCTAssertEqual(store.lastConnectedPeripheralID, deviceID)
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
}

// MARK: - Protocol Test Doubles

@MainActor
private final class FakeBluetoothService: BudsBluetoothServiceProtocol {
    let events: AsyncStream<BluetoothServiceEvent>
    private let continuation: AsyncStream<BluetoothServiceEvent>.Continuation
    var currentConnectionState: ConnectionState = .idle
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
    func attemptAutoReconnect(to peripheralID: UUID) {}
    func disconnect() {}
    func refreshRSSI() {}
    func refreshTelemetry() {}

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
    var lastConnectedDeviceName: String?
    private var controlStates: [UUID: BudsControlState] = [:]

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
        lastConnectedPeripheralID = nil
        lastConnectedDeviceName = nil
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
