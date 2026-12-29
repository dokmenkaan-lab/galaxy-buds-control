//
//  MacRFCOMMBluetoothService.swift
//  GalaxyBudsControlMac
//
//  Native macOS Bluetooth Classic RFCOMM/SPP transport using Apple's public
//  IOBluetooth framework. Enables full bidirectional live status (0x60/0x61),
//  firmware readback (0x63), and hardware controls across all 10 Samsung
//  Galaxy Buds models (Pro, Buds2, Buds2 Pro, FE, Core, Buds3/Pro/FE, Buds4/Pro).
//

import Foundation
import GalaxyBudsControlCore
@preconcurrency import IOBluetooth
import OSLog

/// Deterministic identifier helper mapping Bluetooth Classic MAC addresses to stable `UUID`s.
public enum MacBluetoothIdentity {
    /// Converts a Classic Bluetooth address (e.g. `"AA-BB-CC-DD-EE-FF"` or `"AA:BB:CC:DD:EE:FF"`)
    /// into a stable, collision-free `UUID` so remembered earbuds persist across macOS launches.
    public static func stableUUID(forBluetoothAddress address: String) -> UUID {
        let hexOnly = address
            .uppercased()
            .filter { $0.isHexDigit }
        let padded = String((hexOnly + "000000000000").prefix(12))
        let formatted = "4742434D-5246-434D-8000-\(padded)"
        return UUID(uuidString: formatted) ?? UUID()
    }
}

