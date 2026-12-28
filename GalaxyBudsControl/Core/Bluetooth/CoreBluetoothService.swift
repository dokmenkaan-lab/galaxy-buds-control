//
//  CoreBluetoothService.swift
//  GalaxyBudsControl
//
//  Production CoreBluetooth BLE central service communicating directly with
//  Samsung Galaxy Buds Pro, Buds2, Buds2 Pro, Buds FE, Buds3, Buds3 Pro,
//  Buds3 FE, Buds4, and Buds4 Pro using exclusively public Apple APIs.
//

@preconcurrency import CoreBluetooth
import Foundation
import OSLog

/// Concrete `CoreBluetooth` implementation of `BudsBluetoothServiceProtocol`.
///
/// Key iOS hardware reliability safeguards:
/// - Separates non-connectable Samsung `0x0075` battery/model beacons from connectable GATT
///   peripherals so `centralManager.connect()` never hangs on a non-connectable RPA beacon.
/// - Polls `retrieveConnectedPeripherals` for `A7A473E9` (unconditionally, even for renamed
///   or unnamed earbuds) and LE Audio services (`1846`, `1844`, `184E`, `184F`, `1850`, `184D`)
///   every 2 seconds while disconnected so paired buds are detected the moment the lid opens.
/// - Enforces a 12-second connection timeout and 10-second GATT discovery watchdog so the UI
///   never stalls on `"Connecting…"`.
/// - Supports dual-identity LE Audio earbuds (Left and Right separate peripheral UUIDs).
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

    public var includeAllNearbyDevices: Bool = false {
        didSet {
            guard includeAllNearbyDevices != oldValue else { return }
            log(.bluetooth, includeAllNearbyDevices ? "Enabled all nearby BLE devices mode" : "Filtered scan to Galaxy Buds only")
            if centralManager.state == .poweredOn, !currentConnectionState.isConnected {
                inspectSystemConnectedPeripherals()
                restartBLEScan()
            }
        }
    }

    // MARK: - CoreBluetooth Objects

    private var centralManager: CBCentralManager!
    private var activePeripheral: CBPeripheral?
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
    private var discoveredDevices: [UUID: DiscoveredBudsDevice] = [:]
    private var rememberedPeripheralIDs: [UUID] = []

    // Samsung GATT Pipe
    private var writeCharacteristic: CBCharacteristic?
    private var notifyCharacteristic: CBCharacteristic?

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

    // Intent & Background Tasks
    private var pendingScanRequested = false
    private var pendingAutoReconnectIDs: [UUID] = []
    private var pendingConnectID: UUID?
    private var hasCompletedInitialDiscovery = false
    private var rssiPollingTask: Task<Void, Never>?
    private var telemetryPollingTask: Task<Void, Never>?
    private var systemRetrievalPollingTask: Task<Void, Never>?
    private var connectionTimeoutTask: Task<Void, Never>?
    private var serviceDiscoveryTimeoutTask: Task<Void, Never>?
    private var passiveBatteryScanTask: Task<Void, Never>?

    private let logger = Logger(subsystem: "com.galaxybudscontrol.app", category: "CoreBluetooth")
    private static let restoreIdentifier = "com.galaxybudscontrol.central.manager"
    private static let connectTimeoutSeconds: UInt64 = 12
    private static let serviceDiscoveryTimeoutSeconds: UInt64 = 10

    // MARK: - Initialization

    public override init() {
        let (stream, continuation) = AsyncStream<BluetoothServiceEvent>.makeStream(
            bufferingPolicy: .bufferingNewest(256)
        )
        self.events = stream
        self.eventContinuation = continuation
        super.init()

        let options: [String: Any] = [
            CBCentralManagerOptionShowPowerAlertKey: true,
            CBCentralManagerOptionRestoreIdentifierKey: Self.restoreIdentifier
        ]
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
        log(.bluetooth, "Starting BLE scan & system-paired check for Galaxy Buds")

        inspectSystemConnectedPeripherals()

        if !currentConnectionState.isConnected && currentConnectionState != .connecting && currentConnectionState != .reconnecting {
            currentConnectionState = discoveredDevices.isEmpty ? .scanning : .discovered
        }

        restartBLEScan()
        startSystemRetrievalPolling()
    }

    public func stopScanning() {
        pendingScanRequested = false
        stopSystemRetrievalPolling()
        if centralManager.isScanning {
            centralManager.stopScan()
            log(.bluetooth, "Stopped BLE scan")
        }
        if currentConnectionState == .scanning {
            currentConnectionState = discoveredDevices.isEmpty ? .idle : .discovered
        }
    }

    public func connect(to peripheralID: UUID) {
        guard centralManager.state == .poweredOn else {
            pendingConnectID = peripheralID
            updateStateForCentralState(centralManager.state)
            return
        }

        pendingConnectID = nil
        pendingAutoReconnectIDs = []

        // Guard against connecting to a non-connectable Samsung 0x0075 broadcast beacon!
        // Re-check system-connected GATT peripherals immediately — if the real bonded bud is ready, connect to it instead.
        if let entry = discoveredDevices[peripheralID], !entry.isConnectable {
            log(.bluetooth, "Selected entry is a non-connectable 0x0075 broadcast; checking paired GATT peripherals…")
            inspectSystemConnectedPeripherals()
            if let realConnectable = bestConnectableSamsungDevice() {
                log(.bluetooth, "Redirecting connection to paired GATT peripheral \(realConnectable.name)")
                connect(to: realConnectable.id)
                return
            }

            let reason = "Only a non-connectable battery broadcast was detected. Pair your earbuds in iOS Settings → Bluetooth, open the case (or wear the right earbud), or enter Pairing Mode and tap Scan Again."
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

        if let current = activePeripheral, current.identifier != peripheral.identifier {
            centralManager.cancelPeripheralConnection(current)
        }

        prepareSessionState(for: peripheral)
        activePeripheral = peripheral
        discoveredPeripherals[peripheral.identifier] = peripheral
        currentConnectionState = .connecting

        log(.bluetooth, "Connecting to \(peripheral.name ?? deviceInfo.model.displayName) (\(peripheral.identifier.uuidString))")
        centralManager.connect(peripheral, options: [
            CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
        ])

        armConnectionTimeout(for: peripheral)
    }

    public func attemptAutoReconnect(to peripheralIDs: [UUID]) {
        rememberedPeripheralIDs = peripheralIDs
        guard centralManager.state == .poweredOn else {
            pendingAutoReconnectIDs = peripheralIDs
            return
        }

        pendingAutoReconnectIDs = []
        guard activePeripheral == nil || activePeripheral?.state == .disconnected else { return }

        // Always inspect system-connected GATT peripherals and keep scanning in parallel
        // so either earbud (left or right LE Audio identity) is caught immediately.
        inspectSystemConnectedPeripherals()
        restartBLEScan()
        startSystemRetrievalPolling()

        // 1. Prefer any currently system-connected peripheral exposing Samsung A7A473E9 or matching a known ID.
        if let systemReady = discoveredDevices.values.first(where: { $0.isSystemConnected && $0.isConnectable && $0.isConfirmedSamsung }) {
            log(.bluetooth, "Auto-connecting to system-paired \(systemReady.name)")
            connect(to: systemReady.id)
            return
        }

        // 2. Fall back to direct retrieval for remembered UUIDs (still protected by 12s timeout).
        if !peripheralIDs.isEmpty,
           let retrieved = centralManager.retrievePeripherals(withIdentifiers: peripheralIDs).first {
            discoveredPeripherals[retrieved.identifier] = retrieved
            prepareSessionState(for: retrieved)
            activePeripheral = retrieved
            currentConnectionState = .reconnecting
            log(.bluetooth, "Auto-reconnecting to remembered peripheral \(retrieved.name ?? retrieved.identifier.uuidString)")
            centralManager.connect(retrieved, options: [
                CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
            ])
            armConnectionTimeout(for: retrieved)
        } else {
            log(.bluetooth, "No paired Galaxy Buds currently awake; scanning nearby BLE")
            currentConnectionState = discoveredDevices.isEmpty ? .scanning : .discovered
        }
    }

    public func disconnect() {
        stopBackgroundTasks()
        cancelConnectionWatchdogs()
        pendingAutoReconnectIDs = []
        pendingConnectID = nil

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

        // Samsung BES BLE GATT pipe executes settings reliably with `.withoutResponse`;
        // writing with response on some opcodes can drop the LE link.
        let writeType: CBCharacteristicWriteType = writeChar.properties.contains(.writeWithoutResponse)
            ? .withoutResponse
            : .withResponse

        let maxChunkSize = max(peripheral.maximumWriteValueLength(for: writeType), 20)
        var offset = 0
        while offset < frame.count {
            let end = min(offset + maxChunkSize, frame.count)
            let chunk = frame.subdata(in: offset..<end)
            peripheral.writeValue(chunk, for: writeChar, type: writeType)
            offset = end
        }

        log(.tx, description, hex: frame.hexDescription)
    }

    // MARK: - Private Scan, Retrieval & Timeout Helpers

    private func restartBLEScan() {
        guard centralManager.state == .poweredOn else { return }
        // Scan without service filter so both connectable LE Audio/Samsung peripherals
        // and non-connectable 0x0075 battery/model advertisements are captured.
        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
    }

    private func startSystemRetrievalPolling() {
        stopSystemRetrievalPolling()
        systemRetrievalPollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, let self else { break }
                if self.currentConnectionState.isConnected {
                    break
                }
                self.inspectSystemConnectedPeripherals()
            }
        }
    }

    private func stopSystemRetrievalPolling() {
        systemRetrievalPollingTask?.cancel()
        systemRetrievalPollingTask = nil
    }

    private func armConnectionTimeout(for peripheral: CBPeripheral) {
        connectionTimeoutTask?.cancel()
        let targetID = peripheral.identifier
        connectionTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.connectTimeoutSeconds))
            guard !Task.isCancelled, let self else { return }
            guard self.activePeripheral?.identifier == targetID,
                  self.currentConnectionState == .connecting || self.currentConnectionState == .reconnecting else {
                return
            }

            self.log(.error, "Connection timed out after \(Self.connectTimeoutSeconds)s for \(peripheral.name ?? targetID.uuidString)")
            self.centralManager.cancelPeripheralConnection(peripheral)
            self.activePeripheral = nil
            self.currentConnectionState = .failed(
                "Connection timed out. Make sure your Galaxy Buds are paired in iOS Settings → Bluetooth, the case is open (or right earbud is out), or enable Pairing Mode."
            )
            self.inspectSystemConnectedPeripherals()
            self.restartBLEScan()
            self.startSystemRetrievalPolling()
        }
    }

    private func armServiceDiscoveryWatchdog(for peripheral: CBPeripheral) {
        serviceDiscoveryTimeoutTask?.cancel()
        let targetID = peripheral.identifier
        serviceDiscoveryTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.serviceDiscoveryTimeoutSeconds))
            guard !Task.isCancelled, let self else { return }
            guard self.activePeripheral?.identifier == targetID,
                  !self.hasCompletedInitialDiscovery else { return }
            self.log(.bluetooth, "Service discovery watchdog elapsed; finalizing BLE session")
            self.finalizeConnectionIfReady()
        }
    }

    private func cancelConnectionWatchdogs() {
        connectionTimeoutTask?.cancel()
        connectionTimeoutTask = nil
        serviceDiscoveryTimeoutTask?.cancel()
        serviceDiscoveryTimeoutTask = nil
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

    private func bestConnectableSamsungDevice() -> DiscoveredBudsDevice? {
        discoveredDevices.values
            .filter { $0.isConnectable && $0.isConfirmedSamsung }
            .sorted { lhs, rhs in
                if lhs.isSystemConnected != rhs.isSystemConnected {
                    return lhs.isSystemConnected
                }
                return lhs.rssi > rhs.rssi
            }
            .first
    }

    // MARK: - Private Session Management

    private func prepareSessionState(for peripheral: CBPeripheral) {
        stopBackgroundTasks()
        writeCharacteristic = nil
        notifyCharacteristic = nil
        batteryServiceSlots.removeAll()
        batteryLevelCharacteristics.removeAll()
        batteryStatusCharacteristics.removeAll()
        chargingTracker.reset()
        frameAssembler.reset()
        hasCompletedInitialDiscovery = false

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

    private func inspectSystemConnectedPeripherals() {
        guard centralManager.state == .poweredOn else { return }

        // 1. Unconditional match: ANY system-connected peripheral exposing Samsung A7A473E9
        //    is guaranteed to be Galaxy Buds — even if renamed or peripheral.name is nil!
        let samsungConnected = centralManager.retrieveConnectedPeripherals(
            withServices: GalaxyBudsUUIDs.samsungPrimaryRetrievalServices
        )
        var seenIDs = Set<UUID>()
        for peripheral in samsungConnected {
            seenIDs.insert(peripheral.identifier)
            registerSystemConnectedPeripheral(peripheral, guaranteedSamsung: true)
        }

        // 2. Secondary match: LE Audio (CSIS/VCS/ASCS/BASS/PACS/MICS) + Battery + DIS peripherals.
        let secondaryConnected = centralManager.retrieveConnectedPeripherals(
            withServices: GalaxyBudsUUIDs.secondaryRetrievalServices
        )
        for peripheral in secondaryConnected where !seenIDs.contains(peripheral.identifier) {
            let name = peripheral.name ?? ""
            let lower = name.lowercased()
            let detectedByName = GalaxyBudsModel.identify(advertisedName: name)
            let matchesKnown = rememberedPeripheralIDs.contains(peripheral.identifier) ||
                discoveredPeripherals[peripheral.identifier] != nil
            let looksLikeBuds = detectedByName != nil || lower.contains("buds") || lower.contains("sm-r")
            guard looksLikeBuds || matchesKnown || includeAllNearbyDevices else { continue }

            seenIDs.insert(peripheral.identifier)
            registerSystemConnectedPeripheral(peripheral, guaranteedSamsung: looksLikeBuds || matchesKnown)
        }
    }

    private func registerSystemConnectedPeripheral(_ peripheral: CBPeripheral, guaranteedSamsung: Bool) {
        let name = peripheral.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let detectedByName = name.isEmpty ? nil : GalaxyBudsModel.identify(advertisedName: name)
        let resolvedModel = detectedByName
            ?? discoveredDevices[peripheral.identifier]?.model
            ?? latestBroadcastModel
            ?? .buds2Pro
        let isNew = discoveredDevices[peripheral.identifier] == nil

        discoveredPeripherals[peripheral.identifier] = peripheral
        var entry = discoveredDevices[peripheral.identifier] ?? DiscoveredBudsDevice(
            id: peripheral.identifier,
            name: name.isEmpty ? resolvedModel.displayName : name,
            model: resolvedModel,
            rssi: -50,
            colorName: latestBroadcastColor,
            advertisedBattery: latestBroadcastBattery,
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
        if entry.colorName == nil {
            entry.colorName = latestBroadcastColor
        }
        if entry.advertisedBattery == nil {
            entry.advertisedBattery = latestBroadcastBattery
        }

        // Remove any stale broadcast-only placeholder once a real connectable Samsung GATT peripheral is found.
        if guaranteedSamsung {
            pruneBroadcastOnlyPlaceholders()
        }

        discoveredDevices[peripheral.identifier] = entry
        emit(.discoveredDeviceUpdated(entry))

        if isNew {
            log(.bluetooth, "Found system-paired peripheral: \(entry.name) [\(resolvedModel.modelNumber)] (Samsung GATT: \(guaranteedSamsung ? "Yes" : "Candidate"))")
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
            if let connectID = pendingConnectID {
                connect(to: connectID)
            } else if !pendingAutoReconnectIDs.isEmpty {
                let ids = pendingAutoReconnectIDs
                attemptAutoReconnect(to: ids)
            } else if pendingScanRequested {
                startScanning()
            } else if currentConnectionState == .bluetoothOff || currentConnectionState == .unauthorized {
                currentConnectionState = .idle
            }
        case .poweredOff:
            stopBackgroundTasks()
            stopSystemRetrievalPolling()
            cancelConnectionWatchdogs()
            activePeripheral = nil
            currentConnectionState = .bluetoothOff
            log(.bluetooth, "Bluetooth powered off")
        case .unauthorized:
            stopBackgroundTasks()
            stopSystemRetrievalPolling()
            cancelConnectionWatchdogs()
            currentConnectionState = .unauthorized
            log(.error, "Bluetooth access unauthorized")
        case .unsupported:
            stopBackgroundTasks()
            stopSystemRetrievalPolling()
            cancelConnectionWatchdogs()
            currentConnectionState = .unsupported
            log(.error, "Bluetooth Low Energy unsupported on this hardware")
        case .resetting:
            stopBackgroundTasks()
            cancelConnectionWatchdogs()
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
        cancelConnectionWatchdogs()
        stopSystemRetrievalPolling()

        if centralManager.isScanning {
            centralManager.stopScan()
        }

        currentConnectionState = .connected
        startBackgroundTasks()
        refreshRSSI()

        // Send Samsung manager handshake & version request when the private control pipe is present.
        if writeCharacteristic != nil {
            do {
                try sendFrame(Buds2ProCommandBuilder.managerInfo(), description: "Manager Info Handshake (0x88)")
                try sendFrame(Buds2ProCommandBuilder.requestVersionInfo(), description: "Request Version Info (0x63)")
            } catch {
                log(.error, "Initial handshake dispatch failed: \(error.localizedDescription)")
            }
        } else {
            log(.system, "Samsung GATT pipe (A7A473E9) not found on this peripheral; standard battery & device info active.")
        }

        // If GATT Battery Service wasn't exposed (e.g. Buds4 Pro), run a brief passive scan for 0x0075 battery.
        if !deviceInfo.hasBatteryService {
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
        let isKnownID = rememberedPeripheralIDs.contains(peripheral.identifier) ||
            discoveredPeripherals[peripheral.identifier] != nil ||
            activePeripheral?.identifier == peripheral.identifier

        // Always harvest live battery/model/color from Samsung 0x0075 advertisements — even if non-connectable or connected!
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
        // NEVER try to `connect()` to it; instead check system-paired peripherals right away!
        if !isConnectable {
            guard isSamsungBuds else { return }

            if !currentConnectionState.isConnected {
                inspectSystemConnectedPeripherals()

                // Only surface as a Broadcast-Only preview if no connectable Samsung peripheral is already known.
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
                    emit(.discoveredDeviceUpdated(preview))
                    if isNew {
                        log(.bluetooth, "Detected Samsung 0x0075 broadcast (\(resolvedModel.displayName), non-connectable beacon)")
                    }
                    if currentConnectionState == .scanning {
                        currentConnectionState = .discovered
                    }
                }
            }
            return
        }

        // Connectable peripheral filtering:
        let hasUsefulManualCandidate = includeAllNearbyDevices && (
            (localName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ||
            advertisesLEAudio
        )
        guard isSamsungBuds || isKnownID || hasUsefulManualCandidate else {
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
            ?? (isSamsungBuds ? resolvedModel.displayName : "BLE Device \(peripheral.identifier.uuidString.prefix(4))")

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
            isConfirmedSamsung: isSamsungBuds || isKnownID,
            lastSeen: Date()
        )
        discoveredDevices[peripheral.identifier] = device
        emit(.discoveredDeviceUpdated(device))

        if isNewDiscovery {
            let tag = isSamsungBuds ? "[\(resolvedModel.modelNumber)]" : "[Nearby BLE]"
            log(.bluetooth, "Discovered connectable \(device.name) \(tag) (RSSI \(validRSSI) dBm)")
        }

        if currentConnectionState == .scanning {
            currentConnectionState = .discovered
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
        if let error {
            log(.error, "Service discovery error: \(error.localizedDescription)")
            cancelConnectionWatchdogs()
            currentConnectionState = .failed("Failed to discover GATT services: \(error.localizedDescription)")
            return
        }

        let services = peripheral.services ?? []
        deviceInfo.discoveredServiceUUIDs = services.map { $0.uuid.uuidString }
        deviceInfo.hasBatteryService = services.contains { $0.uuid == GalaxyBudsUUIDs.batteryService }
        deviceInfo.hasDeviceInfoService = services.contains { $0.uuid == GalaxyBudsUUIDs.deviceInformationService }
        deviceInfo.hasVolumeService = services.contains { $0.uuid == GalaxyBudsUUIDs.volumeControlService }
        emit(.deviceInfoUpdated(deviceInfo))

        log(.bluetooth, "Discovered \(services.count) GATT service(s): \(deviceInfo.discoveredServiceUUIDs.joined(separator: ", "))")

        let hasSamsungPipe = services.contains { $0.uuid == GalaxyBudsUUIDs.samsungControlService }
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
                // Discover all characteristics under A7A473E9 for forward compatibility across models.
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
            finalizeConnectionIfReady()
        }
    }

    private func handleCharacteristicsDiscovered(_ peripheral: CBPeripheral, service: CBService, error: Error?) {
        if let error {
            log(.error, "Characteristic discovery failed for \(service.uuid.uuidString): \(error.localizedDescription)")
            if service.uuid == GalaxyBudsUUIDs.samsungControlService {
                finalizeConnectionIfReady()
            }
            return
        }

        let characteristics = service.characteristics ?? []

        if service.uuid == GalaxyBudsUUIDs.samsungControlService {
            let uuidList = characteristics.map { $0.uuid.uuidString }.joined(separator: ", ")
            log(.bluetooth, "A7A473E9 characteristics: \(uuidList)")

            for characteristic in characteristics {
                if characteristic.uuid == GalaxyBudsUUIDs.samsungWriteCharacteristic {
                    writeCharacteristic = characteristic
                } else if characteristic.uuid == GalaxyBudsUUIDs.samsungNotifyCharacteristic {
                    notifyCharacteristic = characteristic
                }
            }

            // Dynamic fallback if a newer firmware revision exposes a different writable/notify UUID inside A7A473E9.
            if writeCharacteristic == nil {
                writeCharacteristic = characteristics.first {
                    $0.properties.contains(.writeWithoutResponse) || $0.properties.contains(.write)
                }
            }
            if notifyCharacteristic == nil {
                notifyCharacteristic = characteristics.first {
                    $0.properties.contains(.notify) || $0.properties.contains(.indicate)
                }
            }

            if let writeChar = writeCharacteristic {
                deviceInfo.hasSamsungControlPipe = true
                let writeType: CBCharacteristicWriteType = writeChar.properties.contains(.writeWithoutResponse)
                    ? .withoutResponse
                    : .withResponse
                deviceInfo.maxWriteLength = peripheral.maximumWriteValueLength(for: writeType)
                emit(.deviceInfoUpdated(deviceInfo))
                log(.bluetooth, "Samsung BLE write pipe ready (\(writeChar.uuid.uuidString), MTU \(deviceInfo.maxWriteLength) B)")
            }
            if let notifyChar = notifyCharacteristic {
                peripheral.setNotifyValue(true, for: notifyChar)
                log(.bluetooth, "Subscribed to Samsung notify characteristic (\(notifyChar.uuid.uuidString))")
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
        guard error == nil, let descriptors = characteristic.descriptors else { return }
        for descriptor in descriptors where descriptor.uuid == GalaxyBudsUUIDs.presentationFormatDescriptor {
            peripheral.readValue(for: descriptor)
        }
    }

    private func handleDescriptorValueUpdated(_ descriptor: CBDescriptor, error: Error?) {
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

    private func handleCharacteristicValueUpdated(_ characteristic: CBCharacteristic, error: Error?) {
        if let error {
            log(.error, "Read/notify error on \(characteristic.uuid.uuidString): \(error.localizedDescription)")
            return
        }
        guard let data = characteristic.value, !data.isEmpty else { return }

        if characteristic.uuid == notifyCharacteristic?.uuid || characteristic.uuid == GalaxyBudsUUIDs.samsungNotifyCharacteristic {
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

    public nonisolated func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let restoredID = ((dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral])?.first)?.identifier
        MainActor.assumeIsolated {
            guard let restoredID,
                  let peripheral = centralManager.retrievePeripherals(withIdentifiers: [restoredID]).first else { return }
            discoveredPeripherals[peripheral.identifier] = peripheral
            activePeripheral = peripheral
            peripheral.delegate = self
            log(.bluetooth, "Restored CoreBluetooth background state for \(peripheral.name ?? peripheral.identifier.uuidString)")
            if peripheral.state == .connected {
                prepareSessionState(for: peripheral)
                currentConnectionState = .discoveringServices
                armServiceDiscoveryWatchdog(for: peripheral)
                peripheral.discoverServices(nil)
            }
        }
    }

    public nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let manufacturerData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
        let serviceDataMap = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data]
        let samsungServiceData = serviceDataMap?[GalaxyBudsUUIDs.samsungControlService]
        let advertisedServices = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let advertisesSamsungService = advertisedServices.contains(GalaxyBudsUUIDs.samsungControlService)
        let advertisesLEAudio = !GalaxyBudsUUIDs.leAudioServices.isDisjoint(with: advertisedServices)
        let advertisedLocalName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let isConnectable = (advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? true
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
            connectionTimeoutTask?.cancel()
            connectionTimeoutTask = nil
            log(.bluetooth, "BLE link established with \(peripheral.name ?? "Galaxy Buds")")
            peripheral.delegate = self
            currentConnectionState = .discoveringServices
            armServiceDiscoveryWatchdog(for: peripheral)
            // Discover all services so every Samsung/LE Audio/Standard service is logged & detected.
            peripheral.discoverServices(nil)
        }
    }

    public nonisolated func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        MainActor.assumeIsolated {
            cancelConnectionWatchdogs()
            let reason = error?.localizedDescription ?? "The earbuds did not respond to the connection request."
            log(.error, "Failed to connect to \(peripheral.name ?? peripheral.identifier.uuidString): \(reason)")
            stopBackgroundTasks()
            activePeripheral = nil
            currentConnectionState = .failed(reason)
        }
    }

    public nonisolated func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        MainActor.assumeIsolated {
            stopBackgroundTasks()
            cancelConnectionWatchdogs()
            frameAssembler.reset()
            chargingTracker.reset()
            writeCharacteristic = nil
            notifyCharacteristic = nil

            if activePeripheral?.identifier == peripheral.identifier {
                activePeripheral = nil
            }

            if let error {
                log(.bluetooth, "Disconnected unexpectedly: \(error.localizedDescription)")
            } else {
                log(.bluetooth, "Disconnected cleanly from \(peripheral.name ?? "Galaxy Buds")")
            }

            currentConnectionState = .idle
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
            handleDescriptorValueUpdated(descriptor, error: error)
        }
    }

    public nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        MainActor.assumeIsolated {
            handleCharacteristicValueUpdated(characteristic, error: error)
        }
    }

    public nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        MainActor.assumeIsolated {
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
            if let error {
                log(.error, "GATT write confirmation error on \(characteristic.uuid.uuidString): \(error.localizedDescription)")
            }
        }
    }
}
