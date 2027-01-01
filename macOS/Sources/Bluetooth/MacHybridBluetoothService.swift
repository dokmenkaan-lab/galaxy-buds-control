//
//  MacHybridBluetoothService.swift
//  GalaxyBudsControlMac
//
//  Dual-transport macOS Bluetooth coordinator combining:
//  1. Primary: IOBluetooth Classic RFCOMM/SPP (all 10 Galaxy Buds models, live 0x60/0x61 sync)
//  2. Fallback: CoreBluetooth BLE GATT (A7A473E9 + 180F Battery + 0x0075 live broadcasts)
//

import Foundation
import GalaxyBudsControlCore

/// Unified macOS `BudsBluetoothServiceProtocol` routing transparently between
/// Bluetooth Classic RFCOMM/SPP and CoreBluetooth BLE.
@MainActor
public final class MacHybridBluetoothService: BudsBluetoothServiceProtocol {
    private enum ActiveTransport {
        case none
        case rfcomm
        case ble
    }

    public let events: AsyncStream<BluetoothServiceEvent>
    private let eventContinuation: AsyncStream<BluetoothServiceEvent>.Continuation

    public private(set) var currentConnectionState: ConnectionState = .idle {
        didSet {
            if currentConnectionState != oldValue {
                eventContinuation.yield(.connectionStateChanged(currentConnectionState))
            }
        }
    }

    public var includeAllNearbyDevices: Bool = true {
        didSet {
            rfcomm.includeAllNearbyDevices = includeAllNearbyDevices
            ble.includeAllNearbyDevices = includeAllNearbyDevices
        }
    }

    public var bleWriteMode: BLEWriteMode {
        get { ble.bleWriteMode }
        set { ble.bleWriteMode = newValue }
    }

    private let rfcomm: MacRFCOMMBluetoothService
    private let ble: CoreBluetoothService
    private var activeTransport: ActiveTransport = .none
    private var rfcommForwardTask: Task<Void, Never>?
    private var bleForwardTask: Task<Void, Never>?

    public init(
        rfcomm: MacRFCOMMBluetoothService = MacRFCOMMBluetoothService(),
        ble: CoreBluetoothService = CoreBluetoothService()
    ) {
        let (stream, continuation) = AsyncStream<BluetoothServiceEvent>.makeStream(
            bufferingPolicy: .bufferingNewest(256)
        )
        self.events = stream
        self.eventContinuation = continuation
        self.rfcomm = rfcomm
        self.ble = ble

        startForwardingEvents()
    }

    deinit {
        rfcommForwardTask?.cancel()
        bleForwardTask?.cancel()
    }

    // MARK: - BudsBluetoothServiceProtocol

    public func startScanning() {
        rfcomm.startScanning()
        ble.startScanning()
    }

    public func stopScanning() {
        rfcomm.stopScanning()
        ble.stopScanning()
    }

    public func connect(to peripheralID: UUID) {
        if rfcomm.ownsDevice(id: peripheralID) {
            if activeTransport == .ble {
                ble.disconnect()
            }
            activeTransport = .rfcomm
            rfcomm.connect(to: peripheralID)
        } else {
            if activeTransport == .rfcomm {
                rfcomm.disconnect()
            }
            activeTransport = .ble
            ble.connect(to: peripheralID)
        }
    }

    public func attemptAutoReconnect(to peripheralIDs: [UUID]) {
        rfcomm.attemptAutoReconnect(to: peripheralIDs)
        ble.attemptAutoReconnect(to: peripheralIDs)
    }

    public func disconnect() {
        switch activeTransport {
        case .rfcomm:
            rfcomm.disconnect()
        case .ble:
            ble.disconnect()
        case .none:
            rfcomm.disconnect()
            ble.disconnect()
        }
        activeTransport = .none
        currentConnectionState = .idle
    }

    public func refreshRSSI() {
        switch activeTransport {
        case .rfcomm: rfcomm.refreshRSSI()
        case .ble: ble.refreshRSSI()
        case .none: break
        }
    }

    public func refreshTelemetry() {
        switch activeTransport {
        case .rfcomm: rfcomm.refreshTelemetry()
        case .ble: ble.refreshTelemetry()
        case .none: break
        }
    }

    public func retryControlPipeDiscovery() {
        switch activeTransport {
        case .ble:
            ble.retryControlPipeDiscovery()
        case .rfcomm, .none:
            rfcomm.startScanning()
            ble.retryControlPipeDiscovery()
        }
    }

    public func runProtocolProbe() {
        if activeTransport == .ble || activeTransport == .none {
            ble.runProtocolProbe()
        }
    }

    public func sendFrame(_ frame: Data, description: String) throws {
        switch activeTransport {
        case .rfcomm:
            try rfcomm.sendFrame(frame, description: description)
        case .ble:
            try ble.sendFrame(frame, description: description)
        case .none:
            throw BudsBluetoothError.notConnected
        }
    }

    // MARK: - Dual-Transport Event Multiplexer

    private func startForwardingEvents() {
        rfcommForwardTask = Task { [weak self] in
            guard let self else { return }
            for await event in self.rfcomm.events {
                guard !Task.isCancelled else { break }
                self.handleEvent(event, from: .rfcomm)
            }
        }

        bleForwardTask = Task { [weak self] in
            guard let self else { return }
            for await event in self.ble.events {
                guard !Task.isCancelled else { break }
                self.handleEvent(event, from: .ble)
            }
        }
    }

    private func handleEvent(_ event: BluetoothServiceEvent, from source: ActiveTransport) {
        switch event {
        case .connectionStateChanged(let state):
            // If RFCOMM establishes a live connection, promote it to primary and stop BLE scan churn.
            if source == .rfcomm && (state == .connected || state == .connecting || state == .discoveringServices) {
                if activeTransport == .ble && !ble.currentConnectionState.isConnected {
                    ble.stopScanning()
                }
                if activeTransport != .ble || !ble.currentConnectionState.isConnected {
                    activeTransport = .rfcomm
                }
            } else if source == .ble && (state == .connected || state == .connecting || state == .discoveringServices) {
                if activeTransport != .rfcomm || !rfcomm.currentConnectionState.isConnected {
                    activeTransport = .ble
                }
            }

            if activeTransport == source || (activeTransport == .none) {
                currentConnectionState = state
            } else if activeTransport == .rfcomm && source == .ble && state == .bluetoothOff {
                currentConnectionState = .bluetoothOff
            }

        case .discoveredDeviceUpdated, .logEmitted:
            // Always surface both paired RFCOMM devices and BLE discoveries + logs.
            eventContinuation.yield(event)

        case .batteryUpdated(let battery):
            // Allow BLE 0x0075 broadcasts to enrich battery while disconnected, or active transport while connected.
            if activeTransport == source || (!currentConnectionState.isConnected && battery.hasAnyReading) {
                eventContinuation.yield(event)
            }

        case .rssiUpdated, .deviceInfoUpdated, .inboundProtocolEvent, .writeStatusUpdated:
            if activeTransport == source || activeTransport == .none {
                eventContinuation.yield(event)
            }
        }
    }
}