/// Native macOS `IOBluetooth` RFCOMM/SPP implementation of `BudsBluetoothServiceProtocol`.
@MainActor
public final class MacRFCOMMBluetoothService: NSObject, BudsBluetoothServiceProtocol {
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
            if includeAllNearbyDevices != oldValue {
                refreshPairedDevices(allowAutoConnectNow: false)
            }
        }
    }

    // MARK: - IOBluetooth State

    private var pairedDevicesByID: [UUID: IOBluetoothDevice] = [:]
    private var discoveredByID: [UUID: DiscoveredBudsDevice] = [:]
    private var rememberedIDs: [UUID] = []

    private var activeDevice: IOBluetoothDevice?
    private var activeDeviceID: UUID?
    private var rfcommChannel: IOBluetoothRFCOMMChannel?

    private var frameAssembler = SamsungFrameStreamAssembler()
    private var chargingTracker = BatteryChargingTracker()
    private var batteryState = BudsBatteryState()
    private var deviceInfo = BudsDeviceInfo()

    private var allowAutoConnect = true
    private var isConnecting = false
    private var pendingConnectID: UUID?
    private var pollingTask: Task<Void, Never>?
    private var rssiTask: Task<Void, Never>?

    private let logger = Logger(subsystem: "com.galaxybudscontrol.mac", category: "IOBluetoothRFCOMM")

    // MARK: - Initialization

    public override init() {
        let (stream, continuation) = AsyncStream<BluetoothServiceEvent>.makeStream(
            bufferingPolicy: .bufferingNewest(256)
        )
        self.events = stream
        self.eventContinuation = continuation
        super.init()
    }

    /// Returns whether this service owns a paired Bluetooth Classic device for the given ID.
    public func ownsDevice(id: UUID) -> Bool {
        pairedDevicesByID[id] != nil
    }

    // MARK: - BudsBluetoothServiceProtocol

    public func startScanning() {
        log(.bluetooth, "Checking paired macOS Bluetooth Classic Galaxy Buds (RFCOMM/SPP)")
        refreshPairedDevices(allowAutoConnectNow: allowAutoConnect && activeDevice == nil && !isConnecting)
        startPairedPollingLoop()

        if !currentConnectionState.isConnected &&
            currentConnectionState != .connecting &&
            currentConnectionState != .reconnecting &&
            currentConnectionState != .discoveringServices {
            currentConnectionState = discoveredByID.isEmpty ? .scanning : .discovered
        }
    }

    public func stopScanning() {
        pollingTask?.cancel()
        pollingTask = nil
        if currentConnectionState == .scanning {
            currentConnectionState = discoveredByID.isEmpty ? .idle : .discovered
        }
    }

    public func connect(to peripheralID: UUID) {
        allowAutoConnect = true
        refreshPairedDevices(allowAutoConnectNow: false)

        guard let device = pairedDevicesByID[peripheralID] else {
            log(.error, "Paired Classic Bluetooth device \(peripheralID.uuidString) not found")
            currentConnectionState = .failed(BudsBluetoothError.peripheralNotFound.localizedDescription)
            return
        }

        openRFCOMM(to: device, id: peripheralID, isAutoReconnect: false)
    }

    public func attemptAutoReconnect(to peripheralIDs: [UUID]) {
        rememberedIDs = peripheralIDs
        allowAutoConnect = true
        refreshPairedDevices(allowAutoConnectNow: false)
        startPairedPollingLoop()

        guard activeDevice == nil, !isConnecting else { return }

        // Prefer a remembered & currently connected paired Galaxy Buds device first.
        for id in peripheralIDs {
            if let device = pairedDevicesByID[id], device.isConnected() {
                openRFCOMM(to: device, id: id, isAutoReconnect: true)
                return
            }
        }
        // Otherwise pick any currently connected paired Samsung Galaxy Buds device.
        if let entry = bestConnectedSamsungDevice(), let device = pairedDevicesByID[entry.id] {
            openRFCOMM(to: device, id: entry.id, isAutoReconnect: true)
            return
        }
        // Fallback: try first remembered paired device even if sleeping.
        for id in peripheralIDs {
            if let device = pairedDevicesByID[id] {
                openRFCOMM(to: device, id: id, isAutoReconnect: true)
                return
            }
        }
    }

    public func disconnect() {
        allowAutoConnect = false
        pendingConnectID = nil
        isConnecting = false
        stopRSSIPolling()

        if let channel = rfcommChannel {
            currentConnectionState = .disconnecting
            log(.bluetooth, "Closing macOS RFCOMM channel")
            channel.setDelegate(nil)
            channel.close()
            rfcommChannel = nil
        }

        activeDevice = nil
        activeDeviceID = nil
        frameAssembler.reset()
        chargingTracker.reset()
        currentConnectionState = .idle
    }

    public func refreshRSSI() {
        guard let device = activeDevice, device.isConnected() else { return }
        let raw = Int(device.rawRSSI())
        if raw < 0 && raw > -127 {
            emit(.rssiUpdated(raw))
        }
    }

    public func refreshTelemetry() {
        refreshRSSI()
        guard rfcommChannel?.isOpen() == true else { return }
        try? sendFrame(Buds2ProCommandBuilder.requestVersionInfo(), description: "Request Version Info (0x63)")
    }

    public func sendFrame(_ frame: Data, description: String) throws {
        guard let channel = rfcommChannel, channel.isOpen() else {
            throw BudsBluetoothError.notConnected
        }

        var buffer = [UInt8](frame)
        let status: IOReturn = buffer.withUnsafeMutableBytes { ptr in
            guard let baseAddress = ptr.baseAddress else { return kIOReturnBadArgument }
            return channel.writeAsync(baseAddress, length: UInt16(frame.count), refcon: nil)
        }

        guard status == kIOReturnSuccess else {
            throw BudsBluetoothError.commandWriteFailed("IOBluetooth RFCOMM write failed (IOReturn \(status))")
        }

        log(.tx, description, hex: frame.hexDescription)
    }

    // MARK: - Paired Device Discovery

    private func startPairedPollingLoop() {
        pollingTask?.cancel()
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled, let self else { break }
                if self.currentConnectionState.isConnected {
                    break
                }
                self.refreshPairedDevices(allowAutoConnectNow: self.allowAutoConnect && self.activeDevice == nil && !self.isConnecting)
            }
        }
    }

    private func refreshPairedDevices(allowAutoConnectNow: Bool) {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        var autoConnectCandidate: (IOBluetoothDevice, UUID)?

        for device in paired {
            guard let address = device.addressString, !address.isEmpty else { continue }
            let id = MacBluetoothIdentity.stableUUID(forBluetoothAddress: address)
            let rawName = device.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let isAudioOrBuds = GalaxyBudsModel.looksLikeBuds(rawName)
            let hasSamsungSDP = hasSamsungRFCOMMServiceRecord(device)
            let isRemembered = rememberedIDs.contains(id)
            let confirmedSamsung = isAudioOrBuds || hasSamsungSDP || isRemembered

            guard confirmedSamsung || (includeAllNearbyDevices && !rawName.isEmpty) else { continue }

            pairedDevicesByID[id] = device
            let detectedModel = GalaxyBudsModel.identify(advertisedName: rawName) ?? .buds2Pro
            let displayName = rawName.isEmpty ? detectedModel.displayName : rawName
            let isSysConnected = device.isConnected()
            let rawRSSI = Int(device.rawRSSI())
            let validRSSI = (rawRSSI < 0 && rawRSSI > -127) ? rawRSSI : (isSysConnected ? -46 : -68)

            let entry = DiscoveredBudsDevice(
                id: id,
                name: displayName,
                model: detectedModel,
                rssi: validRSSI,
                colorName: discoveredByID[id]?.colorName,
                advertisedBattery: discoveredByID[id]?.advertisedBattery,
                isCaseLidOpen: isSysConnected,
                isSystemConnected: isSysConnected,
                isConnectable: true,
                isConfirmedSamsung: confirmedSamsung,
                lastSeen: Date()
            )
            discoveredByID[id] = entry
            emit(.discoveredDeviceUpdated(entry))

            if confirmedSamsung && isSysConnected {
                if autoConnectCandidate == nil || isRemembered {
                    autoConnectCandidate = (device, id)
                }
            }
        }

        if allowAutoConnectNow, let (device, id) = autoConnectCandidate {
            log(.bluetooth, "Auto-connecting over RFCOMM to paired \(device.name ?? "Galaxy Buds")")
            openRFCOMM(to: device, id: id, isAutoReconnect: false)
        }
    }

    private func bestConnectedSamsungDevice() -> DiscoveredBudsDevice? {
        discoveredByID.values
            .filter { $0.isConfirmedSamsung && $0.isSystemConnected }
            .sorted { $0.rssi > $1.rssi }
            .first
    }

    private func hasSamsungRFCOMMServiceRecord(_ device: IOBluetoothDevice) -> Bool {
        for uuidStr in [GalaxyBudsUUIDs.samsungRFCOMMNewUUIDString, GalaxyBudsUUIDs.samsungRFCOMMSmepUUIDString] {
            if let sdpUUID = makeSDPUUID(uuidStr), device.getServiceRecord(for: sdpUUID) != nil {
                return true
            }
        }
        return false
    }

    // MARK: - RFCOMM Channel Lifecycle

    private func openRFCOMM(to device: IOBluetoothDevice, id: UUID, isAutoReconnect: Bool) {
        if let existingChannel = rfcommChannel {
            existingChannel.setDelegate(nil)
            existingChannel.close()
            rfcommChannel = nil
        }

        isConnecting = true
        pendingConnectID = id
        activeDevice = device
        activeDeviceID = id
        frameAssembler.reset()
        chargingTracker.reset()

        let discovered = discoveredByID[id]
        let detectedModel = discovered?.model
            ?? (device.name.flatMap { GalaxyBudsModel.identify(advertisedName: $0) })
            ?? .buds2Pro

        deviceInfo = BudsDeviceInfo(
            peripheralID: id,
            model: detectedModel,
            name: discovered?.name ?? device.name ?? detectedModel.displayName,
            modelNumber: detectedModel.modelNumber,
            colorName: discovered?.colorName,
            maxWriteLength: 512
        )
        emit(.deviceInfoUpdated(deviceInfo))

        currentConnectionState = isAutoReconnect ? .reconnecting : .connecting
        log(.bluetooth, "Querying Samsung RFCOMM/SPP services on \(deviceInfo.name) (\(device.addressString ?? "Unknown"))")

        // Resolve channel ID cleanly across Samsung's ordered SPP UUIDs.
        let orderedUUIDs = preferredRFCOMMUUIDs(for: detectedModel)
        var resolvedChannelID: BluetoothRFCOMMChannelID?
        var resolvedUUIDString: String?

        for uuidStr in orderedUUIDs {
            if let channelID = lookupRFCOMMChannelID(on: device, uuidString: uuidStr) {
                resolvedChannelID = channelID
                resolvedUUIDString = uuidStr
                break
            }
        }

        // If SDP cache was cold, perform an on-demand SDP query once and retry lookup.
        if resolvedChannelID == nil {
            log(.bluetooth, "SDP cache cold — running SDP query on \(deviceInfo.name)")
            _ = device.performSDPQuery(nil)
            for uuidStr in orderedUUIDs {
                if let channelID = lookupRFCOMMChannelID(on: device, uuidString: uuidStr) {
                    resolvedChannelID = channelID
                    resolvedUUIDString = uuidStr
                    break
                }
            }
        }

        guard let channelID = resolvedChannelID else {
            isConnecting = false
            activeDevice = nil
            activeDeviceID = nil
            let reason = "Could not find a Samsung RFCOMM/SPP channel on \(deviceInfo.name). Make sure your earbuds are connected in macOS System Settings → Bluetooth with the case open or worn."
            log(.error, reason)
            currentConnectionState = .failed(reason)
            return
        }

        log(.bluetooth, "Opening RFCOMM channel \(channelID) (UUID \(resolvedUUIDString ?? "SPP"))")
        currentConnectionState = .discoveringServices

        var openedChannel: IOBluetoothRFCOMMChannel?
        let openResult = device.openRFCOMMChannelAsync(
            &openedChannel,
            withChannelID: channelID,
            delegate: self
        )

        if openResult != kIOReturnSuccess || openedChannel == nil {
            isConnecting = false
            activeDevice = nil
            activeDeviceID = nil
            let reason = "macOS RFCOMM open failed (IOReturn \(openResult)). Ensure earbuds are awake and connected in macOS Bluetooth Settings."
            log(.error, reason)
            currentConnectionState = .failed(reason)
            return
        }

        rfcommChannel = openedChannel
        deviceInfo.discoveredServiceUUIDs = [resolvedUUIDString ?? "RFCOMM-SPP", "RFCOMM Ch.\(channelID)"]
        emit(.deviceInfoUpdated(deviceInfo))
    }

    private func preferredRFCOMMUUIDs(for model: GalaxyBudsModel) -> [String] {
        if model == .budsPro {
            return [
                GalaxyBudsUUIDs.samsungRFCOMMStandardUUIDString,
                GalaxyBudsUUIDs.samsungRFCOMMNewUUIDString,
                GalaxyBudsUUIDs.samsungRFCOMMSmepUUIDString,
                GalaxyBudsUUIDs.samsungRFCOMMLegacyUUIDString
            ]
        }
        return GalaxyBudsUUIDs.rfcommServiceUUIDStrings
    }

    private func lookupRFCOMMChannelID(on device: IOBluetoothDevice, uuidString: String) -> BluetoothRFCOMMChannelID? {
        guard let sdpUUID = makeSDPUUID(uuidString),
              let record = device.getServiceRecord(for: sdpUUID) else {
            return nil
        }
        var channelID: BluetoothRFCOMMChannelID = 0
        if record.getRFCOMMChannelID(&channelID) == kIOReturnSuccess, channelID > 0 {
            return channelID
        }
        return nil
    }

    private func makeSDPUUID(_ uuidString: String) -> IOBluetoothSDPUUID? {
        guard let uuid = UUID(uuidString: uuidString) else { return nil }
        let u = uuid.uuid
        let bytes: [UInt8] = [
            u.0, u.1, u.2, u.3, u.4, u.5, u.6, u.7,
            u.8, u.9, u.10, u.11, u.12, u.13, u.14, u.15
        ]
        return bytes.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return nil }
            return IOBluetoothSDPUUID(bytes: base, length: 16)
        }
    }

    // MARK: - Inbound RFCOMM Handling

    private func handleChannelOpenComplete(status: IOReturn) {
        isConnecting = false
        guard status == kIOReturnSuccess else {
            rfcommChannel?.setDelegate(nil)
            rfcommChannel = nil
            activeDevice = nil
            activeDeviceID = nil
            let reason = "RFCOMM handshake failed (status \(status)). Keep earbuds awake and paired in macOS Bluetooth Settings."
            log(.error, reason)
            currentConnectionState = .failed(reason)
            return
        }

        pollingTask?.cancel()
        pollingTask = nil

        deviceInfo.hasSamsungControlPipe = true
        deviceInfo.maxWriteLength = Int(rfcommChannel?.getMTU() ?? 512)
        emit(.deviceInfoUpdated(deviceInfo))

        currentConnectionState = .connected
        log(.bluetooth, "RFCOMM/SPP channel open (MTU \(deviceInfo.maxWriteLength) B) — full bidirectional sync active")

        startRSSIPolling()
        refreshRSSI()

        // Over Bluetooth Classic RFCOMM/SPP, Samsung earbuds expect managerInfo (0x88) and
        // immediately reply with live 0x61 Extended Status & 0x63 Version Info frames!
        try? sendFrame(Buds2ProCommandBuilder.managerInfo(), description: "Send Manager Info Handshake (0x88)")
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard let self, self.currentConnectionState.isConnected else { return }
            try? self.sendFrame(Buds2ProCommandBuilder.requestVersionInfo(), description: "Request Firmware Version (0x63)")
        }
    }

    private func handleInboundRFCOMMBytes(_ data: Data) {
        log(.rx, "Received \(data.count) bytes over RFCOMM", hex: data.hexDescription)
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

    private func handleChannelClosed() {
        stopRSSIPolling()
        rfcommChannel?.setDelegate(nil)
        rfcommChannel = nil
        isConnecting = false
        frameAssembler.reset()
        chargingTracker.reset()

        let previousID = activeDeviceID
        activeDevice = nil
        activeDeviceID = nil

        if currentConnectionState == .disconnecting {
            currentConnectionState = .idle
            return
        }

        log(.bluetooth, "RFCOMM channel closed by earbuds")
        currentConnectionState = .idle

        if allowAutoConnect, let previousID {
            rememberedIDs = Array(Set([previousID] + rememberedIDs))
            startPairedPollingLoop()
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
            let chg = chargingTracker.resolvedChargingState(componentKey: "rfcomm.left", newLevel: leftBat, explicitState: leftChg)
            batteryState.left = BatteryComponent(percentage: leftBat, chargingState: chg, placement: leftPlace, lastUpdated: timestamp)
        }
        if let rightBat {
            let chg = chargingTracker.resolvedChargingState(componentKey: "rfcomm.right", newLevel: rightBat, explicitState: rightChg)
            batteryState.right = BatteryComponent(percentage: rightBat, chargingState: chg, placement: rightPlace, lastUpdated: timestamp)
        }
        if let caseBat {
            let chg = chargingTracker.resolvedChargingState(componentKey: "rfcomm.case", newLevel: caseBat, explicitState: caseChg)
            batteryState.chargingCase = BatteryComponent(percentage: caseBat, chargingState: chg, placement: .inOpenCase, lastUpdated: timestamp)
        }
        batteryState.source = .samsungProtocol
        emit(.batteryUpdated(batteryState))
    }

    private func startRSSIPolling() {
        stopRSSIPolling()
        rssiTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled else { break }
                self?.refreshRSSI()
            }
        }
    }

    private func stopRSSIPolling() {
        rssiTask?.cancel()
        rssiTask = nil
    }

    private func emit(_ event: BluetoothServiceEvent) {
        eventContinuation.yield(event)
    }

    private func log(_ category: LogCategory, _ message: String, hex: String? = nil) {
        logger.debug("[\(category.rawValue, privacy: .public)] \(message, privacy: .public)")
        emit(.logEmitted(DeviceLogEntry(category: category, message: message, hexPayload: hex)))
    }
}

// MARK: - IOBluetoothRFCOMMChannelDelegate

extension MacRFCOMMBluetoothService: IOBluetoothRFCOMMChannelDelegate {
    public nonisolated func rfcommChannelOpenComplete(
        _ rfcommChannel: IOBluetoothRFCOMMChannel!,
        status error: IOReturn
    ) {
        Task { @MainActor [weak self] in
            self?.handleChannelOpenComplete(status: error)
        }
    }

    public nonisolated func rfcommChannelData(
        _ rfcommChannel: IOBluetoothRFCOMMChannel!,
        data dataPointer: UnsafeMutableRawPointer!,
        length dataLength: Int
    ) {
        guard dataLength > 0, let dataPointer else { return }
        let copied = Data(bytes: dataPointer, count: dataLength)
        Task { @MainActor [weak self] in
            self?.handleInboundRFCOMMBytes(copied)
        }
    }

    public nonisolated func rfcommChannelClosed(_ rfcommChannel: IOBluetoothRFCOMMChannel!) {
        Task { @MainActor [weak self] in
            self?.handleChannelClosed()
        }
    }
}
