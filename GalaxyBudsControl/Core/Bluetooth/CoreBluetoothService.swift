//
//  CoreBluetoothService.swift
//  GalaxyBudsControl
//
//  Production CoreBluetooth BLE central service communicating directly with
//  Samsung Galaxy Buds Pro, Buds2, Buds2 Pro, Buds FE, Buds Core, Buds3,
//  Buds3 Pro, Buds3 FE, Buds4, and Buds4 Pro using exclusively public Apple APIs.
//

@preconcurrency import CoreBluetooth
import Foundation
import OSLog

/// Hardware-verified `CoreBluetooth` implementation of `BudsBluetoothServiceProtocol`.
///
/// Reliability design for real iPhone + Galaxy Buds hardware:
/// - Connects with empty options (`[:]`) and never kills pending connections prematurely
///   (earbuds waking from sleep or negotiating LE Audio can take 15–45s to answer).
/// - Uses `registerForConnectionEvents` + `connectionEventDidOccur` so iOS notifies the app
///   the exact moment paired Galaxy Buds connect to Bluetooth audio.
/// - Waits on all known earbud LE Audio identities simultaneously (`alternatePeripherals`)
///   so using Left-only or Right-only works seamlessly.
/// - Never calls `connect()` on non-connectable Samsung `0x0075` battery beacons (`isConnectable == false`);
///   instead harvests live Left/Right/Case battery from `0x0075` broadcasts while connecting to the
///   real system-paired GATT peripheral exposing `A7A473E9`.
/// - Avoids writing CCCD on `A7A48322` or blasting unsolicited `0x63` status frames on connect
///   (known to drop the LE link on BES firmware).
/// - Strictly Swift 6 concurrency-safe via `DispatchQueue.main` + `MainActor.assumeIsolated`.
@MainActor
public final class CoreBluetoothService: NSObject, BudsBluetoothServiceProtocol {
    // MARK: - Public Event Stream & Configuration

    public let events: AsyncStream<BluetoothServiceEvent>
    private let eventContinuation: AsyncStream<BluetoothServiceEvent>.Continuation

    public private(set) var currentConnectionState: ConnectionState = .idle {
        didSet {
            if currentConnectionState != oldValue {
                emit(.connectionStateChanged(currentConnectionState))
            }
        }
    }

    public var includeAllNearbyDevices: Bool = true {
        didSet {
            guard includeAllNearbyDevices != oldValue else { return }
            if centralManager.state == .poweredOn, !currentConnectionState.isConnected {
                inspectSystemConnectedPeripherals(allowAutoConnectNow: false)
                startBLEScan()
            }
        }
    }

    public var bleWriteMode: BLEWriteMode = .automatic {
        didSet {
            if bleWriteMode != oldValue {
                autoFallbackToWithoutResponse = false
                log(.bluetooth, "BLE write mode set to \(bleWriteMode.description)")
            }
        }
    }

    // MARK: - CoreBluetooth Objects

    private var centralManager: CBCentralManager!
    private var activePeripheral: CBPeripheral?
    private var alternatePeripherals: [CBPeripheral] = []
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
    private var discoveredDevices: [UUID: DiscoveredBudsDevice] = [:]
    private var rememberedPeripheralIDs: [UUID] = []

    // Samsung GATT Pipe
    private var writeCharacteristic: CBCharacteristic?
    private var autoFallbackToWithoutResponse = false
    private var lastPendingWriteFrame: Data?
    private var lastPendingWriteDescription: String?

    // Standard Battery Service (0x180F) multi-instance mapping
    private enum BatterySlot: Hashable {
        case left
        case right
        case chargingCase
    }
    private var batteryServiceSlots: [ObjectIdentifier: BatterySlot] = [:]
    private var batteryLevelCharacteristics: [CBCharacteristic] = []
    private var batteryStatusCharacteristics: [CBCharacteristic] = []
    private var chargingTracker = BatteryChargingTracker()

    // Cached Telemetry (including passive 0x0075 broadcast enrichment)
    private var batteryState = BudsBatteryState()
    private var deviceInfo = BudsDeviceInfo()
    private var frameAssembler = SamsungFrameStreamAssembler()
    private var latestBroadcastBattery: BudsBatteryState?
    private var latestBroadcastModel: GalaxyBudsModel?
    private var latestBroadcastColor: String?

    // Connection Lifecycle & Anti-Race Tracking
    private var allowAutoConnect = true
    private var pendingScanRequested = false
    private var pendingAutoReconnectIDs: [UUID] = []
    private var pendingConnectID: UUID?
    private var connectIssuedAt: Date?
    private var retryNotBefore: Date = .distantPast
    private var restartAfterCancellationID: UUID?
    private var hasCompletedInitialDiscovery = false
    private var didFallbackDiscoverAllServices = false
    private var pickerLoggedIDs: Set<UUID> = []
    private var nonControlPipeIDs: Set<UUID> = []
    private var lastNearbyEmitByID: [UUID: Date] = [:]

    // Background Tasks
    private var rssiPollingTask: Task<Void, Never>?
    private var telemetryPollingTask: Task<Void, Never>?
    private var maintenanceTask: Task<Void, Never>?
    private var serviceDiscoveryWatchdogTask: Task<Void, Never>?
    private var passiveBatteryScanTask: Task<Void, Never>?

    private let logger = Logger(subsystem: "com.galaxybudscontrol.app", category: "CoreBluetooth")
    private static let restoreIdentifier = "com.galaxybudscontrol.central.manager"
    private static let connectOptions: [String: Any] = [:]
    private static let stalePendingConnectSeconds: TimeInterval = 90
    private static let serviceDiscoveryWatchdogSeconds: UInt64 = 12

    // MARK: - Initialization

    public override init() {
        let (stream, continuation) = AsyncStream<BluetoothServiceEvent>.makeStream(
            bufferingPolicy: .bufferingNewest(256)
        )
        self.events = stream
        self.eventContinuation = continuation
        super.init()

        #if os(iOS)
        let options: [String: Any] = [
            CBCentralManagerOptionShowPowerAlertKey: true,
            CBCentralManagerOptionRestoreIdentifierKey: Self.restoreIdentifier
        ]
        #else
        let options: [String: Any] = [
            CBCentralManagerOptionShowPowerAlertKey: true
        ]
        #endif
        self.centralManager = CBCentralManager(delegate: self, queue: .main, options: options)
    }

    // MARK: - BudsBluetoothServiceProtocol

    public func startScanning() {
        guard centralManager.state == .poweredOn else {
            pendingScanRequested = true
            updateStateForCentralState(centralManager.state)
            return
        }

        pendingScanRequested = false
        log(.bluetooth, "Scanning BLE & checking paired Galaxy Buds")

        startBLEScan()
        watchConnectionEvents()
        inspectSystemConnectedPeripherals(allowAutoConnectNow: allowAutoConnect && activePeripheral == nil)
        startMaintenanceLoop()

        if !currentConnectionState.isConnected &&
            currentConnectionState != .connecting &&
            currentConnectionState != .reconnecting &&
            currentConnectionState != .discoveringServices {
            currentConnectionState = discoveredDevices.isEmpty ? .scanning : .discovered
        }
    }

    public func stopScanning() {
        pendingScanRequested = false
        stopMaintenanceLoop()
        if centralManager.isScanning {
            centralManager.stopScan()
            log(.bluetooth, "Stopped BLE scan")
        }
        if currentConnectionState == .scanning {
            currentConnectionState = discoveredDevices.isEmpty ? .idle : .discovered
        }
    }

    public func connect(to peripheralID: UUID) {
        allowAutoConnect = true
        guard centralManager.state == .poweredOn else {
            pendingConnectID = peripheralID
            updateStateForCentralState(centralManager.state)
            return
        }

        pendingConnectID = nil
        pendingAutoReconnectIDs = []
        retryNotBefore = .distantPast

        // Guard against connecting to a non-connectable Samsung 0x0075 broadcast beacon.
        // Immediately check system-paired peripherals and redirect if a real GATT bud is ready!
        if let entry = discoveredDevices[peripheralID], !entry.isConnectable {
            log(.bluetooth, "Entry is a non-connectable 0x0075 battery broadcast; checking paired GATT devices…")
            inspectSystemConnectedPeripherals(allowAutoConnectNow: false)
            if let realBud = bestConnectableSamsungDevice() {
                log(.bluetooth, "Redirecting connect to paired GATT device \(realBud.name)")
                connect(to: realBud.id)
                return
            }

            let reason = "Only a non-connectable battery broadcast was detected. Pair your earbuds in iOS Settings → Bluetooth, open the case (or wear the right earbud), or pick your renamed device from the list below."
            log(.error, reason)
            currentConnectionState = .failed(reason)
            return
        }

        let targetPeripheral: CBPeripheral?
        if let cached = discoveredPeripherals[peripheralID] {
            targetPeripheral = cached
        } else {
            targetPeripheral = centralManager.retrievePeripherals(withIdentifiers: [peripheralID]).first
        }

        guard let peripheral = targetPeripheral else {
            log(.error, "Peripheral \(peripheralID.uuidString) not found in cache or system list")
            currentConnectionState = .failed(BudsBluetoothError.peripheralNotFound.localizedDescription)
            return
        }

        initiateConnect(to: peripheral, isAutoReconnect: false)
    }

