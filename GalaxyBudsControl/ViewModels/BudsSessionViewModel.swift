//
//  BudsSessionViewModel.swift
//  GalaxyBudsControl
//
//  Central MVVM session coordinator managing BLE lifecycle, automatic discovery,
//  the animated connection popup, live battery/RSSI telemetry, all Galaxy Buds2 Pro
//  controls, and UserNotifications event dispatch.
//

import Foundation
import Observation

@MainActor
@Observable
public final class BudsSessionViewModel {
    // MARK: - Observable UI State

    public private(set) var connectionState: ConnectionState = .idle
    public private(set) var discoveredDevices: [DiscoveredBudsDevice] = []
    public var selectedDiscoveryID: UUID?
    public var isConnectionSheetPresented: Bool = false

    public private(set) var battery: BudsBatteryState = BudsBatteryState()
    public private(set) var controls: BudsControlState = BudsControlState()
    public private(set) var deviceInfo: BudsDeviceInfo = BudsDeviceInfo()
    public private(set) var currentRSSI: Int?
    public private(set) var rssiHistory: [RSSISample] = []
    public private(set) var logs: [DeviceLogEntry] = []

    public private(set) var lastErrorMessage: String?
    public private(set) var lastStatusBanner: String?

    // MARK: - Dependencies

    private let bluetoothService: BudsBluetoothServiceProtocol
    private let settingsStore: SettingsStoreProtocol
    private let notificationService: NotificationServiceProtocol
    private let haptics: HapticFeedbackProtocol

    // MARK: - Internal Session Tracking

    private var eventStreamTask: Task<Void, Never>?
    private var bannerDismissTask: Task<Void, Never>?
    private var sheetDismissCooldownUntil: Date?
    private var hasStarted = false
    private var wasPreviouslyConnected = false
    private var notifiedLowBatteryComponents: Set<String> = []
    private var autoReconnectAttempted = false

    private static let maxLogCount = 400
    private static let maxRSSISamples = 48

    // MARK: - Computed Properties

    public var isConnected: Bool {
        connectionState.isConnected
    }

    public var signalQuality: SignalQuality {
        SignalQuality(rssi: currentRSSI ?? activeCandidateDevice?.rssi)
    }

    public var displayDeviceName: String {
        if isConnected {
            return deviceInfo.name
        }
        if let candidate = activeCandidateDevice {
            return candidate.name
        }
        return settingsStore.lastConnectedDeviceName ?? "Galaxy Buds2 Pro"
    }

    /// Primary discovered Galaxy Buds2 Pro device highlighted in the connection bottom sheet.
    public var activeCandidateDevice: DiscoveredBudsDevice? {
        if let selectedDiscoveryID,
           let match = discoveredDevices.first(where: { $0.id == selectedDiscoveryID }) {
            return match
        }
        return discoveredDevices.first
    }

    /// Indicates whether live BLE controls can currently be dispatched over `A7A473E9`.
    public var canSendCommands: Bool {
        isConnected && deviceInfo.hasSamsungControlPipe
    }

    // MARK: - Initialization

    public init(
        bluetoothService: BudsBluetoothServiceProtocol,
        settingsStore: SettingsStoreProtocol,
        notificationService: NotificationServiceProtocol,
        haptics: HapticFeedbackProtocol
    ) {
        self.bluetoothService = bluetoothService
        self.settingsStore = settingsStore
        self.notificationService = notificationService
        self.haptics = haptics

        if let savedID = settingsStore.lastConnectedPeripheralID,
           let savedControls = settingsStore.loadControlState(for: savedID) {
            self.controls = savedControls
        }
        if let savedName = settingsStore.lastConnectedDeviceName {
            self.deviceInfo.name = savedName
        }
    }

    // MARK: - Lifecycle

    /// Begins observing the BLE event stream, restores remembered peripheral connection
    /// when Auto Reconnect is enabled, and initiates passive discovery.
    public func start() {
        guard !hasStarted else { return }
        hasStarted = true

        notificationService.configure()

        eventStreamTask = Task { [weak self] in
            guard let self else { return }
            for await event in bluetoothService.events {
                guard !Task.isCancelled else { break }
                self.handleBluetoothEvent(event)
            }
        }

        if settingsStore.autoReconnectEnabled,
           let lastID = settingsStore.lastConnectedPeripheralID {
            autoReconnectAttempted = true
            bluetoothService.attemptAutoReconnect(to: lastID)
        } else {
            bluetoothService.startScanning()
        }
    }

