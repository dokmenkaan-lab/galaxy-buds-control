//
//  BudsSessionViewModel.swift
//  GalaxyBudsControl
//
//  Central MVVM session coordinator managing BLE lifecycle, automatic discovery,
//  multi-model support (Galaxy Buds Pro, Buds2, Buds2 Pro, Buds FE, Buds3,
//  Buds3 Pro, Buds3 FE, Buds4, Buds4 Pro), live battery/RSSI telemetry,
//  all supported controls, and UserNotifications dispatch.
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
    public private(set) var showAllNearbyDevices: Bool = false

    public private(set) var battery: BudsBatteryState = BudsBatteryState()
    public private(set) var controls: BudsControlState = BudsControlState()
    public private(set) var deviceInfo: BudsDeviceInfo = BudsDeviceInfo()
    public private(set) var currentRSSI: Int?
    public private(set) var rssiHistory: [RSSISample] = []
    public private(set) var logs: [DeviceLogEntry] = []

    public private(set) var lastErrorMessage: String?
    public private(set) var lastStatusBanner: String?
    public private(set) var lastWriteFeedback: String?
    public private(set) var lastWriteSucceeded: Bool?
    public private(set) var bleWriteMode: BLEWriteMode = .automatic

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
    private var manualModelOverride: GalaxyBudsModel?
    private var manualOverridePeripheralID: UUID?

    private static let maxLogCount = 400
    private static let maxRSSISamples = 48

    // MARK: - Computed Properties

    public var isConnected: Bool {
        connectionState.isConnected
    }

    /// Active Galaxy Buds model governing artwork form factor, wire payloads, and feature availability.
    public var activeModel: GalaxyBudsModel {
        if isConnected {
            return deviceInfo.model
        }
        if let candidate = activeCandidateDevice, candidate.isConfirmedSamsung {
            return candidate.model
        }
        return settingsStore.lastConnectedModel ?? deviceInfo.model
    }

    public var capabilities: BudsModelCapabilities {
        activeModel.capabilities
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
        return settingsStore.lastConnectedDeviceName ?? activeModel.displayName
    }

    /// Samsung Galaxy Buds discovered nearby or paired with iOS.
    public var samsungDiscoveredDevices: [DiscoveredBudsDevice] {
        discoveredDevices.filter { $0.isConfirmedSamsung }
    }

    /// Other connectable nearby/paired BLE devices (for selecting renamed earbuds).
    public var otherNearbyDevices: [DiscoveredBudsDevice] {
        discoveredDevices.filter { !$0.isConfirmedSamsung && $0.isConnectable }
    }

    /// Devices displayed in the connection sheet picker:
    /// Shows Samsung buds first, and automatically includes nearby connectable BLE devices
    /// whenever the user toggles "Show All" OR no connectable Samsung peripheral is detected yet.
    public var visibleDiscoveredDevices: [DiscoveredBudsDevice] {
        let hasConnectableSamsung = samsungDiscoveredDevices.contains { $0.isConnectable }
        if showAllNearbyDevices || !hasConnectableSamsung {
            return discoveredDevices
        }
        return samsungDiscoveredDevices
    }

    /// Primary discovered Galaxy Buds device highlighted in the connection bottom sheet.
    public var activeCandidateDevice: DiscoveredBudsDevice? {
        let pool = visibleDiscoveredDevices
        if let selectedDiscoveryID,
           let match = pool.first(where: { $0.id == selectedDiscoveryID }) {
            return match
        }
        return pool.first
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

        if let savedModel = settingsStore.lastConnectedModel {
            self.deviceInfo.model = savedModel
            self.deviceInfo.modelNumber = savedModel.modelNumber
        }
        if let savedID = settingsStore.lastConnectedPeripheralID,
           let savedControls = settingsStore.loadControlState(for: savedID) {
            self.controls = savedControls
        }
        if let savedName = settingsStore.lastConnectedDeviceName {
            self.deviceInfo.name = savedName
        } else {
            self.deviceInfo.name = self.deviceInfo.model.displayName
        }
    }

    // MARK: - Lifecycle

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

        let knownIDs = settingsStore.knownPeripheralIDs
        if settingsStore.autoReconnectEnabled, !knownIDs.isEmpty {
            autoReconnectAttempted = true
            bluetoothService.attemptAutoReconnect(to: knownIDs)
        } else {
            bluetoothService.startScanning()
        }
    }

    public func handleSceneDidBecomeActive() {
        if isConnected {
            bluetoothService.refreshTelemetry()
            return
        }
        let knownIDs = settingsStore.knownPeripheralIDs
        if settingsStore.autoReconnectEnabled,
           !knownIDs.isEmpty,
           connectionState == .idle {
            bluetoothService.attemptAutoReconnect(to: knownIDs)
        } else if connectionState == .idle || connectionState == .discovered {
            bluetoothService.startScanning()
        }
    }

    public func stop() {
        eventStreamTask?.cancel()
        eventStreamTask = nil
        bannerDismissTask?.cancel()
        bannerDismissTask = nil
        bluetoothService.stopScanning()
    }

    /// Toggles showing all connectable nearby/system BLE peripherals so renamed earbuds can be selected manually.
    public func setShowAllNearbyDevices(_ enabled: Bool) {
        haptics.trigger(.selection)
        showAllNearbyDevices = enabled
        bluetoothService.includeAllNearbyDevices = true
        if !enabled {
            let pool = visibleDiscoveredDevices
            if let selectedID = selectedDiscoveryID,
               !pool.contains(where: { $0.id == selectedID }) {
                selectedDiscoveryID = pool.first?.id
            }
        } else if !isConnected {
            bluetoothService.startScanning()
        }
    }

    /// Allows manually overriding the active Galaxy Buds model (useful for renamed earbuds before DIS loads).
    public func selectModelOverride(_ model: GalaxyBudsModel) {
        haptics.trigger(.selection)
        manualModelOverride = model
        manualOverridePeripheralID = deviceInfo.peripheralID
        deviceInfo.model = model
        deviceInfo.modelNumber = model.modelNumber
        if !isConnected {
            deviceInfo.name = model.displayName
        }
        settingsStore.lastConnectedModel = model
        clampControlStateForActiveModel()
        appendLog(DeviceLogEntry(category: .system, message: "Selected model profile: \(model.displayName) (\(model.modelNumber))"))
    }

    // MARK: - Connection Sheet & BLE Session Actions

    public func presentConnectionSheet() {
        haptics.trigger(.lightImpact)
        sheetDismissCooldownUntil = nil
        lastErrorMessage = nil
        isConnectionSheetPresented = true
        if !isConnected {
            bluetoothService.startScanning()
        }
    }

    public func dismissConnectionSheet(userCancelled: Bool) {
        isConnectionSheetPresented = false
        if userCancelled {
            sheetDismissCooldownUntil = Date().addingTimeInterval(30)
            if connectionState == .connecting || connectionState == .discoveringServices || connectionState == .reconnecting {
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
        lastErrorMessage = nil
        if let candidate = activeCandidateDevice {
            connect(to: candidate.id)
        } else if let savedID = settingsStore.knownPeripheralIDs.first {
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

    public func setBLEWriteMode(_ mode: BLEWriteMode) {
        haptics.trigger(.selection)
        bleWriteMode = mode
        bluetoothService.bleWriteMode = mode
        showTemporaryBanner("BLE write mode: \(mode.description)")
    }

    public func retryControlPipe() {
        haptics.trigger(.lightImpact)
        lastErrorMessage = nil
        bluetoothService.retryControlPipeDiscovery()
        showTemporaryBanner("Searching for Samsung control pipe (A7A473E9)…")
    }

    public func runProtocolProbe() {
        haptics.trigger(.mediumImpact)
        lastErrorMessage = nil
        bluetoothService.runProtocolProbe()
        showTemporaryBanner("Running multi-pipe BLE probe (A7A4 + 8FE1 + sibling bud)…")
    }

    public func sendManagerHandshake() {
        haptics.trigger(.lightImpact)
        let frame = Buds2ProCommandBuilder.managerInfo()
        dispatchControlCommand(frame, description: "Manager Info Handshake (0x88)") {
            showTemporaryBanner("Sent 0x88 Manager Info handshake.")
        }
    }

    public func clearLogs() {
        haptics.trigger(.lightImpact)
        logs.removeAll()
    }

    // MARK: - Noise Control, Ambient & Smart Audio

    public func setListeningMode(_ mode: ListeningMode) {
        guard capabilities.supportedListeningModes.contains(mode) else { return }
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setListeningMode(mode)
        dispatchControlCommand(frame, description: "Set Listening Mode -> \(mode.title)") {
            controls.listeningMode = mode
        }
    }

    public func setANCStrength(_ level: Int) {
        guard capabilities.supportsANCStrength else { return }
        haptics.trigger(.selection)
        let maxLevel = max(capabilities.ancStrengthSteps - 1, 1)
        let clamped = min(max(level, 0), maxLevel)
        let frame = Buds2ProCommandBuilder.setANCStrength(clamped, model: activeModel)
        dispatchControlCommand(frame, description: "Set ANC Strength -> \(clamped + 1)/\(capabilities.ancStrengthSteps)") {
            controls.ancStrength = clamped
        }
    }

    public func setANCWithOneEarbud(_ enabled: Bool) {
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setANCWithOneEarbud(enabled, model: activeModel)
        dispatchControlCommand(frame, description: "ANC With One Earbud -> \(enabled ? "On" : "Off")") {
            controls.ancWithOneEarbud = enabled
        }
    }

    public func setAmbientVolume(_ level: AmbientVolumeLevel) {
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setAmbientVolume(level, model: activeModel)
        dispatchControlCommand(frame, description: "Set Ambient Volume -> \(level.fullTitle)") {
            controls.ambientVolume = level
        }
    }

    public func setExtraHighAmbient(_ enabled: Bool) {
        guard capabilities.supportsExtraHighAmbient else { return }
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
        guard capabilities.supportsVoiceDetect else { return }
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setVoiceDetect(enabled)
        dispatchControlCommand(frame, description: "Voice Detect -> \(enabled ? "On" : "Off")") {
            controls.voiceDetectEnabled = enabled
        }
    }

    public func setVoiceDetectDuration(_ duration: VoiceDetectDuration) {
        guard capabilities.supportsVoiceDetect else { return }
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setVoiceDetectDuration(duration)
        dispatchControlCommand(frame, description: "Voice Detect Duration -> \(duration.accessibleTitle)") {
            controls.voiceDetectDuration = duration
        }
    }

    public func setSirenDetect(_ enabled: Bool) {
        guard capabilities.supportsSirenDetect else { return }
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setSirenDetect(enabled)
        dispatchControlCommand(frame, description: "Siren Detect -> \(enabled ? "On" : "Off")") {
            controls.sirenDetectEnabled = enabled
        }
    }

    public func setAdaptiveVolume(_ enabled: Bool) {
        guard capabilities.supportsAdaptiveVolume else { return }
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setAdaptiveVolume(enabled)
        dispatchControlCommand(frame, description: "Adaptive Volume -> \(enabled ? "On" : "Off")") {
            controls.adaptiveVolumeEnabled = enabled
        }
    }

    public func setPauseMediaWhenRemoved(_ enabled: Bool) {
        guard capabilities.supportsPauseMediaWhenRemoved else { return }
        haptics.trigger(.selection)
        let frame = Buds2ProCommandBuilder.setPauseMediaWhenRemoved(enabled)
        dispatchControlCommand(frame, description: "Pause Media When Removed -> \(enabled ? "On" : "Off")") {
            controls.pauseMediaWhenRemoved = enabled
        }
    }

    // MARK: - Equalizer

    public func setEqualizerPreset(_ preset: EqualizerPreset) {
        guard capabilities.supportedEqualizerPresets.contains(preset) else { return }
        haptics.trigger(.selection)
        if preset == .custom {
            let curveFrame = Buds2ProCommandBuilder.setCustomEqualizer(bands: controls.customEqualizerBands)
            let selectFrame = Buds2ProCommandBuilder.setEqualizer(.custom)
            dispatchControlCommand(curveFrame, description: "Send 9-Band Custom EQ (0x89)") {
                controls.equalizerPreset = .custom
            }
            dispatchControlCommand(selectFrame, description: "Select Custom Equalizer (0x86)") {
                controls.equalizerPreset = .custom
            }
        } else {
            let frame = Buds2ProCommandBuilder.setEqualizer(preset)
            dispatchControlCommand(frame, description: "Set Equalizer -> \(preset.title)") {
                controls.equalizerPreset = preset
            }
        }
    }

    public func setCustomEqualizerBand(index: Int, value: Int) {
        guard capabilities.supportsCustomEqualizer, index >= 0, index < 9 else { return }
        haptics.trigger(.selection)
        var updatedBands = controls.customEqualizerBands
        updatedBands[index] = min(max(value, -10), 10)
        let curveFrame = Buds2ProCommandBuilder.setCustomEqualizer(bands: updatedBands)
        dispatchControlCommand(curveFrame, description: "Custom EQ Band \(EqualizerPreset.customBandLabels[index]) Hz -> \(updatedBands[index]) dB") {
            controls.customEqualizerBands = updatedBands
            controls.equalizerPreset = .custom
        }
        if controls.equalizerPreset == .custom {
            let selectFrame = Buds2ProCommandBuilder.setEqualizer(.custom)
            try? bluetoothService.sendFrame(selectFrame, description: "Activate Custom EQ (0x86)")
        }
    }

    public func resetCustomEqualizer() {
        guard capabilities.supportsCustomEqualizer else { return }
        haptics.trigger(.lightImpact)
        let flat = Array(repeating: 0, count: 9)
        let curveFrame = Buds2ProCommandBuilder.setCustomEqualizer(bands: flat)
        dispatchControlCommand(curveFrame, description: "Reset 9-Band Custom EQ (0x89)") {
            controls.customEqualizerBands = flat
        }
    }

    // MARK: - Touch / Pinch Controls & Blade Lights

    public func updateTouchControls(_ mutate: (inout TouchControlsState) -> Void) {
        haptics.trigger(.selection)
        var updated = controls.touchControls
        mutate(&updated)
        let frame = Buds2ProCommandBuilder.setTouchControls(updated, model: activeModel)
        dispatchControlCommand(frame, description: "Update Controls (\(activeModel.shortName) 0x90)") {
            controls.touchControls = updated
        }
    }

    public func setBladeLightStyle(_ style: BladeLightStyle) {
        guard capabilities.supportsBladeLights else { return }
        updateTouchControls { $0.bladeLightStyle = style }
    }

    public func setTouchHoldAction(_ action: TouchHoldAction, for side: EarbudSide) {
        haptics.trigger(.selection)
        var updated = controls.touchControls
        switch side {
        case .left: updated.leftHoldAction = action
        case .right: updated.rightHoldAction = action
        }
        let frame = Buds2ProCommandBuilder.setTouchHoldActions(
            left: updated.leftHoldAction,
            right: updated.rightHoldAction
        )
        dispatchControlCommand(
            frame,
            description: "Hold Action (\(side.title)) -> \(action.title(for: side))"
        ) {
            controls.touchControls = updated
        }
    }

    public func setTouchHoldNoiseCycle(_ cycle: TouchHoldNoiseCycle, for side: EarbudSide) {
        guard cycle.enabledCount(includeAdaptive: capabilities.supportsAdaptiveMode) >= 2 else { return }
        haptics.trigger(.selection)
        var updated = controls.touchControls
        switch side {
        case .left: updated.leftNoiseCycle = cycle
        case .right: updated.rightNoiseCycle = cycle
        }
        let frame = Buds2ProCommandBuilder.setTouchHoldNoiseCycle(
            left: updated.leftNoiseCycle,
            right: updated.rightNoiseCycle,
            model: activeModel
        )
        dispatchControlCommand(frame, description: "Hold Noise Cycle (\(side.title))") {
            controls.touchControls = updated
        }
    }

    public func setDoubleTapEdgeVolume(_ enabled: Bool) {
        guard capabilities.supportsEdgeDoubleTapVolume else { return }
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
        case .left: updated.leftMuted.toggle()
        case .right: updated.rightMuted.toggle()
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

    private func clampControlStateForActiveModel() {
        if !capabilities.supportedListeningModes.contains(controls.listeningMode) {
            controls.listeningMode = .anc
        }
        if !capabilities.supportedEqualizerPresets.contains(controls.equalizerPreset) {
            controls.equalizerPreset = .normal
        }
        if Int(controls.ambientVolume.rawValue) > capabilities.maxAmbientStep,
           let clamped = AmbientVolumeLevel(rawValue: UInt8(capabilities.maxAmbientStep)) {
            controls.ambientVolume = clamped
        }
    }

    private func dispatchControlCommand(
        _ frame: Data,
        description: String,
        onSuccess: () -> Void
    ) {
        guard isConnected else {
            haptics.trigger(.error)
            lastErrorMessage = "Connect your \(activeModel.displayName) first to control ANC and Equalizer."
            presentConnectionSheet()
            scheduleBannerClear(seconds: 7)
            return
        }

        if !deviceInfo.hasSamsungControlPipe {
            haptics.trigger(.error)
            bluetoothService.retryControlPipeDiscovery()
            let servicesText = deviceInfo.discoveredServiceUUIDs.isEmpty
                ? "none"
                : deviceInfo.discoveredServiceUUIDs.joined(separator: ", ")
            #if os(iOS)
            if !activeModel.supportsIOSBLEControl {
                lastErrorMessage = "\(activeModel.displayName) exposes Battery only over iOS BLE (Samsung restricts ANC & EQ on this model to Classic RFCOMM). Use the macOS or Windows app for full ANC & EQ."
            } else {
                lastErrorMessage = "Samsung BLE control channel (A7A473E9) was not found on this handle (services: \(servicesText)). Retrying discovery — keep both buds awake or open Pairing Mode."
            }
            #else
            lastErrorMessage = "Control channel not active yet (services: \(servicesText)). Retrying discovery — reconnect via Bluetooth Classic RFCOMM."
            #endif
            lastWriteSucceeded = false
            lastWriteFeedback = "Blocked — missing control pipe"
            appendLog(DeviceLogEntry(category: .error, message: lastErrorMessage ?? "Missing control pipe"))
            scheduleBannerClear(seconds: 10)
            return
        }

        do {
            try bluetoothService.sendFrame(frame, description: description)
            onSuccess()
            lastErrorMessage = nil
            lastWriteSucceeded = true
            lastWriteFeedback = "Sent: \(description)"
            persistCurrentControlState()
        } catch {
            haptics.trigger(.error)
            let message = error.localizedDescription
            lastErrorMessage = message
            lastWriteSucceeded = false
            lastWriteFeedback = "Failed: \(message)"
            appendLog(DeviceLogEntry(category: .error, message: message))
            scheduleBannerClear(seconds: 8)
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

    private func scheduleBannerClear(seconds: Int = 5) {
        bannerDismissTask?.cancel()
        bannerDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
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
            var merged = info
            if let overrideModel = manualModelOverride {
                if manualOverridePeripheralID == nil || merged.peripheralID == manualOverridePeripheralID {
                    merged.model = overrideModel
                    merged.modelNumber = overrideModel.modelNumber
                } else {
                    // Switched to a different physical earbud pair: clear the old override.
                    manualModelOverride = nil
                    manualOverridePeripheralID = nil
                }
            }
            deviceInfo = merged
            settingsStore.lastConnectedModel = merged.model
            clampControlStateForActiveModel()
            if let id = merged.peripheralID {
                settingsStore.lastConnectedPeripheralID = id
                settingsStore.rememberPeripheralID(id)
                settingsStore.lastConnectedDeviceName = merged.name
            }
        case .inboundProtocolEvent(let protoEvent):
            handleInboundProtocolEvent(protoEvent)
        case let .writeStatusUpdated(succeeded, detail):
            lastWriteSucceeded = succeeded
            lastWriteFeedback = detail
            if !succeeded {
                haptics.trigger(.error)
                lastErrorMessage = detail
                scheduleBannerClear(seconds: 8)
            }
        case .logEmitted(let entry):
            appendLog(entry)
        }
    }

    private func handleConnectionStateTransition(to newState: ConnectionState) {
        let previousState = connectionState
        connectionState = newState

        if newState == .connected && !previousState.isConnected {
            wasPreviouslyConnected = true
            lastErrorMessage = nil
            haptics.trigger(.connectedSuccess)
            settingsStore.lastConnectedModel = deviceInfo.model
            if let id = deviceInfo.peripheralID {
                settingsStore.lastConnectedPeripheralID = id
                settingsStore.rememberPeripheralID(id)
                settingsStore.lastConnectedDeviceName = deviceInfo.name
                if let cached = settingsStore.loadControlState(for: id) {
                    controls = cached
                    clampControlStateForActiveModel()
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
               !settingsStore.knownPeripheralIDs.isEmpty,
               newState == .idle {
                bluetoothService.startScanning()
                appendLog(DeviceLogEntry(category: .bluetooth, message: "Scanning for automatic reconnection"))
            }
        } else if case .failed(let reason) = newState {
            haptics.trigger(.error)
            lastErrorMessage = reason
            scheduleBannerClear(seconds: 12)
            if autoReconnectAttempted {
                autoReconnectAttempted = false
                bluetoothService.startScanning()
            }
        }
    }

    private func handleDiscoveredDevice(_ device: DiscoveredBudsDevice) {
        // Remove stale broadcast-only placeholders once a real connectable Samsung peripheral is discovered.
        if device.isConnectable && device.isConfirmedSamsung {
            discoveredDevices.removeAll { !$0.isConnectable }
        }

        if let index = discoveredDevices.firstIndex(where: { $0.id == device.id }) {
            discoveredDevices[index] = device
        } else {
            discoveredDevices.append(device)
            if discoveredDevices.count > 40 {
                discoveredDevices.removeLast(discoveredDevices.count - 40)
            }
        }

        discoveredDevices.sort { lhs, rhs in
            if lhs.isConfirmedSamsung != rhs.isConfirmedSamsung {
                return lhs.isConfirmedSamsung
            }
            if lhs.isConnectable != rhs.isConnectable {
                return lhs.isConnectable
            }
            if lhs.isSystemConnected != rhs.isSystemConnected {
                return lhs.isSystemConnected
            }
            return lhs.rssi > rhs.rssi
        }

        // Always upgrade selection away from nil or a removed/non-connectable placeholder when a real device is found.
        let pool = visibleDiscoveredDevices
        let currentSelection = selectedDiscoveryID.flatMap { id in pool.first(where: { $0.id == id }) }
        if currentSelection == nil || (currentSelection?.isConnectable == false && pool.first?.isConnectable == true) {
            selectedDiscoveryID = pool.first?.id
        }

        if !isConnected, let advBattery = device.advertisedBattery, device.id == activeCandidateDevice?.id {
            handleBatteryUpdate(advBattery)
        }

        let inCooldown = sheetDismissCooldownUntil.map { Date() < $0 } ?? false
        if !isConnected, !isConnectionSheetPresented, !inCooldown, device.isConfirmedSamsung {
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

        if old.chargingState != .charging && new.chargingState == .charging {
            Task {
                await self.notificationService.post(
                    event: .chargingStarted(componentName: name, percentage: new.percentage),
                    preferences: prefs
                )
            }
        }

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
        case let .extendedStatus(_, _, _, _, _, _, mode, eq, ambientVol, extraHigh, ambientCalls, ancOne, voiceDetect, voiceDuration, touch, _, _, _, _, _):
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