    public func attemptAutoReconnect(to peripheralIDs: [UUID]) {
        rememberedPeripheralIDs = peripheralIDs
        allowAutoConnect = true

        guard centralManager.state == .poweredOn else {
            pendingAutoReconnectIDs = peripheralIDs
            return
        }

        pendingAutoReconnectIDs = []
        watchConnectionEvents()
        startBLEScan()
        startMaintenanceLoop()

        guard activePeripheral == nil || activePeripheral?.state == .disconnected else { return }

        // 1. Prefer any currently system-connected Galaxy Buds peripheral first.
        inspectSystemConnectedPeripherals(allowAutoConnectNow: true)
        if activePeripheral != nil { return }

        // 2. Otherwise initiate pending connects across ALL remembered earbud identities (left + right).
        if !peripheralIDs.isEmpty {
            let retrieved = centralManager.retrievePeripherals(withIdentifiers: peripheralIDs)
            if let primary = retrieved.first {
                discoveredPeripherals[primary.identifier] = primary
                initiateConnect(to: primary, isAutoReconnect: true)
                return
            }
        }

        if currentConnectionState == .idle {
            currentConnectionState = discoveredDevices.isEmpty ? .scanning : .discovered
        }
    }

    public func disconnect() {
        allowAutoConnect = false
        stopBackgroundTasks()
        cancelServiceDiscoveryWatchdog()
        cancelAlternates()
        pendingAutoReconnectIDs = []
        pendingConnectID = nil
        restartAfterCancellationID = nil
        connectIssuedAt = nil

        guard let peripheral = activePeripheral else {
            currentConnectionState = .idle
            return
        }

        currentConnectionState = .disconnecting
        log(.bluetooth, "Disconnecting from \(peripheral.name ?? "Galaxy Buds")")
        centralManager.cancelPeripheralConnection(peripheral)
    }

    public func refreshRSSI() {
        guard let peripheral = activePeripheral, peripheral.state == .connected else { return }
        peripheral.readRSSI()
    }

    public func refreshTelemetry() {
        guard let peripheral = activePeripheral, peripheral.state == .connected else { return }

        for characteristic in batteryLevelCharacteristics {
            peripheral.readValue(for: characteristic)
        }
        for characteristic in batteryStatusCharacteristics {
            peripheral.readValue(for: characteristic)
        }
        peripheral.readRSSI()

        // On models where GATT 0x180F is absent or partial (e.g. Buds4 Pro), run a brief
        // passive BLE scan burst to refresh Left/Right/Case battery from 0x0075 broadcasts.
        if batteryLevelCharacteristics.count < 2 {
            triggerBriefPassiveBatteryScan()
        }
    }

    public func retryControlPipeDiscovery() {
        guard centralManager.state == .poweredOn else { return }
        log(.bluetooth, "Retrying Samsung A7A473E9 control pipe discovery…")
        if let sibling = findBetterControlPipeSibling(excluding: activePeripheral?.identifier) {
            log(.bluetooth, "Switching to sibling peripheral \(peripheralTag(sibling)) for A7A473E9 control pipe")
            nonControlPipeIDs.remove(sibling.identifier)
            initiateConnect(to: sibling, isAutoReconnect: false)
            return
        }
        if let peripheral = activePeripheral, peripheral.state == .connected {
            didFallbackDiscoverAllServices = true
            hasCompletedInitialDiscovery = false
            peripheral.discoverServices(nil)
        }
        startBLEScan()
        startMaintenanceLoop()
    }

    public func sendFrame(_ frame: Data, description: String) throws {
        guard centralManager.state == .poweredOn else {
            throw BudsBluetoothError.bluetoothUnavailable
        }
        guard let peripheral = activePeripheral, peripheral.state == .connected else {
            throw BudsBluetoothError.notConnected
        }
        guard let writeChar = writeCharacteristic else {
            throw BudsBluetoothError.controlCharacteristicUnavailable
        }

        let writeType = resolvedWriteType(for: writeChar)
        lastPendingWriteFrame = frame
        lastPendingWriteDescription = description

        writeChunks(frame, to: writeChar, on: peripheral, type: writeType)

        let modeTag = writeType == .withoutResponse ? "noRsp" : "withRsp"
        log(.tx, "\(description) (\(modeTag))", hex: frame.hexDescription)
        if writeType == .withoutResponse {
            emit(.writeStatusUpdated(succeeded: true, detail: "Sent (\(description))"))
        }
    }

    private func resolvedWriteType(for writeChar: CBCharacteristic) -> CBCharacteristicWriteType {
        let canWithResponse = writeChar.properties.contains(.write)
        let canWithoutResponse = writeChar.properties.contains(.writeWithoutResponse)

        switch bleWriteMode {
        case .withResponse:
            return canWithResponse ? .withResponse : .withoutResponse
        case .withoutResponse:
            return canWithoutResponse ? .withoutResponse : .withResponse
        case .automatic:
            if autoFallbackToWithoutResponse && canWithoutResponse {
                return .withoutResponse
            }
            // Hardware-verified on Buds2 Pro, Buds3 Pro, Buds4 Pro & Buds Core (Pinna):
            // prefer `.withResponse` when advertised by A7A48311 so iOS confirms ATT delivery;
            // if an ATT write error ever occurs, didWriteValueFor automatically latches `.withoutResponse`.
            return canWithResponse ? .withResponse : .withoutResponse
        }
    }

    private func writeChunks(
        _ frame: Data,
        to writeChar: CBCharacteristic,
        on peripheral: CBPeripheral,
        type writeType: CBCharacteristicWriteType
    ) {
        let maxChunkSize = max(peripheral.maximumWriteValueLength(for: writeType), 20)
        var offset = 0
        while offset < frame.count {
            let end = min(offset + maxChunkSize, frame.count)
            let chunk = frame.subdata(in: offset..<end)
            peripheral.writeValue(chunk, for: writeChar, type: writeType)
            offset = end
        }
    }

    // MARK: - Core Connection State Machine

    private func initiateConnect(to peripheral: CBPeripheral, isAutoReconnect: Bool) {
        guard Date() >= retryNotBefore else { return }

        // Avoid re-issuing connect to the exact same already-connecting or connected peripheral,
        // which in CoreBluetooth cancels the in-flight connection attempt.
        if let current = activePeripheral, current.identifier == peripheral.identifier {
            if current.state == .connected {
                handleConnected(current)
                return
            }
            if current.state == .connecting && (currentConnectionState == .connecting || currentConnectionState == .reconnecting) {
                return
            }
        }

        if let old = activePeripheral, old.identifier != peripheral.identifier {
            restartAfterCancellationID = nil
            centralManager.cancelPeripheralConnection(old)
        }
        cancelAlternates()

        prepareSessionState(for: peripheral)
        activePeripheral = peripheral
        peripheral.delegate = self
        discoveredPeripherals[peripheral.identifier] = peripheral
        connectIssuedAt = Date()

        if peripheral.state == .connected {
            handleConnected(peripheral)
            return
        }

        currentConnectionState = isAutoReconnect ? .reconnecting : .connecting
        log(.bluetooth, "Connecting to \(peripheralTag(peripheral))")
        centralManager.connect(peripheral, options: Self.connectOptions)
        startAlternateConnections(except: peripheral.identifier)
    }

    /// Also issue pending connects on every other known earbud identity (e.g. left vs right LE Audio bud).
    private func startAlternateConnections(except primaryID: UUID) {
        cancelAlternates()
        let otherIDs = rememberedPeripheralIDs.filter { $0 != primaryID }
        guard !otherIDs.isEmpty else { return }

        let others = centralManager.retrievePeripherals(withIdentifiers: otherIDs)
        for other in others where other.identifier != primaryID {
            other.delegate = self
            alternatePeripherals.append(other)
            discoveredPeripherals[other.identifier] = other
            centralManager.connect(other, options: Self.connectOptions)
            log(.bluetooth, "Also waiting for sibling identity \(peripheralTag(other))")
        }
    }

    private func cancelAlternates() {
        for alt in alternatePeripherals where alt.state != .connected {
            centralManager.cancelPeripheralConnection(alt)
        }
        alternatePeripherals.removeAll()
    }

    private func handleConnected(_ peripheral: CBPeripheral) {
        let isAlternate = peripheral.identifier != activePeripheral?.identifier &&
            alternatePeripherals.contains { $0.identifier == peripheral.identifier }

        if let active = activePeripheral, active.identifier != peripheral.identifier {
            guard isAlternate else { return }
            centralManager.cancelPeripheralConnection(active)
            alternatePeripherals.removeAll { $0.identifier == peripheral.identifier }
        }

        cancelAlternates()
        activePeripheral = peripheral
        peripheral.delegate = self
        connectIssuedAt = nil
        restartAfterCancellationID = nil
        didFallbackDiscoverAllServices = false
        hasCompletedInitialDiscovery = false

        // Always reset per-link GATT state on every connect/reconnect so stale handles never leak across sessions.
        writeCharacteristic = nil
        autoFallbackToWithoutResponse = false
        lastPendingWriteFrame = nil
        lastPendingWriteDescription = nil
        batteryServiceSlots.removeAll()
        batteryLevelCharacteristics.removeAll()
        batteryStatusCharacteristics.removeAll()
        frameAssembler.reset()

        let discovered = discoveredDevices[peripheral.identifier]
        let detectedModel = discovered?.model
            ?? (peripheral.name.flatMap { GalaxyBudsModel.identify(advertisedName: $0) })
            ?? latestBroadcastModel
            ?? deviceInfo.model
        deviceInfo.peripheralID = peripheral.identifier
        deviceInfo.model = detectedModel
        deviceInfo.modelNumber = detectedModel.modelNumber
        if let name = peripheral.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            deviceInfo.name = name
        } else if let dName = discovered?.name, !dName.isEmpty {
            deviceInfo.name = dName
        }
        deviceInfo.hasSamsungControlPipe = false
        deviceInfo.hasBatteryService = false
        deviceInfo.hasDeviceInfoService = false
        deviceInfo.hasVolumeService = false
        deviceInfo.discoveredServiceUUIDs = []
        emit(.deviceInfoUpdated(deviceInfo))