    /// Called when the application returns to the foreground.
    public func handleSceneDidBecomeActive() {
        if isConnected {
            bluetoothService.refreshTelemetry()
            return
        }
        if settingsStore.autoReconnectEnabled,
           let lastID = settingsStore.lastConnectedPeripheralID,
           connectionState == .idle {
            bluetoothService.attemptAutoReconnect(to: lastID)
        } else if connectionState == .idle {
            bluetoothService.startScanning()
        }
    }

    /// Cancels active background tasks cleanly (for tests or teardown).
    public func stop() {
        eventStreamTask?.cancel()
        eventStreamTask = nil
        bannerDismissTask?.cancel()
        bannerDismissTask = nil
        bluetoothService.stopScanning()
    }

    // MARK: - Connection Sheet & BLE Session Actions

    public func presentConnectionSheet() {
        haptics.trigger(.lightImpact)
        sheetDismissCooldownUntil = nil
        isConnectionSheetPresented = true
        if !isConnected {
            bluetoothService.startScanning()
        }
    }

    public func dismissConnectionSheet(userCancelled: Bool) {
        isConnectionSheetPresented = false
        if userCancelled {
            // Avoid re-popping on the very next advertisement burst when user intentionally cancels.
            sheetDismissCooldownUntil = Date().addingTimeInterval(45)
            if connectionState == .connecting || connectionState == .discoveringServices {
                bluetoothService.disconnect()
            }
        }
    }

    public func startScanning() {
        haptics.trigger(.lightImpact)
        lastErrorMessage = nil
        bluetoothService.startScanning()
    }

    public func connectToCandidate() {
        if let candidate = activeCandidateDevice {
            connect(to: candidate.id)
        } else if let savedID = settingsStore.lastConnectedPeripheralID {
            connect(to: savedID)
        } else {
            bluetoothService.startScanning()
        }
    }

    public func connect(to peripheralID: UUID) {
        haptics.trigger(.mediumImpact)
        lastErrorMessage = nil
        selectedDiscoveryID = peripheralID
        if let savedControls = settingsStore.loadControlState(for: peripheralID) {
            controls = savedControls
        }
        bluetoothService.connect(to: peripheralID)
    }

    public func disconnect() {
        haptics.trigger(.lightImpact)
        if controls.findMyEarbuds.isSearching {
            stopFindMyEarbuds()
        }
        bluetoothService.disconnect()
    }

    public func refreshTelemetry() {
        guard isConnected else { return }
        bluetoothService.refreshTelemetry()
    }

    public func clearLogs() {
        haptics.trigger(.lightImpact)
        logs.removeAll()
    }

    // MARK: - Galaxy Buds2 Pro Audio & Noise Controls

    public func setListeningMode(_ mode: ListeningMode) {
        guard controls.listeningMode != mode || !controls.isSyncedFromHardware else { return }
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setListeningMode(mode)
        dispatchControlCommand(frame, description: "Set Listening Mode -> \(mode.title)") {
            controls.listeningMode = mode
        }
    }

    public func setANCWithOneEarbud(_ enabled: Bool) {
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setANCWithOneEarbud(enabled)
        dispatchControlCommand(frame, description: "ANC With One Earbud -> \(enabled ? "On" : "Off")") {
            controls.ancWithOneEarbud = enabled
        }
    }

    public func setAmbientVolume(_ level: AmbientVolumeLevel) {
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setAmbientVolume(level)
        dispatchControlCommand(frame, description: "Set Ambient Volume -> \(level.title)") {
            controls.ambientVolume = level
        }
    }

    public func setExtraHighAmbient(_ enabled: Bool) {
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setExtraHighAmbient(enabled)
        dispatchControlCommand(frame, description: "Extra High Ambient -> \(enabled ? "On" : "Off")") {
            controls.extraHighAmbient = enabled
        }
    }

    public func setAmbientDuringCalls(_ enabled: Bool) {
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setAmbientDuringCalls(enabled)
        dispatchControlCommand(frame, description: "Ambient During Calls -> \(enabled ? "On" : "Off")") {
            controls.ambientDuringCalls = enabled
        }
    }

    public func setVoiceDetect(_ enabled: Bool) {
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setVoiceDetect(enabled)
        dispatchControlCommand(frame, description: "Voice Detect -> \(enabled ? "On" : "Off")") {
            controls.voiceDetectEnabled = enabled
        }
    }

    public func setVoiceDetectDuration(_ duration: VoiceDetectDuration) {
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setVoiceDetectDuration(duration)
        dispatchControlCommand(frame, description: "Voice Detect Duration -> \(duration.accessibleTitle)") {
            controls.voiceDetectDuration = duration
        }
    }

