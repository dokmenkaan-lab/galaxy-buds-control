//
//  BudsBluetoothServiceProtocol.swift
//  GalaxyBudsControl
//
//  Domain abstraction for Bluetooth Low Energy transport communicating with Galaxy Buds2 Pro.
//

import Foundation

/// Strategy for writing Samsung `FD ... DD` command frames over BLE GATT characteristic `A7A48311`.
public enum BLEWriteMode: String, CaseIterable, Codable, Sendable, Identifiable {
    /// Hardware-verified default for Buds2 Pro / Buds3 Pro / Buds4 Pro: enables `A7A48322` CCCD
    /// and prefers paced `.withoutResponse` (`canSendWriteWithoutResponse`), falling back to `.withResponse`.
    case automatic
    /// Forces GATT Write With Response (`.withResponse`) when supported.
    case withResponse
    /// Forces GATT Write Without Response (`.withoutResponse`) when supported.
    case withoutResponse

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .automatic: return "Auto"
        case .withResponse: return "With Ack"
        case .withoutResponse: return "No Ack"
        }
    }

    public var description: String {
        switch self {
        case .automatic: return "Auto (Paced No Ack)"
        case .withResponse: return "Write With Response"
        case .withoutResponse: return "Write Without Response"
        }
    }
}

/// High-level events emitted asynchronously by the BLE service to the session coordinator.
public enum BluetoothServiceEvent: Sendable {
    case connectionStateChanged(ConnectionState)
    case discoveredDeviceUpdated(DiscoveredBudsDevice)
    case rssiUpdated(Int)
    case batteryUpdated(BudsBatteryState)
    case deviceInfoUpdated(BudsDeviceInfo)
    case inboundProtocolEvent(InboundBudsEvent)
    case writeStatusUpdated(succeeded: Bool, detail: String)
    case logEmitted(DeviceLogEntry)
}

/// Decoded inbound Samsung protocol events received over the GATT notify characteristic (`A7A48322`).
public enum InboundBudsEvent: Sendable, Equatable {
    case shortStatus(
        leftBattery: Int?,
        rightBattery: Int?,
        caseBattery: Int?,
        leftPlacement: EarbudPlacement,
        rightPlacement: EarbudPlacement,
        leftCharging: ChargingState?,
        rightCharging: ChargingState?,
        caseCharging: ChargingState?
    )
    case extendedStatus(
        revision: Int,
        leftBattery: Int?,
        rightBattery: Int?,
        caseBattery: Int?,
        leftPlacement: EarbudPlacement,
        rightPlacement: EarbudPlacement,
        listeningMode: ListeningMode?,
        equalizerPreset: EqualizerPreset?,
        ambientVolume: AmbientVolumeLevel?,
        extraHighAmbient: Bool?,
        ambientDuringCalls: Bool?,
        ancWithOneEarbud: Bool?,
        voiceDetectEnabled: Bool?,
        voiceDetectDuration: VoiceDetectDuration?,
        touchControls: TouchControlsState?,
        leftCharging: ChargingState?,
        rightCharging: ChargingState?,
        caseCharging: ChargingState?,
        detectedModel: GalaxyBudsModel?,
        colorName: String?
    )
    case versionInfo(leftFirmware: String, rightFirmware: String)
    case noiseControlChanged(ListeningMode)
    case ambientVolumeChanged(AmbientVolumeLevel)
    case touchLockChanged(isLocked: Bool)
    case findMuteChanged(leftMuted: Bool, rightMuted: Bool)
    case acknowledgement(messageID: UInt8, payload: Data)
}

/// Errors raised when dispatching BLE control commands.
public enum BudsBluetoothError: LocalizedError, Sendable, Equatable {
    case bluetoothUnavailable
    case notConnected
    case controlCharacteristicUnavailable
    case peripheralNotFound
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .bluetoothUnavailable:
            return "Bluetooth is currently unavailable or powered off."
        case .notConnected:
            return "Galaxy Buds are not connected."
        case .controlCharacteristicUnavailable:
            return "The Samsung BLE control channel (A7A473E9) was not exposed by this peripheral."
        case .peripheralNotFound:
            return "The selected Galaxy Buds peripheral could not be found."
        case .writeFailed(let detail):
            return "Failed to send command over BLE: \(detail)"
        }
    }
}

/// Main-actor-isolated BLE service contract enabling Clean Architecture and dependency injection.
@MainActor
public protocol BudsBluetoothServiceProtocol: AnyObject {
    /// Continuous asynchronous event stream consumed by the session ViewModel.
    var events: AsyncStream<BluetoothServiceEvent> { get }

    /// Current Bluetooth lifecycle state.
    var currentConnectionState: ConnectionState { get }

    /// When enabled, surfaces all connectable nearby and system-connected BLE devices (for renamed earbuds).
    var includeAllNearbyDevices: Bool { get set }

    /// BLE GATT write strategy used for `A7A48311` settings packets.
    var bleWriteMode: BLEWriteMode { get set }

    /// Starts scanning for nearby Galaxy Buds advertisements and polling system-connected peripherals.
    func startScanning()

    /// Stops active BLE scanning.
    func stopScanning()

    /// Connects to a discovered or remembered peripheral by CoreBluetooth identifier.
    func connect(to peripheralID: UUID)

    /// Attempts automatic reconnection across all remembered earbud LE identities (left and right).
    func attemptAutoReconnect(to peripheralIDs: [UUID])

    /// Cleanly cancels the active BLE connection.
    func disconnect()

    /// Requests an immediate RSSI measurement from the active peripheral.
    func refreshRSSI()

    /// Requests fresh reads across standard Battery (`180F`) and Device Information (`180A`) characteristics.
    func refreshTelemetry()

    /// Re-queries GATT services and searches for a sibling earbud exposing `A7A473E9` when connected battery-only.
    func retryControlPipeDiscovery()

    /// Dispatches a multi-variant hardware compatibility probe across active Samsung BLE pipes (`A7A4` & `8FE1`).
    func runProtocolProbe()

    /// Writes a framed Samsung protocol command over the BLE GATT write characteristic (`A7A48311`).
    func sendFrame(_ frame: Data, description: String) throws
}

public extension BudsBluetoothServiceProtocol {
    var bleWriteMode: BLEWriteMode {
        get { .automatic }
        set {}
    }

    func retryControlPipeDiscovery() {}
    func runProtocolProbe() {}
}