        rememberIdentity(peripheral.identifier)
        watchConnectionEvents()

        log(.bluetooth, "BLE link established with \(peripheralTag(peripheral))")
        currentConnectionState = .discoveringServices
        armServiceDiscoveryWatchdog(for: peripheral)

        // Discover Samsung + standard services first (avoids touching unrelated encrypted services).
        peripheral.discoverServices([
            GalaxyBudsUUIDs.samsungControlService,
            GalaxyBudsUUIDs.batteryService,
            GalaxyBudsUUIDs.deviceInformationService,
            GalaxyBudsUUIDs.volumeControlService
        ])
    }

    private func rememberIdentity(_ id: UUID) {
        if !rememberedPeripheralIDs.contains(id) {
            rememberedPeripheralIDs.insert(id, at: 0)
            if rememberedPeripheralIDs.count > 6 {
                rememberedPeripheralIDs = Array(rememberedPeripheralIDs.prefix(6))
            }
        }
    }

    private func watchConnectionEvents() {
        #if os(iOS)
        guard centralManager.state == .poweredOn else { return }
        if !rememberedPeripheralIDs.isEmpty {
            centralManager.registerForConnectionEvents(options: [.peripheralUUIDs: rememberedPeripheralIDs])
        } else {
            centralManager.registerForConnectionEvents(options: [.serviceUUIDs: [GalaxyBudsUUIDs.samsungControlService]])
        }
        #endif
    }

    // MARK: - Scan, Retrieval & Gentle Maintenance Loop

    private func startBLEScan() {
        guard centralManager.state == .poweredOn else { return }
        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
    }

    private func startMaintenanceLoop() {
        stopMaintenanceLoop()
        maintenanceTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled, let self else { break }
                guard self.centralManager.state == .poweredOn else { continue }

                // If connected WITH the Samsung control pipe, we are fully ready — stop polling.
                if self.currentConnectionState.isConnected && self.writeCharacteristic != nil {
                    break
                }

                // If connected Battery-only (missing A7A473E9), keep checking for a sibling earbud exposing A7A473E9!
                if self.currentConnectionState.isConnected && self.writeCharacteristic == nil {
                    if let sibling = self.findBetterControlPipeSibling(excluding: self.activePeripheral?.identifier) {
                        self.log(.bluetooth, "Found sibling control bud \(self.peripheralTag(sibling)) — upgrading from battery-only handle")
                        self.nonControlPipeIDs.remove(sibling.identifier)
                        self.initiateConnect(to: sibling, isAutoReconnect: false)
                        break
                    }
                    continue
                }

                // Continuously check for newly system-connected Galaxy Buds (e.g. case just opened or sibling bud worn).
                self.inspectSystemConnectedPeripherals(allowAutoConnectNow: self.allowAutoConnect)

                // Safe recovery if a deliberate cancel-for-restart missed its disconnect callback.
                if let p = self.activePeripheral,
                   self.restartAfterCancellationID == p.identifier,
                   p.state == .disconnected,
                   let issued = self.connectIssuedAt,
                   Date().timeIntervalSince(issued) > 8 {
                    self.restartAfterCancellationID = nil
                    self.connectIssuedAt = Date()
                    self.centralManager.connect(p, options: Self.connectOptions)
                    self.log(.bluetooth, "Re-issued connect after cancel for \(self.peripheralTag(p))")
                } else if let p = self.activePeripheral,
                          p.state != .connected,
                          self.currentConnectionState == .connecting || self.currentConnectionState == .reconnecting,
                          let issued = self.connectIssuedAt,
                          Date().timeIntervalSince(issued) > Self.stalePendingConnectSeconds {
                    // Gentle 90s safety net: cleanly cancel and wait for didDisconnect before re-issuing.
                    self.log(.bluetooth, "Pending connect stale after \(Int(Self.stalePendingConnectSeconds))s; refreshing \(self.peripheralTag(p))")
                    self.restartAfterCancellationID = p.identifier
                    self.connectIssuedAt = Date()
                    self.centralManager.cancelPeripheralConnection(p)
                }
            }
        }
    }

    private func stopMaintenanceLoop() {
        maintenanceTask?.cancel()
        maintenanceTask = nil
    }

    private func armServiceDiscoveryWatchdog(for peripheral: CBPeripheral) {
        serviceDiscoveryWatchdogTask?.cancel()
        let targetID = peripheral.identifier
        serviceDiscoveryWatchdogTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.serviceDiscoveryWatchdogSeconds))
            guard !Task.isCancelled, let self else { return }
            guard self.activePeripheral?.identifier == targetID,
                  !self.hasCompletedInitialDiscovery else { return }
            self.log(.bluetooth, "Service discovery watchdog elapsed; finalizing BLE session")
            self.finalizeConnectionIfReady()
        }
    }

    private func cancelServiceDiscoveryWatchdog() {
        serviceDiscoveryWatchdogTask?.cancel()
        serviceDiscoveryWatchdogTask = nil
    }

    private func triggerBriefPassiveBatteryScan() {
        guard centralManager.state == .poweredOn, !centralManager.isScanning else { return }
        passiveBatteryScanTask?.cancel()
        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
        passiveBatteryScanTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, let self else { return }
            if self.currentConnectionState.isConnected && self.centralManager.isScanning {
                self.centralManager.stopScan()
            }
        }
    }

    private func bestConnectableSamsungDevice(excluding excludedID: UUID? = nil) -> DiscoveredBudsDevice? {
        discoveredDevices.values
            .filter { $0.isConnectable && $0.isConfirmedSamsung && $0.id != excludedID }
            .sorted { lhs, rhs in
                let lhsHasPipe = !nonControlPipeIDs.contains(lhs.id)
                let rhsHasPipe = !nonControlPipeIDs.contains(rhs.id)
                if lhsHasPipe != rhsHasPipe {
                    return lhsHasPipe
                }
                if lhs.isSystemConnected != rhs.isSystemConnected {
                    return lhs.isSystemConnected
                }
                return lhs.rssi > rhs.rssi
            }
            .first
    }

    /// Searches system-connected and scanned peripherals for another earbud handle that exposes `A7A473E9`
    /// (or has not yet been ruled out as battery-only).
    private func findBetterControlPipeSibling(excluding excludedID: UUID?) -> CBPeripheral? {
        guard centralManager.state == .poweredOn else { return nil }

        // 1. Unconditional match: any system-connected peripheral exposing A7A473E9.
        let samsungSiblings = centralManager.retrieveConnectedPeripherals(
            withServices: GalaxyBudsUUIDs.samsungPrimaryRetrievalServices
        )
        if let direct = samsungSiblings.first(where: { $0.identifier != excludedID }) {
            discoveredPeripherals[direct.identifier] = direct
            return direct
        }

        // 2. Secondary match: another paired Galaxy Buds handle (e.g. Right vs Left bud) not yet marked battery-only.
        let secondarySiblings = centralManager.retrieveConnectedPeripherals(
            withServices: GalaxyBudsUUIDs.secondaryRetrievalServices
        )
        if let budSibling = secondarySiblings.first(where: {
            $0.identifier != excludedID &&
            !nonControlPipeIDs.contains($0.identifier) &&
            (GalaxyBudsModel.looksLikeBuds($0.name) || rememberedPeripheralIDs.contains($0.identifier))
        }) {
            discoveredPeripherals[budSibling.identifier] = budSibling
            return budSibling
        }

        // 3. Previously scanned connectable Samsung peripheral not marked battery-only.
        if let scanned = bestConnectableSamsungDevice(excluding: excludedID),
           !nonControlPipeIDs.contains(scanned.id),
           let peripheral = discoveredPeripherals[scanned.id] ?? centralManager.retrievePeripherals(withIdentifiers: [scanned.id]).first {
            return peripheral
        }

        return nil
    }

    // MARK: - Private Session Management

    private func prepareSessionState(for peripheral: CBPeripheral) {
        stopBackgroundTasks()
        writeCharacteristic = nil
        batteryServiceSlots.removeAll()
        batteryLevelCharacteristics.removeAll()
        batteryStatusCharacteristics.removeAll()
        chargingTracker.reset()
        frameAssembler.reset()
        hasCompletedInitialDiscovery = false
        didFallbackDiscoverAllServices = false

        let discovered = discoveredDevices[peripheral.identifier]
        let detectedModel = discovered?.model
            ?? (peripheral.name.flatMap { GalaxyBudsModel.identify(advertisedName: $0) })
            ?? latestBroadcastModel
            ?? .buds2Pro
        batteryState = discovered?.advertisedBattery ?? latestBroadcastBattery ?? BudsBatteryState()
        deviceInfo = BudsDeviceInfo(
            peripheralID: peripheral.identifier,
            model: detectedModel,
            name: discovered?.name ?? peripheral.name ?? detectedModel.displayName,
            modelNumber: detectedModel.modelNumber,
            colorName: discovered?.colorName ?? latestBroadcastColor
        )
        emit(.deviceInfoUpdated(deviceInfo))
        if batteryState.hasAnyReading {
            emit(.batteryUpdated(batteryState))
        }
    }

    private func inspectSystemConnectedPeripherals(allowAutoConnectNow: Bool) {
        guard centralManager.state == .poweredOn else { return }

        var seenIDs = Set<UUID>()
        var autoConnectCandidate: CBPeripheral?

        // 1. Unconditional match: ANY system-connected peripheral exposing Samsung A7A473E9
        //    is guaranteed to be Galaxy Buds — even if renamed or peripheral.name is nil!
        let samsungConnected = centralManager.retrieveConnectedPeripherals(
            withServices: GalaxyBudsUUIDs.samsungPrimaryRetrievalServices
        )
        for peripheral in samsungConnected {
            seenIDs.insert(peripheral.identifier)
            registerSystemConnectedPeripheral(peripheral, guaranteedSamsung: true)
            if autoConnectCandidate == nil || rememberedPeripheralIDs.contains(peripheral.identifier) {
                autoConnectCandidate = peripheral
            }
        }

        // 2. Secondary match: Battery, DIS, and LE Audio (CSIS/VCS/ASCS/BASS/PACS/MICS) peripherals.
        //    All paired peripherals are surfaced in the picker so renamed earbuds are always selectable!
        let secondaryConnected = centralManager.retrieveConnectedPeripherals(
            withServices: GalaxyBudsUUIDs.secondaryRetrievalServices
        )
        for peripheral in secondaryConnected where !seenIDs.contains(peripheral.identifier) {
            let name = peripheral.name ?? ""
            let looksLikeBuds = GalaxyBudsModel.looksLikeBuds(name)
            let isRemembered = rememberedPeripheralIDs.contains(peripheral.identifier)
            let guaranteedSamsung = looksLikeBuds || isRemembered

            seenIDs.insert(peripheral.identifier)
            registerSystemConnectedPeripheral(peripheral, guaranteedSamsung: guaranteedSamsung)

            if guaranteedSamsung && autoConnectCandidate == nil {
                autoConnectCandidate = peripheral
            }
        }

        if allowAutoConnectNow, let candidate = autoConnectCandidate {
            if activePeripheral == nil {
                log(.bluetooth, "Auto-connecting to system-paired \(peripheralTag(candidate))")
                initiateConnect(to: candidate, isAutoReconnect: false)
            } else {
                tryAttachAlternateIfWaiting(candidate)
            }
        }
    }

    /// If we are waiting on an offline earbud (e.g. Left bud in case) and another paired earbud
    /// comes online in iOS, attach it as a simultaneous alternate connect without cancelling the primary wait.
    private func tryAttachAlternateIfWaiting(_ peripheral: CBPeripheral) {
        guard allowAutoConnect,
              centralManager.state == .poweredOn,
              let active = activePeripheral,
              active.state != .connected,
              currentConnectionState != .discoveringServices,
              peripheral.identifier != active.identifier,
              !alternatePeripherals.contains(where: { $0.identifier == peripheral.identifier }) else {
            return
        }
        peripheral.delegate = self
        alternatePeripherals.append(peripheral)
        discoveredPeripherals[peripheral.identifier] = peripheral
        centralManager.connect(peripheral, options: Self.connectOptions)
        log(.bluetooth, "Also connecting to newly online earbud \(peripheralTag(peripheral))")
    }

    private func registerSystemConnectedPeripheral(_ peripheral: CBPeripheral, guaranteedSamsung: Bool) {
        let name = peripheral.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let detectedByName = name.isEmpty ? nil : GalaxyBudsModel.identify(advertisedName: name)
        let resolvedModel = detectedByName
            ?? discoveredDevices[peripheral.identifier]?.model
            ?? (guaranteedSamsung ? latestBroadcastModel : nil)
            ?? .buds2Pro

        discoveredPeripherals[peripheral.identifier] = peripheral
        let displayName = name.isEmpty
            ? (guaranteedSamsung ? resolvedModel.displayName : "Paired Device [\(peripheral.identifier.uuidString.prefix(4))]")
            : name

        var entry = discoveredDevices[peripheral.identifier] ?? DiscoveredBudsDevice(
            id: peripheral.identifier,
            name: displayName,
            model: resolvedModel,
            rssi: -48,
            colorName: guaranteedSamsung ? latestBroadcastColor : nil,
            advertisedBattery: guaranteedSamsung ? latestBroadcastBattery : nil,
            isCaseLidOpen: true,
            isSystemConnected: true,
            isConnectable: true,
            isConfirmedSamsung: guaranteedSamsung
        )
        entry.isSystemConnected = true
        entry.isConnectable = true
        entry.isConfirmedSamsung = entry.isConfirmedSamsung || guaranteedSamsung
        entry.model = resolvedModel
        entry.lastSeen = Date()
        if !name.isEmpty {
            entry.name = name
        }
        if guaranteedSamsung {
            if entry.colorName == nil { entry.colorName = latestBroadcastColor }
            if entry.advertisedBattery == nil { entry.advertisedBattery = latestBroadcastBattery }
            pruneBroadcastOnlyPlaceholders()
        }

        let isNew = discoveredDevices[peripheral.identifier] == nil
        discoveredDevices[peripheral.identifier] = entry

        if isNew || shouldEmitUpdate(for: peripheral.identifier) {
            emit(.discoveredDeviceUpdated(entry))
        }

        if isNew {
            logPickerOnce(peripheral, "connected to iPhone (Samsung: \(guaranteedSamsung ? "Yes" : "Other"))")
        }

        if currentConnectionState == .scanning {
            currentConnectionState = .discovered
        }
    }

    private func pruneBroadcastOnlyPlaceholders() {
        let staleIDs = discoveredDevices.values.filter { !$0.isConnectable }.map(\.id)
        for id in staleIDs {
            discoveredDevices.removeValue(forKey: id)
            discoveredPeripherals.removeValue(forKey: id)
        }
    }

    private func shouldEmitUpdate(for id: UUID) -> Bool {
        let now = Date()
        if let last = lastNearbyEmitByID[id], now.timeIntervalSince(last) < 3.0 {
            return false
        }
        lastNearbyEmitByID[id] = now
        return true
    }

    private func logPickerOnce(_ peripheral: CBPeripheral, _ detail: String) {
        guard !pickerLoggedIDs.contains(peripheral.identifier) else { return }
        if pickerLoggedIDs.count > 200 {
            pickerLoggedIDs.removeAll()
        }
        pickerLoggedIDs.insert(peripheral.identifier)
        log(.bluetooth, "Picker: \(peripheralTag(peripheral)) — \(detail)")
    }

    private func peripheralTag(_ peripheral: CBPeripheral) -> String {
        "\(peripheral.name ?? "Unnamed") [\(peripheral.identifier.uuidString.prefix(4))]"
    }

    private func startBackgroundTasks() {
        stopBackgroundTasks()

        rssiPollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3.5))
                guard !Task.isCancelled else { break }
                self?.refreshRSSI()
            }
        }

        telemetryPollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled else { break }
                self?.refreshTelemetry()
            }
        }
    }

    private func stopBackgroundTasks() {
        rssiPollingTask?.cancel()
        rssiPollingTask = nil
        telemetryPollingTask?.cancel()
        telemetryPollingTask = nil
        passiveBatteryScanTask?.cancel()
        passiveBatteryScanTask = nil
    }

    private func updateStateForCentralState(_ state: CBManagerState) {
        switch state {
        case .poweredOn:
            log(.bluetooth, "Bluetooth powered on")
            watchConnectionEvents()
            if let restored = activePeripheral, writeCharacteristic == nil {
                if restored.state == .connected {
                    handleConnected(restored)
                    return
                } else if restored.state == .disconnected {
                    centralManager.connect(restored, options: Self.connectOptions)
                }
            }
            if let connectID = pendingConnectID {
                connect(to: connectID)
            } else if !pendingAutoReconnectIDs.isEmpty {
                let ids = pendingAutoReconnectIDs
                attemptAutoReconnect(to: ids)
            } else if pendingScanRequested {
                startScanning()
            } else if currentConnectionState == .bluetoothOff || currentConnectionState == .unauthorized {
                currentConnectionState = .idle
                startScanning()
            }
        case .poweredOff:
            stopBackgroundTasks()
            stopMaintenanceLoop()
            cancelServiceDiscoveryWatchdog()
            cancelAlternates()
            activePeripheral = nil
            writeCharacteristic = nil
            currentConnectionState = .bluetoothOff
            log(.bluetooth, "Bluetooth powered off")
        case .unauthorized:
            stopBackgroundTasks()
            stopMaintenanceLoop()
            cancelServiceDiscoveryWatchdog()
            cancelAlternates()
            activePeripheral = nil
            writeCharacteristic = nil
            currentConnectionState = .unauthorized
            log(.error, "Bluetooth access unauthorized")
        case .unsupported:
            stopBackgroundTasks()
            stopMaintenanceLoop()
            cancelServiceDiscoveryWatchdog()
            currentConnectionState = .unsupported
            log(.error, "Bluetooth Low Energy unsupported on this hardware")
        case .resetting:
            stopBackgroundTasks()
            cancelServiceDiscoveryWatchdog()
            log(.bluetooth, "CoreBluetooth stack resetting")
        case .unknown:
            break
        @unknown default:
            break
        }
    }

    private func finalizeConnectionIfReady() {
        guard !hasCompletedInitialDiscovery else { return }
        hasCompletedInitialDiscovery = true
        cancelServiceDiscoveryWatchdog()

        if writeCharacteristic != nil {
            stopMaintenanceLoop()
            if centralManager.isScanning {
                centralManager.stopScan()
            }
        } else {
            // Connected Battery-only (missing A7A473E9): keep scanning & polling so the moment
            // the control-capable sibling earbud wakes up, we automatically switch onto it.
            startBLEScan()
            startMaintenanceLoop()
        }

        currentConnectionState = .connected
        startBackgroundTasks()
        refreshRSSI()

        if writeCharacteristic != nil {
            log(.bluetooth, "Samsung BLE control channel ready")
        } else {
            log(.system, "Samsung GATT pipe (A7A473E9) not found on this peripheral; battery active while continuing to watch for control earbud.")
        }

        // On models without GATT 0x180F Battery Service (e.g. Buds4 Pro), grab live battery via 0x0075 scan burst.
        if !deviceInfo.hasBatteryService && writeCharacteristic != nil {
            triggerBriefPassiveBatteryScan()
        }
    }

    // MARK: - GATT & Advertisement Handlers

    private func handleDiscoveredPeripheral(
        _ peripheral: CBPeripheral,
        manufacturerData: Data?,
        samsungServiceData: Data?,
        advertisesSamsungService: Bool,
        advertisesLEAudio: Bool,
        advertisedLocalName: String?,
        isConnectable: Bool,
        rssi: Int
    ) {
        let localName = (advertisedLocalName?.isEmpty == false ? advertisedLocalName : nil) ?? peripheral.name
        let parsedAdv = SamsungAdvertisementParser.parse(
            manufacturerData: manufacturerData,
            serviceData: samsungServiceData,
            advertisedName: localName
        )

        let isSamsungBuds = (parsedAdv?.isSamsungBuds == true) || advertisesSamsungService
        let isRemembered = rememberedPeripheralIDs.contains(peripheral.identifier)
        let isKnownID = isRemembered ||
            discoveredPeripherals[peripheral.identifier] != nil ||
            activePeripheral?.identifier == peripheral.identifier

        // Diagnostic log for Samsung 0x0075 broadcasts (connectable or not) so exported logs explain everything.
        if let manufacturerData, manufacturerData.count >= 2,
           manufacturerData[0] == 0x75, manufacturerData[1] == 0x00 {
            logPickerOnce(
                peripheral,
                "Samsung 0x0075 broadcast, connectable=\(isConnectable), rssi=\(rssi), data=\(manufacturerData.prefix(20).hexDescription)"
            )
        }

        // Always harvest live battery/model/color from Samsung 0x0075 advertisements — even when non-connectable or connected!
        if let parsedAdv, parsedAdv.isSamsungBuds {
            if let detectedModel = parsedAdv.detectedModel {
                latestBroadcastModel = detectedModel
            }
            if let colorName = parsedAdv.colorName {
                latestBroadcastColor = colorName
            }
            if parsedAdv.hasBatteryReadings {
                let updated = mergeBroadcastBattery(parsedAdv: parsedAdv, into: latestBroadcastBattery)
                latestBroadcastBattery = updated
                if !currentConnectionState.isConnected || batteryState.source != .gattBatteryService {
                    batteryState = updated
                    emit(.batteryUpdated(updated))
                }
            }
        }

        // Non-connectable Samsung 0x0075 beacon (rotating random address):
        // NEVER connect to it; instead check system-paired peripherals right away!
        if !isConnectable {
            guard isSamsungBuds else { return }

            if !currentConnectionState.isConnected {
                inspectSystemConnectedPeripherals(allowAutoConnectNow: allowAutoConnect && activePeripheral == nil)

                if bestConnectableSamsungDevice() == nil {
                    let validRSSI = (rssi < 0 && rssi > -127) ? rssi : -62
                    let resolvedModel = parsedAdv?.detectedModel ?? latestBroadcastModel ?? .buds2Pro
                    let resolvedName = localName ?? resolvedModel.displayName
                    let isNew = discoveredDevices[peripheral.identifier] == nil
                    let preview = DiscoveredBudsDevice(
                        id: peripheral.identifier,
                        name: resolvedName,
                        model: resolvedModel,
                        rssi: validRSSI,
                        colorName: parsedAdv?.colorName ?? latestBroadcastColor,
                        advertisedBattery: latestBroadcastBattery,
                        isCaseLidOpen: parsedAdv?.isLidOpenPopupInvited ?? true,
                        isSystemConnected: false,
                        isConnectable: false,
                        isConfirmedSamsung: true,
                        lastSeen: Date()
                    )
                    discoveredDevices[peripheral.identifier] = preview
                    if isNew || shouldEmitUpdate(for: peripheral.identifier) {
                        emit(.discoveredDeviceUpdated(preview))
                    }
                    if currentConnectionState == .scanning {
                        currentConnectionState = .discovered
                    }
                }
            }
            return
        }

        // Sibling LE Audio earbud discovery: if a connectable peripheral advertises A7A473E9 service data
        // with the same name as our active pair, remember its UUID too!
        if samsungServiceData != nil,
           let localName, !localName.isEmpty,
           localName == deviceInfo.name,
           !rememberedPeripheralIDs.contains(peripheral.identifier) {
            log(.bluetooth, "Learned sibling earbud identity \(peripheralTag(peripheral))")
            rememberIdentity(peripheral.identifier)
            watchConnectionEvents()
        }

        // If we are currently stuck on a Battery-only handle (missing A7A473E9) and a connectable peripheral
        // advertising Samsung's A7A473E9 control service appears, immediately switch onto it!
        if currentConnectionState.isConnected,
           writeCharacteristic == nil,
           advertisesSamsungService,
           peripheral.identifier != activePeripheral?.identifier,
           !nonControlPipeIDs.contains(peripheral.identifier) {
            log(.bluetooth, "Detected connectable A7A473E9 bud \(peripheralTag(peripheral)) while battery-only — switching now")
            discoveredPeripherals[peripheral.identifier] = peripheral
            initiateConnect(to: peripheral, isAutoReconnect: false)
            return
        }

        // Surface ALL connectable named BLE peripherals (plus Samsung / LE Audio / Swift Pair / remembered),
        // sorting confirmed Samsung earbuds at the very top so renamed buds are ALWAYS visible!
        let hasName = localName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        let hasAudioHint = (parsedAdv?.hasSwiftPairHint == true) || advertisesLEAudio
        guard isSamsungBuds || isKnownID || hasAudioHint || (includeAllNearbyDevices && hasName) else {
            return
        }

        discoveredPeripherals[peripheral.identifier] = peripheral
        let validRSSI = (rssi < 0 && rssi > -127) ? rssi : (discoveredDevices[peripheral.identifier]?.rssi ?? -65)
        let resolvedModel = parsedAdv?.detectedModel
            ?? discoveredDevices[peripheral.identifier]?.model
            ?? (localName.flatMap { GalaxyBudsModel.identify(advertisedName: $0) })
            ?? (isSamsungBuds ? latestBroadcastModel : nil)
            ?? .buds2Pro
        let resolvedName = (localName?.isEmpty == false ? localName! : nil)
            ?? discoveredDevices[peripheral.identifier]?.name
            ?? (isSamsungBuds ? resolvedModel.displayName : "BLE Device [\(peripheral.identifier.uuidString.prefix(4))]")

        var advBattery = discoveredDevices[peripheral.identifier]?.advertisedBattery
        if let parsedAdv, parsedAdv.hasBatteryReadings {
            advBattery = mergeBroadcastBattery(parsedAdv: parsedAdv, into: advBattery)
        } else if isSamsungBuds, advBattery == nil {
            advBattery = latestBroadcastBattery
        }

        if isSamsungBuds {
            pruneBroadcastOnlyPlaceholders()
        }

        let isNewDiscovery = discoveredDevices[peripheral.identifier] == nil
        let resolvedColor = parsedAdv?.colorName
            ?? discoveredDevices[peripheral.identifier]?.colorName
            ?? (isSamsungBuds ? latestBroadcastColor : nil)
        let confirmedSamsung = isSamsungBuds || isRemembered
        let device = DiscoveredBudsDevice(
            id: peripheral.identifier,
            name: resolvedName,
            model: resolvedModel,
            rssi: validRSSI,
            colorName: resolvedColor,
            advertisedBattery: advBattery,
            isCaseLidOpen: (parsedAdv?.isLidOpenPopupInvited ?? false) || (discoveredDevices[peripheral.identifier]?.isCaseLidOpen ?? false),
            isSystemConnected: discoveredDevices[peripheral.identifier]?.isSystemConnected ?? false,
            isConnectable: true,
            isConfirmedSamsung: confirmedSamsung,
            lastSeen: Date()
        )
        discoveredDevices[peripheral.identifier] = device

        if isNewDiscovery || shouldEmitUpdate(for: peripheral.identifier) {
            emit(.discoveredDeviceUpdated(device))
        }

        if isNewDiscovery {
            logPickerOnce(peripheral, "connectable, rssi=\(validRSSI), samsung=\(confirmedSamsung), leAudio=\(advertisesLEAudio)")
        }

        if currentConnectionState == .scanning {
            currentConnectionState = .discovered
        }

        // If a remembered earbud advertises connectably while we aren't connected yet, connect immediately!
        if allowAutoConnect, isRemembered, activePeripheral == nil {
            initiateConnect(to: peripheral, isAutoReconnect: true)
        }
    }

    private func mergeBroadcastBattery(parsedAdv: ParsedBudsAdvertisement, into existing: BudsBatteryState?) -> BudsBatteryState {
        var updated = existing ?? BudsBatteryState()
        let now = Date()
        if let left = parsedAdv.leftBattery {
            let state = chargingTracker.resolvedChargingState(componentKey: "adv.left", newLevel: left, explicitState: nil)
            updated.left = BatteryComponent(percentage: left, chargingState: state, placement: updated.left.placement, lastUpdated: now)
        }
        if let right = parsedAdv.rightBattery {
            let state = chargingTracker.resolvedChargingState(componentKey: "adv.right", newLevel: right, explicitState: nil)
            updated.right = BatteryComponent(percentage: right, chargingState: state, placement: updated.right.placement, lastUpdated: now)
        }
        if let caseLevel = parsedAdv.caseBattery {
            let state = chargingTracker.resolvedChargingState(componentKey: "adv.case", newLevel: caseLevel, explicitState: nil)
            updated.chargingCase = BatteryComponent(percentage: caseLevel, chargingState: state, placement: .inOpenCase, lastUpdated: now)
        }
        updated.source = .advertisement
        return updated
    }

    private func handleServicesDiscovered(_ peripheral: CBPeripheral, error: Error?) {
        guard peripheral.identifier == activePeripheral?.identifier else { return }

        if let error {
            log(.error, "Service discovery error: \(error.localizedDescription)")
            cancelServiceDiscoveryWatchdog()
            currentConnectionState = .failed("Failed to discover GATT services: \(error.localizedDescription)")
            return
        }

        let services = peripheral.services ?? []
        let hasSamsungPipe = services.contains { $0.uuid == GalaxyBudsUUIDs.samsungControlService }

        // If targeted discovery found no Samsung control pipe, run ONE full discovery (`nil`) so diagnostics
        // reveal every GATT service exposed by this earbud model/firmware.
        if !hasSamsungPipe && !didFallbackDiscoverAllServices {
            didFallbackDiscoverAllServices = true
            log(.bluetooth, "A7A473E9 not in targeted set (\(services.count) found); querying all GATT services…")
            peripheral.discoverServices(nil)
            return
        }

        deviceInfo.discoveredServiceUUIDs = services.map { $0.uuid.uuidString }
        deviceInfo.hasBatteryService = services.contains { $0.uuid == GalaxyBudsUUIDs.batteryService }
        deviceInfo.hasDeviceInfoService = services.contains { $0.uuid == GalaxyBudsUUIDs.deviceInformationService }
        deviceInfo.hasVolumeService = services.contains { $0.uuid == GalaxyBudsUUIDs.volumeControlService }
        emit(.deviceInfoUpdated(deviceInfo))

        log(.bluetooth, "Discovered \(services.count) GATT service(s): \(deviceInfo.discoveredServiceUUIDs.joined(separator: ", "))")

        let hasKnownServices = services.contains {
            $0.uuid == GalaxyBudsUUIDs.samsungControlService ||
            $0.uuid == GalaxyBudsUUIDs.batteryService ||
            $0.uuid == GalaxyBudsUUIDs.deviceInformationService
        }

        if !hasKnownServices {
            finalizeConnectionIfReady()
            return
        }

        let orderedFallbackSlots: [BatterySlot] = [.left, .right, .chargingCase]
        var batteryServiceIndex = 0

        for service in services {
            if service.uuid == GalaxyBudsUUIDs.samsungControlService {
                peripheral.discoverCharacteristics(nil, for: service)
            } else if service.uuid == GalaxyBudsUUIDs.batteryService {
                let fallbackSlot = orderedFallbackSlots[min(batteryServiceIndex, orderedFallbackSlots.count - 1)]
                batteryServiceSlots[ObjectIdentifier(service)] = fallbackSlot
                batteryServiceIndex += 1
                peripheral.discoverCharacteristics(
                    [GalaxyBudsUUIDs.batteryLevelCharacteristic, GalaxyBudsUUIDs.batteryLevelStatusCharacteristic],
                    for: service
                )
            } else if service.uuid == GalaxyBudsUUIDs.deviceInformationService {
                peripheral.discoverCharacteristics(
                    [
                        GalaxyBudsUUIDs.modelNumberCharacteristic,
                        GalaxyBudsUUIDs.serialNumberCharacteristic,
                        GalaxyBudsUUIDs.firmwareRevisionCharacteristic,
                        GalaxyBudsUUIDs.hardwareRevisionCharacteristic,
                        GalaxyBudsUUIDs.softwareRevisionCharacteristic,
                        GalaxyBudsUUIDs.manufacturerNameCharacteristic
                    ],
                    for: service
                )
            }
        }

        if !hasSamsungPipe {
            nonControlPipeIDs.insert(peripheral.identifier)
            // Check if another system-connected or discovered sibling bud (e.g. Right vs Left) exposes A7A473E9!
            if let controlSibling = findBetterControlPipeSibling(excluding: peripheral.identifier) {
                log(.bluetooth, "Current peripheral lacks A7A473E9; switching to sibling bud \(peripheralTag(controlSibling))")
                nonControlPipeIDs.remove(controlSibling.identifier)
                initiateConnect(to: controlSibling, isAutoReconnect: false)
                return
            }
            finalizeConnectionIfReady()
        }
    }

    private func handleCharacteristicsDiscovered(_ peripheral: CBPeripheral, service: CBService, error: Error?) {
        guard peripheral.identifier == activePeripheral?.identifier else { return }

        if let error {
            log(.error, "Characteristic discovery failed for \(service.uuid.uuidString): \(error.localizedDescription)")
            if service.uuid == GalaxyBudsUUIDs.samsungControlService {
                finalizeConnectionIfReady()
            }
            return
        }

        let characteristics = service.characteristics ?? []

        if service.uuid == GalaxyBudsUUIDs.samsungControlService {
            let uuidList = characteristics.map {
                "\($0.uuid.uuidString)[props=0x\(String(format: "%02X", $0.properties.rawValue))]"
            }.joined(separator: ", ")
            log(.bluetooth, "A7A473E9 characteristics: \(uuidList)")

            writeCharacteristic = characteristics.first { $0.uuid == GalaxyBudsUUIDs.samsungWriteCharacteristic }
                ?? characteristics.first { $0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse) }

            if let writeChar = writeCharacteristic {
                nonControlPipeIDs.remove(peripheral.identifier)
                deviceInfo.hasSamsungControlPipe = true
                let writeType = resolvedWriteType(for: writeChar)
                deviceInfo.maxWriteLength = peripheral.maximumWriteValueLength(for: writeType)
                emit(.deviceInfoUpdated(deviceInfo))
                log(.bluetooth, "Samsung BLE write pipe ready (\(writeChar.uuid.uuidString), \(writeType == .withoutResponse ? "noRsp" : "withRsp"), MTU \(deviceInfo.maxWriteLength) B)")
            }

            finalizeConnectionIfReady()
        } else if service.uuid == GalaxyBudsUUIDs.batteryService {
            for characteristic in characteristics {
                if characteristic.uuid == GalaxyBudsUUIDs.batteryLevelCharacteristic {
                    batteryLevelCharacteristics.append(characteristic)
                    peripheral.discoverDescriptors(for: characteristic)
                    if characteristic.properties.contains(.notify) {
                        peripheral.setNotifyValue(true, for: characteristic)
                    }
                    peripheral.readValue(for: characteristic)
                } else if characteristic.uuid == GalaxyBudsUUIDs.batteryLevelStatusCharacteristic {
                    batteryStatusCharacteristics.append(characteristic)
                    if characteristic.properties.contains(.notify) {
                        peripheral.setNotifyValue(true, for: characteristic)
                    }
                    peripheral.readValue(for: characteristic)
                }
            }
        } else if service.uuid == GalaxyBudsUUIDs.deviceInformationService {
            for characteristic in characteristics {
                peripheral.readValue(for: characteristic)
            }
        }
    }

    private func handleDescriptorsDiscovered(_ peripheral: CBPeripheral, characteristic: CBCharacteristic, error: Error?) {
        guard peripheral.identifier == activePeripheral?.identifier else { return }
        guard error == nil, let descriptors = characteristic.descriptors else { return }
        for descriptor in descriptors where descriptor.uuid == GalaxyBudsUUIDs.presentationFormatDescriptor {
            peripheral.readValue(for: descriptor)
        }
    }

    private func handleDescriptorValueUpdated(_ peripheral: CBPeripheral, descriptor: CBDescriptor, error: Error?) {
        guard peripheral.identifier == activePeripheral?.identifier else { return }
        guard error == nil,
              descriptor.uuid == GalaxyBudsUUIDs.presentationFormatDescriptor,
              let characteristic = descriptor.characteristic,
              let service = characteristic.service,
              let data = descriptor.value as? Data,
              data.count >= 7 else { return }

        let bytes = [UInt8](data)
        let descriptionCode = UInt16(bytes[5]) | (UInt16(bytes[6]) << 8)
        guard let location = GalaxyBudsUUIDs.BatteryLocationCode(rawValue: descriptionCode) else { return }

        let slot: BatterySlot
        switch location {
        case .left:
            slot = .left
        case .right:
            slot = .right
        case .chargingCase:
            slot = .chargingCase
        }

        batteryServiceSlots[ObjectIdentifier(service)] = slot
        log(.battery, "Mapped Battery Service instance to \(slot) (descriptor 0x\(String(format: "%04X", descriptionCode)))")

        if let value = characteristic.value, let rawLevel = value.first, rawLevel <= 100 {
            applyGATTBatteryLevel(Int(rawLevel), to: slot)
        }
    }

    private func handleCharacteristicValueUpdated(_ peripheral: CBPeripheral, characteristic: CBCharacteristic, error: Error?) {
        guard peripheral.identifier == activePeripheral?.identifier else { return }
        if let error {
            log(.error, "Read/notify error on \(characteristic.uuid.uuidString): \(error.localizedDescription)")
            return
        }
        guard let data = characteristic.value, !data.isEmpty else { return }

        if characteristic.uuid == GalaxyBudsUUIDs.samsungNotifyCharacteristic {
            handleSamsungNotifyBytes(data)
            return
        }

        if characteristic.uuid == GalaxyBudsUUIDs.batteryLevelCharacteristic,
           let service = characteristic.service,
           let slot = batteryServiceSlots[ObjectIdentifier(service)],
           let rawLevel = data.first,
           rawLevel <= 100 {
            applyGATTBatteryLevel(Int(rawLevel), to: slot)
            return
        }

        if characteristic.uuid == GalaxyBudsUUIDs.batteryLevelStatusCharacteristic,
           let service = characteristic.service,
           let slot = batteryServiceSlots[ObjectIdentifier(service)] {
            applyGATTBatteryStatus(data, to: slot)
            return
        }

        handleDeviceInformationRead(characteristic: characteristic, data: data)
    }

    private func applyGATTBatteryLevel(_ level: Int, to slot: BatterySlot) {
        let now = Date()
        let key: String
        switch slot {
        case .left:
            key = "gatt.left"
            let state = chargingTracker.resolvedChargingState(componentKey: key, newLevel: level, explicitState: nil)
            batteryState.left = BatteryComponent(
                percentage: level,
                chargingState: state,
                placement: batteryState.left.placement,
                lastUpdated: now
            )
        case .right:
            key = "gatt.right"
            let state = chargingTracker.resolvedChargingState(componentKey: key, newLevel: level, explicitState: nil)
            batteryState.right = BatteryComponent(
                percentage: level,
                chargingState: state,
                placement: batteryState.right.placement,
                lastUpdated: now
            )
        case .chargingCase:
            key = "gatt.case"
            let state = chargingTracker.resolvedChargingState(componentKey: key, newLevel: level, explicitState: nil)
            batteryState.chargingCase = BatteryComponent(
                percentage: level,
                chargingState: state,
                placement: batteryState.chargingCase.placement,
                lastUpdated: now
            )
        }
        batteryState.source = .gattBatteryService
        emit(.batteryUpdated(batteryState))
        log(.battery, "GATT Battery (\(slot)): \(level)%")
    }

    private func applyGATTBatteryStatus(_ data: Data, to slot: BatterySlot) {
        let currentLevel: Int?
        let key: String
        switch slot {
        case .left:
            currentLevel = batteryState.left.percentage
            key = "gatt.left"
        case .right:
            currentLevel = batteryState.right.percentage
            key = "gatt.right"
        case .chargingCase:
            currentLevel = batteryState.chargingCase.percentage
            key = "gatt.case"
        }

        let explicit = BatteryChargingTracker.decodeBatteryLevelStatus(data, currentLevel: currentLevel)
        let resolved = chargingTracker.resolvedChargingState(componentKey: key, newLevel: currentLevel, explicitState: explicit)

        switch slot {
        case .left:
            batteryState.left.chargingState = resolved
        case .right:
            batteryState.right.chargingState = resolved
        case .chargingCase:
            batteryState.chargingCase.chargingState = resolved
        }
        emit(.batteryUpdated(batteryState))
        log(.battery, "GATT Battery Status (\(slot)): \(resolved.label)", hex: data.hexDescription)
    }

    private func handleDeviceInformationRead(characteristic: CBCharacteristic, data: Data) {
        guard let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines)),
              !text.isEmpty else { return }

        var updated = false
        switch characteristic.uuid {
        case GalaxyBudsUUIDs.modelNumberCharacteristic:
            deviceInfo.modelNumber = text
            if let detected = GalaxyBudsModel.identify(modelNumber: text) {
                deviceInfo.model = detected
                log(.system, "DIS Model: \(text) -> \(detected.displayName)")
            } else {
                log(.system, "DIS Model: \(text)")
            }
            updated = true
        case GalaxyBudsUUIDs.firmwareRevisionCharacteristic:
            deviceInfo.firmwareVersion = text
            updated = true
            log(.system, "DIS Firmware: \(text)")
        case GalaxyBudsUUIDs.hardwareRevisionCharacteristic:
            deviceInfo.hardwareRevision = text
            updated = true
            log(.system, "DIS Hardware: \(text)")
        case GalaxyBudsUUIDs.softwareRevisionCharacteristic:
            deviceInfo.softwareRevision = text
            updated = true
            log(.system, "DIS Software: \(text)")
        case GalaxyBudsUUIDs.serialNumberCharacteristic:
            deviceInfo.serialNumber = text
            updated = true
            log(.system, "DIS Serial read")
        case GalaxyBudsUUIDs.manufacturerNameCharacteristic:
            deviceInfo.manufacturerName = text
            updated = true
        default:
            break
        }

        if updated {
            emit(.deviceInfoUpdated(deviceInfo))
        }
    }

    private func handleSamsungNotifyBytes(_ data: Data) {
        log(.rx, "Received \(data.count) bytes on notify", hex: data.hexDescription)
        let frames = frameAssembler.append(data)
        for frame in frames {
            if !deviceInfo.hasReceivedInboundProtocolFrame {
                deviceInfo.hasReceivedInboundProtocolFrame = true
                emit(.deviceInfoUpdated(deviceInfo))
            }
            if let event = Buds2ProStatusParser.parse(frame) {
                applyInboundEventSideEffects(event)
                emit(.inboundProtocolEvent(event))
            } else {
                log(.rx, "Unhandled Samsung frame msgID=0x\(String(format: "%02X", frame.messageID))")
            }
        }
    }

    private func applyInboundEventSideEffects(_ event: InboundBudsEvent) {
        let now = Date()
        switch event {
        case let .shortStatus(leftBat, rightBat, caseBat, leftPlace, rightPlace, leftChg, rightChg, caseChg):
            mergeProtocolBattery(
                leftBat: leftBat, rightBat: rightBat, caseBat: caseBat,
                leftPlace: leftPlace, rightPlace: rightPlace,
                leftChg: leftChg, rightChg: rightChg, caseChg: caseChg,
                timestamp: now
            )
        case let .extendedStatus(rev, leftBat, rightBat, caseBat, leftPlace, rightPlace, _, _, _, _, _, _, _, _, _, leftChg, rightChg, caseChg, detectedModel, colorName):
            deviceInfo.statusRevision = rev
            if let detectedModel {
                deviceInfo.model = detectedModel
                deviceInfo.modelNumber = detectedModel.modelNumber
            }
            if let colorName { deviceInfo.colorName = colorName }
            emit(.deviceInfoUpdated(deviceInfo))
            mergeProtocolBattery(
                leftBat: leftBat, rightBat: rightBat, caseBat: caseBat,
                leftPlace: leftPlace, rightPlace: rightPlace,
                leftChg: leftChg, rightChg: rightChg, caseChg: caseChg,
                timestamp: now
            )
        case let .versionInfo(leftFW, _):
            deviceInfo.firmwareVersion = leftFW
            emit(.deviceInfoUpdated(deviceInfo))
        default:
            break
        }
    }

    private func mergeProtocolBattery(
        leftBat: Int?,
        rightBat: Int?,
        caseBat: Int?,
        leftPlace: EarbudPlacement,
        rightPlace: EarbudPlacement,
        leftChg: ChargingState?,
        rightChg: ChargingState?,
        caseChg: ChargingState?,
        timestamp: Date
    ) {
        if let leftBat {
            let chg = chargingTracker.resolvedChargingState(componentKey: "proto.left", newLevel: leftBat, explicitState: leftChg)
            batteryState.left = BatteryComponent(percentage: leftBat, chargingState: chg, placement: leftPlace, lastUpdated: timestamp)
        }
        if let rightBat {
            let chg = chargingTracker.resolvedChargingState(componentKey: "proto.right", newLevel: rightBat, explicitState: rightChg)
            batteryState.right = BatteryComponent(percentage: rightBat, chargingState: chg, placement: rightPlace, lastUpdated: timestamp)
        }
        if let caseBat {
            let chg = chargingTracker.resolvedChargingState(componentKey: "proto.case", newLevel: caseBat, explicitState: caseChg)
            batteryState.chargingCase = BatteryComponent(percentage: caseBat, chargingState: chg, placement: .inOpenCase, lastUpdated: timestamp)
        }
        batteryState.source = .samsungProtocol
        emit(.batteryUpdated(batteryState))
    }

    // MARK: - Emission & Logging

    private func emit(_ event: BluetoothServiceEvent) {
        eventContinuation.yield(event)
    }

    private func log(_ category: LogCategory, _ message: String, hex: String? = nil) {
        logger.debug("[\(category.rawValue, privacy: .public)] \(message, privacy: .public)")
        emit(.logEmitted(DeviceLogEntry(category: category, message: message, hexPayload: hex)))
    }
}