    // MARK: - Equalizer

    public func setEqualizerPreset(_ preset: EqualizerPreset) {
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setEqualizer(preset)
        dispatchControlCommand(frame, description: "Set Equalizer -> \(preset.title)") {
            controls.equalizerPreset = preset
        }
    }

    // MARK: - Touch Controls

    public func updateTouchControls(_ mutate: (inout TouchControlsState) -> Void) {
        haptics.trigger(.selection)
        var updated = controls.touchControls
        mutate(&updated)
        let frame = Buds2ProCommandBuilder.setTouchControls(updated)
        dispatchControlCommand(frame, description: "Update Touch Controls (0x90)") {
            controls.touchControls = updated
        }
    }

    public func setTouchHoldAction(_ action: TouchHoldAction, for side: EarbudSide) {
        haptics.trigger(.selection)
        var updated = controls.touchControls
        switch side {
        case .left:
            updated.leftHoldAction = action
        case .right:
            updated.rightHoldAction = action
        }
        let frame = Buds2ProCommandBuilder.setTouchHoldActions(
            left: updated.leftHoldAction,
            right: updated.rightHoldAction
        )
        dispatchControlCommand(
            frame,
            description: "Touch & Hold (\(side.title)) -> \(action.title(for: side))"
        ) {
            controls.touchControls = updated
        }
    }

    public func setTouchHoldNoiseCycle(_ cycle: TouchHoldNoiseCycle, for side: EarbudSide) {
        guard cycle.enabledCount >= 2 else { return }
        haptics.trigger(.selection)
        var updated = controls.touchControls
        switch side {
        case .left:
            updated.leftNoiseCycle = cycle
        case .right:
            updated.rightNoiseCycle = cycle
        }
        let frame = Buds2ProCommandBuilder.setTouchHoldNoiseCycle(
            left: updated.leftNoiseCycle,
            right: updated.rightNoiseCycle
        )
        dispatchControlCommand(frame, description: "Touch & Hold Noise Cycle (\(side.title))") {
            controls.touchControls = updated
        }
    }

    public func setDoubleTapEdgeVolume(_ enabled: Bool) {
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setDoubleTapEdgeVolume(enabled)
        dispatchControlCommand(frame, description: "Double-Tap Edge Volume -> \(enabled ? "On" : "Off")") {
            controls.touchControls.doubleTapEdgeVolume = enabled
        }
    }

    // MARK: - Find My Earbuds

    public func startFindMyEarbuds() {
        haptics.trigger(.mediumImpact)
        let frame = Buds2ProCommandBuilder.startFindMyEarbuds()
        dispatchControlCommand(frame, description: "Start Find My Earbuds (0xA0)") {
            controls.findMyEarbuds = FindMyEarbudsState(isSearching: true, leftMuted: false, rightMuted: false)
        }
    }

    public func stopFindMyEarbuds() {
        haptics.trigger(.lightImpact)
        let frame = Buds2ProCommandBuilder.stopFindMyEarbuds()
        dispatchControlCommand(frame, description: "Stop Find My Earbuds (0xA1)") {
            controls.findMyEarbuds = FindMyEarbudsState(isSearching: false, leftMuted: false, rightMuted: false)
        }
    }

    public func toggleFindMute(side: EarbudSide) {
        guard controls.findMyEarbuds.isSearching else { return }
        haptics.trigger(.selection)
        var updated = controls.findMyEarbuds
        switch side {
        case .left:
            updated.leftMuted.toggle()
        case .right:
            updated.rightMuted.toggle()
        }
        let frame = Buds2ProCommandBuilder.setFindMyEarbudsMute(
            leftMuted: updated.leftMuted,
            rightMuted: updated.rightMuted
        )
        dispatchControlCommand(
            frame,
            description: "Find My Earbuds Mute (L:\(updated.leftMuted ? "Muted" : "On"), R:\(updated.rightMuted ? "Muted" : "On"))"
        ) {
            controls.findMyEarbuds = updated
        }
    }

    // MARK: - Device Reset

    /// Dispatches Samsung factory reset (`0x50`). Must only be invoked after explicit user confirmation.
    public func performFactoryReset() {
        haptics.trigger(.mediumImpact)
        let frame = Buds2ProCommandBuilder.factoryReset()
        dispatchControlCommand(frame, description: "Factory Reset (0x50)") {
            controls = BudsControlState()
            settingsStore.forgetDevice(peripheralID: deviceInfo.peripheralID)
            showTemporaryBanner("Reset command sent to earbuds.")
        }
    }

