//
//  ConnectionState.swift
//  GalaxyBudsControl
//
//  Connection lifecycle states, discovered peripheral summaries, and RSSI signal quality
//  across all supported Samsung Galaxy Buds 2, 3, 4, FE, and Pro models.
//

import Foundation

/// Represents the complete Bluetooth Low Energy session lifecycle.
public enum ConnectionState: Sendable, Equatable {
    case idle
    case bluetoothOff
    case unauthorized
    case unsupported
    case scanning
    case discovered
    case connecting
    case discoveringServices
    case connected
    case reconnecting
    case disconnecting
    case failed(String)

    public var isConnected: Bool {
        self == .connected
    }

    public var isBusy: Bool {
        switch self {
        case .scanning, .connecting, .discoveringServices, .reconnecting, .disconnecting:
            return true
        default:
            return false
        }
    }

    public var statusTitle: String {
        switch self {
        case .idle: return "Not Connected"
        case .bluetoothOff: return "Bluetooth Off"
        case .unauthorized: return "Bluetooth Permission Required"
        case .unsupported: return "Bluetooth Unavailable"
        case .scanning: return "Searching Nearby"
        case .discovered: return "Galaxy Buds Found"
        case .connecting: return "Connecting"
        case .discoveringServices: return "Preparing Controls"
        case .connected: return "Connected"
        case .reconnecting: return "Reconnecting"
        case .disconnecting: return "Disconnecting"
        case .failed: return "Connection Failed"
        }
    }

    public var detailMessage: String {
        switch self {
        case .idle:
            return "Open your Galaxy Buds case near your iPhone or tap Connect."
        case .bluetoothOff:
            return "Turn on Bluetooth in iOS Settings to connect."
        case .unauthorized:
            return "Allow Bluetooth access in Settings to control your earbuds."
        case .unsupported:
            return "This device does not support Bluetooth Low Energy."
        case .scanning:
            return "Listening for Galaxy Buds 2, 3, 4 & Pro BLE advertisements."
        case .discovered:
            return "Ready to establish a direct BLE connection."
        case .connecting:
            return "Establishing Bluetooth Low Energy link."
        case .discoveringServices:
            return "Reading GATT battery, device info, and control services."
        case .connected:
            return "Direct BLE link active."
        case .reconnecting:
            return "Restoring connection to your last paired earbuds."
        case .disconnecting:
            return "Closing Bluetooth Low Energy session."
        case .failed(let reason):
            return reason
        }
    }
}

/// Signal strength tier derived from Bluetooth RSSI (in dBm).
public enum SignalQuality: String, Sendable, Equatable {
    case excellent
    case good
    case fair
    case weak
    case unavailable

    public init(rssi: Int?) {
        guard let rssi, rssi < 0, rssi > -127 else {
            self = .unavailable
            return
        }
        switch rssi {
        case -55...0: self = .excellent
        case -70 ..< -55: self = .good
        case -85 ..< -70: self = .fair
        default: self = .weak
        }
    }

    public var title: String {
        switch self {
        case .excellent: return "Excellent"
        case .good: return "Good"
        case .fair: return "Fair"
        case .weak: return "Weak"
        case .unavailable: return "Unavailable"
        }
    }

    public var barCount: Int {
        switch self {
        case .excellent: return 4
        case .good: return 3
        case .fair: return 2
        case .weak: return 1
        case .unavailable: return 0
        }
    }
}

/// Snapshot of a discovered Galaxy Buds peripheral from BLE scanning or system retrieval.
public struct DiscoveredBudsDevice: Identifiable, Sendable, Equatable {
    public let id: UUID
    public var name: String
    public var model: GalaxyBudsModel
    public var rssi: Int
    public var colorName: String?
    public var advertisedBattery: BudsBatteryState?
    public var isCaseLidOpen: Bool
    public var isSystemConnected: Bool
    public var isConnectable: Bool
    public var isConfirmedSamsung: Bool
    public var lastSeen: Date

    public init(
        id: UUID,
        name: String,
        model: GalaxyBudsModel = .buds2Pro,
        rssi: Int,
        colorName: String? = nil,
        advertisedBattery: BudsBatteryState? = nil,
        isCaseLidOpen: Bool = false,
        isSystemConnected: Bool = false,
        isConnectable: Bool = true,
        isConfirmedSamsung: Bool = true,
        lastSeen: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.model = model
        self.rssi = rssi
        self.colorName = colorName
        self.advertisedBattery = advertisedBattery
        self.isCaseLidOpen = isCaseLidOpen
        self.isSystemConnected = isSystemConnected
        self.isConnectable = isConnectable
        self.isConfirmedSamsung = isConfirmedSamsung
        self.lastSeen = lastSeen
    }

    public var signalQuality: SignalQuality {
        SignalQuality(rssi: rssi)
    }

    public var formattedRSSI: String {
        rssi < 0 && rssi > -127 ? "\(rssi) dBm" : "—"
    }

    public var connectionReadinessLabel: String {
        if isSystemConnected {
            return "Paired & Ready"
        }
        if !isConnectable {
            return "Broadcast Only"
        }
        return isConfirmedSamsung ? "BLE Ready" : "Nearby BLE"
    }
}

/// Timestamped RSSI measurement used for the live signal history graph on the Device tab.
public struct RSSISample: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let rssi: Int

    public init(id: UUID = UUID(), timestamp: Date = Date(), rssi: Int) {
        self.id = id
        self.timestamp = timestamp
        self.rssi = rssi
    }
}