// MARK: - CBCentralManagerDelegate

extension CoreBluetoothService: CBCentralManagerDelegate {
    public nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated {
            updateStateForCentralState(central.state)
        }
    }

    #if os(iOS)
    public nonisolated func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let restoredID = ((dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral])?.first)?.identifier
        MainActor.assumeIsolated {
            guard let restoredID,
                  let peripheral = centralManager.retrievePeripherals(withIdentifiers: [restoredID]).first else { return }
            discoveredPeripherals[peripheral.identifier] = peripheral
            activePeripheral = peripheral
            peripheral.delegate = self
            log(.bluetooth, "Restored CoreBluetooth state for \(peripheralTag(peripheral)) (connected=\(peripheral.state == .connected))")
            if peripheral.state == .connected {
                prepareSessionState(for: peripheral)
                handleConnected(peripheral)
            }
        }
    }

    public nonisolated func centralManager(
        _ central: CBCentralManager,
        connectionEventDidOccur event: CBConnectionEvent,
        for peripheral: CBPeripheral
    ) {
        let isPeerConnected = (event == .peerConnected)
        MainActor.assumeIsolated {
            guard isPeerConnected else { return }
            log(.bluetooth, "iOS peerConnected event for \(peripheralTag(peripheral))")
            guard allowAutoConnect else { return }
            discoveredPeripherals[peripheral.identifier] = peripheral
            if activePeripheral == nil {
                initiateConnect(to: peripheral, isAutoReconnect: true)
            } else {
                tryAttachAlternateIfWaiting(peripheral)
            }
        }
    }
    #endif

    public nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let manufacturerData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
        let serviceDataMap = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data]
        let samsungServiceData = serviceDataMap?[GalaxyBudsUUIDs.samsungControlService]
        let primaryServices = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let overflowServices = advertisementData[CBAdvertisementDataOverflowServiceUUIDsKey] as? [CBUUID] ?? []
        let allServices = primaryServices + overflowServices
        let advertisesSamsungService = allServices.contains(GalaxyBudsUUIDs.samsungControlService) || samsungServiceData != nil
        let advertisesLEAudio = !GalaxyBudsUUIDs.leAudioServices.isDisjoint(with: allServices)
        let advertisedLocalName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let isConnectable = (advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? false
        let rssiValue = RSSI.intValue
        MainActor.assumeIsolated {
            handleDiscoveredPeripheral(
                peripheral,
                manufacturerData: manufacturerData,
                samsungServiceData: samsungServiceData,
                advertisesSamsungService: advertisesSamsungService,
                advertisesLEAudio: advertisesLEAudio,
                advertisedLocalName: advertisedLocalName,
                isConnectable: isConnectable,
                rssi: rssiValue
            )
        }
    }

    public nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            handleConnected(peripheral)
        }
    }

    public nonisolated func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        MainActor.assumeIsolated {
            guard peripheral.identifier == activePeripheral?.identifier else { return }
            cancelServiceDiscoveryWatchdog()
            let reason = error?.localizedDescription ?? "The earbuds did not respond to the connection request."
            log(.error, "Failed to connect to \(peripheralTag(peripheral)): \(reason)")
            retryNotBefore = Date().addingTimeInterval(3)
            stopBackgroundTasks()
            activePeripheral = nil
            connectIssuedAt = nil
            currentConnectionState = .failed(reason)
            startMaintenanceLoop()
        }
    }

    public nonisolated func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        MainActor.assumeIsolated {
            guard peripheral.identifier == activePeripheral?.identifier else { return }

            stopBackgroundTasks()
            cancelServiceDiscoveryWatchdog()
            frameAssembler.reset()
            chargingTracker.reset()
            writeCharacteristic = nil

            let wasRequestedRestart = (restartAfterCancellationID == peripheral.identifier)
            if wasRequestedRestart {
                restartAfterCancellationID = nil
            }

            if let error {
                log(.bluetooth, "Disconnected \(peripheralTag(peripheral)): \(error.localizedDescription)")
            } else {
                log(.bluetooth, "Disconnected cleanly from \(peripheralTag(peripheral))")
            }

            if (wasRequestedRestart || allowAutoConnect) && centralManager.state == .poweredOn && currentConnectionState != .disconnecting {
                // Keep a pending reconnect ready right away; iOS completes it as soon as the buds wake.
                currentConnectionState = .reconnecting
                connectIssuedAt = Date()
                centralManager.connect(peripheral, options: Self.connectOptions)
                startAlternateConnections(except: peripheral.identifier)
                startBLEScan()
                startMaintenanceLoop()
            } else {
                activePeripheral = nil
                connectIssuedAt = nil
                currentConnectionState = .idle
            }
        }
    }
}