    // MARK: - Private Command Dispatch

    private func dispatchControlCommand(
        _ frame: Data,
        description: String,
        onSuccess: () -> Void
    ) {
        do {
            try bluetoothService.sendFrame(frame, description: description)
            onSuccess()
            lastErrorMessage = nil
            persistCurrentControlState()
        } catch {
            haptics.trigger(.error)
            let message = error.localizedDescription
            lastErrorMessage = message
            appendLog(DeviceLogEntry(category: .error, message: message))
            scheduleBannerClear()
        }
    }

    private func persistCurrentControlState() {
        guard let peripheralID = deviceInfo.peripheralID ?? settingsStore.lastConnectedPeripheralID else { return }
        settingsStore.saveControlState(controls, for: peripheralID)
    }

    private func showTemporaryBanner(_ text: String) {
        lastStatusBanner = text
        scheduleBannerClear()
    }

    private func scheduleBannerClear() {
        bannerDismissTask?.cancel()
        bannerDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.lastErrorMessage = nil
            self?.lastStatusBanner = nil
        }
    }

    // MARK: - BLE Event Handling

    private func handleBluetoothEvent(_ event: BluetoothServiceEvent) {
        switch event {
        case .connectionStateChanged(let newState):
            handleConnectionStateTransition(to: newState)
        case .discoveredDeviceUpdated(let device):
            handleDiscoveredDevice(device)
        case .rssiUpdated(let rssi):
            currentRSSI = rssi
            rssiHistory.append(RSSISample(rssi: rssi))
            if rssiHistory.count > Self.maxRSSISamples {
                rssiHistory.removeFirst(rssiHistory.count - Self.maxRSSISamples)
            }
        case .batteryUpdated(let newBattery):
            handleBatteryUpdate(newBattery)
        case .deviceInfoUpdated(let info):
            deviceInfo = info
            if let id = info.peripheralID {
                settingsStore.lastConnectedPeripheralID = id
                settingsStore.lastConnectedDeviceName = info.name
            }
        case .inboundProtocolEvent(let protoEvent):
            handleInboundProtocolEvent(protoEvent)
        case .logEmitted(let entry):
            appendLog(entry)
        }
    }

    private func handleConnectionStateTransition(to newState: ConnectionState) {
        let previousState = connectionState
        connectionState = newState

        if newState == .connected && !previousState.isConnected {
            wasPreviouslyConnected = true
            haptics.trigger(.connectedSuccess)
            if let id = deviceInfo.peripheralID {
                settingsStore.lastConnectedPeripheralID = id
                settingsStore.lastConnectedDeviceName = deviceInfo.name
                if let cached = settingsStore.loadControlState(for: id) {
                    controls = cached
                }
            }
            let name = deviceInfo.name
            let prefs = settingsStore.notificationPreferences
            Task {
                await self.notificationService.post(event: .connected(deviceName: name), preferences: prefs)
            }
        } else if previousState.isConnected && !newState.isConnected {
            haptics.trigger(.disconnectedWarning)
            controls.findMyEarbuds.isSearching = false
            currentRSSI = nil
            notifiedLowBatteryComponents.removeAll()
            let name = deviceInfo.name
            let prefs = settingsStore.notificationPreferences
            Task {
                await self.notificationService.post(event: .disconnected(deviceName: name), preferences: prefs)
            }
            if settingsStore.autoReconnectEnabled,
               wasPreviouslyConnected,
               let id = settingsStore.lastConnectedPeripheralID,
               newState == .idle {
                bluetoothService.startScanning()
                appendLog(DeviceLogEntry(category: .bluetooth, message: "Scanning for automatic reconnection to \(id.uuidString)"))
            }
        } else if case .failed(let reason) = newState {
            haptics.trigger(.error)
            lastErrorMessage = reason
            scheduleBannerClear()
            if autoReconnectAttempted {
                autoReconnectAttempted = false
                bluetoothService.startScanning()
            }
        }
    }

    private func handleDiscoveredDevice(_ device: DiscoveredBudsDevice) {
        if let index = discoveredDevices.firstIndex(where: { $0.id == device.id }) {
            discoveredDevices[index] = device
        } else {
            discoveredDevices.append(device)
        }

        discoveredDevices.sort { lhs, rhs in
            if lhs.isSystemConnected != rhs.isSystemConnected {
                return lhs.isSystemConnected
            }
            return lhs.rssi > rhs.rssi
        }

        if selectedDiscoveryID == nil {
            selectedDiscoveryID = discoveredDevices.first?.id
        }

        // Mirror advertised battery while not yet connected so the popup shows live levels immediately.
        if !isConnected, let advBattery = device.advertisedBattery, device.id == activeCandidateDevice?.id {
            handleBatteryUpdate(advBattery)
        }

        // Auto-present the signature bottom sheet when Galaxy Buds2 Pro are discovered nearby.
        let inCooldown = sheetDismissCooldownUntil.map { Date() < $0 } ?? false
        if !isConnected, !isConnectionSheetPresented, !inCooldown {
            isConnectionSheetPresented = true
        }
    }

    private func handleBatteryUpdate(_ newBattery: BudsBatteryState) {
        let oldBattery = battery
        battery = newBattery

        let prefs = settingsStore.notificationPreferences
        evaluateComponentNotifications(name: "Left Earbud", old: oldBattery.left, new: newBattery.left, prefs: prefs)
        evaluateComponentNotifications(name: "Right Earbud", old: oldBattery.right, new: newBattery.right, prefs: prefs)
        evaluateComponentNotifications(name: "Charging Case", old: oldBattery.chargingCase, new: newBattery.chargingCase, prefs: prefs)
    }

    private func evaluateComponentNotifications(
        name: String,
        old: BatteryComponent,
        new: BatteryComponent,
        prefs: NotificationPreferences
    ) {
        // 1. Low battery notification (debounced until battery recovers or begins charging).
        if let level = new.percentage {
            if new.isLow(threshold: prefs.lowBatteryThreshold) {
                if !notifiedLowBatteryComponents.contains(name) {
                    notifiedLowBatteryComponents.insert(name)
                    Task {
                        await self.notificationService.post(
                            event: .lowBattery(componentName: name, percentage: level),
                            preferences: prefs
                        )
                    }
                }
            } else if level > prefs.lowBatteryThreshold + 5 || new.chargingState == .charging {
                notifiedLowBatteryComponents.remove(name)
            }
        }

        // 2. Charging started notification.
        if old.chargingState != .charging && new.chargingState == .charging {
            Task {
                await self.notificationService.post(
                    event: .chargingStarted(componentName: name, percentage: new.percentage),
                    preferences: prefs
                )
            }
        }

        // 3. Charging completed notification.
        let reachedFullCharge = (old.chargingState == .charging && new.chargingState == .fullyCharged) ||
            (old.chargingState == .charging && old.percentage != 100 && new.percentage == 100)
        if reachedFullCharge {
            Task {
                await self.notificationService.post(
                    event: .chargingCompleted(componentName: name),
                    preferences: prefs
                )
            }
        }
    }

    private func handleInboundProtocolEvent(_ event: InboundBudsEvent) {
        switch event {
        case let .extendedStatus(_, _, _, _, _, _, mode, eq, ambientVol, extraHigh, ambientCalls, ancOne, voiceDetect, voiceDuration, touch, _, _, _, _):
            if let mode { controls.listeningMode = mode }
            if let eq { controls.equalizerPreset = eq }
            if let ambientVol { controls.ambientVolume = ambientVol }
            if let extraHigh { controls.extraHighAmbient = extraHigh }
            if let ambientCalls { controls.ambientDuringCalls = ambientCalls }
            if let ancOne { controls.ancWithOneEarbud = ancOne }
            if let voiceDetect { controls.voiceDetectEnabled = voiceDetect }
            if let voiceDuration { controls.voiceDetectDuration = voiceDuration }
            if let touch { controls.touchControls = touch }
            controls.isSyncedFromHardware = true
            persistCurrentControlState()

        case .noiseControlChanged(let mode):
            controls.listeningMode = mode
            controls.isSyncedFromHardware = true
            persistCurrentControlState()

        case .ambientVolumeChanged(let level):
            controls.ambientVolume = level
            controls.isSyncedFromHardware = true
            persistCurrentControlState()

        case .touchLockChanged(let isLocked):
            controls.touchControls.touchEnabled = !isLocked
            controls.isSyncedFromHardware = true
            persistCurrentControlState()

        case let .findMuteChanged(leftMuted, rightMuted):
            controls.findMyEarbuds.leftMuted = leftMuted
            controls.findMyEarbuds.rightMuted = rightMuted

        case .shortStatus, .versionInfo, .acknowledgement:
            break
        }
    }

    private func appendLog(_ entry: DeviceLogEntry) {
        logs.insert(entry, at: 0)
        if logs.count > Self.maxLogCount {
            logs.removeLast(logs.count - Self.maxLogCount)
        }
    }
}