// MARK: - CBPeripheralDelegate

extension CoreBluetoothService: CBPeripheralDelegate {
    public nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            handleServicesDiscovered(peripheral, error: error)
        }
    }

    public nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        MainActor.assumeIsolated {
            handleCharacteristicsDiscovered(peripheral, service: service, error: error)
        }
    }

    public nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverDescriptorsFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        MainActor.assumeIsolated {
            handleDescriptorsDiscovered(peripheral, characteristic: characteristic, error: error)
        }
    }

    public nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor descriptor: CBDescriptor,
        error: Error?
    ) {
        MainActor.assumeIsolated {
            handleDescriptorValueUpdated(peripheral, descriptor: descriptor, error: error)
        }
    }

    public nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        MainActor.assumeIsolated {
            handleCharacteristicValueUpdated(peripheral, characteristic: characteristic, error: error)
        }
    }

    public nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        MainActor.assumeIsolated {
            guard peripheral.identifier == activePeripheral?.identifier else { return }
            if let error {
                log(.error, "Notification subscription failed for \(characteristic.uuid.uuidString): \(error.localizedDescription)")
            } else {
                log(.bluetooth, "Notifications \(characteristic.isNotifying ? "active" : "stopped") on \(characteristic.uuid.uuidString)")
            }
        }
    }

    public nonisolated func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        let value = RSSI.intValue
        MainActor.assumeIsolated {
            guard peripheral.identifier == activePeripheral?.identifier else { return }
            guard error == nil, value < 0, value > -127 else { return }
            emit(.rssiUpdated(value))
        }
    }

    public nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        MainActor.assumeIsolated {
            guard peripheral.identifier == activePeripheral?.identifier else { return }
            guard characteristic.uuid == writeCharacteristic?.uuid ||
                  characteristic.uuid == GalaxyBudsUUIDs.samsungWriteCharacteristic else {
                if let error {
                    log(.error, "GATT write error on \(characteristic.uuid.uuidString): \(error.localizedDescription)")
                }
                return
            }

            let pendingDesc = lastPendingWriteDescription ?? "Command"
            if let error {
                log(.error, "ATT write error on \(characteristic.uuid.uuidString): \(error.localizedDescription)")
                // Automatic firmware compatibility recovery: if `.withResponse` was rejected and
                // `.writeWithoutResponse` is supported, immediately latch `.withoutResponse` and resend!
                if bleWriteMode == .automatic,
                   !autoFallbackToWithoutResponse,
                   characteristic.properties.contains(.writeWithoutResponse),
                   let retryFrame = lastPendingWriteFrame {
                    autoFallbackToWithoutResponse = true
                    log(.bluetooth, "Auto-switching BLE writes to writeWithoutResponse and retrying \(pendingDesc)")
                    writeChunks(retryFrame, to: characteristic, on: peripheral, type: .withoutResponse)
                    log(.tx, "\(pendingDesc) (retry noRsp)", hex: retryFrame.hexDescription)
                    emit(.writeStatusUpdated(succeeded: true, detail: "Sent via No-Ack fallback (\(pendingDesc))"))
                    lastPendingWriteFrame = nil
                    return
                }
                emit(.writeStatusUpdated(succeeded: false, detail: "ATT error: \(error.localizedDescription)"))
            } else {
                lastPendingWriteFrame = nil
                emit(.writeStatusUpdated(succeeded: true, detail: "Confirmed: \(pendingDesc)"))
            }
        }
    }
}
