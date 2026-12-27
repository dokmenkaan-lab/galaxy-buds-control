//
//  BudsBatteryState.swift
//  GalaxyBudsControl
//
//  Represents live battery, charging, and placement telemetry for Left, Right, and Case.
//

import Foundation

/// Physical placement reported by Galaxy Buds2 Pro status packets.
public enum EarbudPlacement: UInt8, Codable, Sendable, Equatable {
    case disconnected = 0
    case inEar = 1
    case outsideCase = 2
    case inOpenCase = 3
    case inClosedCase = 4

    public var label: String {
        switch self {
        case .disconnected:
            return "Disconnected"
        case .inEar:
            return "In Ear"
        case .outsideCase:
            return "Out of Case"
        case .inOpenCase:
            return "In Open Case"
        case .inClosedCase:
            return "In Closed Case"
        }
    }
}

/// Charging state for an individual battery component.
public enum ChargingState: String, Codable, Sendable, Equatable {
    case unknown
    case discharging
    case charging
    case fullyCharged

    public var isCharging: Bool {
        self == .charging
    }

    public var label: String {
        switch self {
        case .unknown:
            return "Unknown"
        case .discharging:
            return "Not Charging"
        case .charging:
            return "Charging"
        case .fullyCharged:
            return "Charged"
        }
    }
}

/// Identifies the source channel that produced a battery reading.
public enum BatteryTelemetrySource: String, Codable, Sendable, Equatable {
    case none
    case advertisement
    case gattBatteryService
    case samsungProtocol

    public var description: String {
        switch self {
        case .none:
            return "Unavailable"
        case .advertisement:
            return "BLE Advertisement"
        case .gattBatteryService:
            return "GATT Battery Service (0x180F)"
        case .samsungProtocol:
            return "Samsung Status Frame"
        }
    }
}

/// Snapshot of a single battery channel (Left earbud, Right earbud, or Charging Case).
public struct BatteryComponent: Codable, Sendable, Equatable {
    /// Percentage in `0...100`, or `nil` if the component is unavailable or out of range.
    public var percentage: Int?
    public var chargingState: ChargingState
    public var placement: EarbudPlacement
    public var lastUpdated: Date?

    public init(
        percentage: Int? = nil,
        chargingState: ChargingState = .unknown,
        placement: EarbudPlacement = .disconnected,
        lastUpdated: Date? = nil
    ) {
        self.percentage = percentage.map { min(max($0, 0), 100) }
        self.chargingState = chargingState
        self.placement = placement
        self.lastUpdated = lastUpdated
    }

    /// Formatted percentage string (e.g. `"86%"` or `"—"` when unavailable).
    public var formattedPercentage: String {
        guard let percentage else { return "—" }
        return "\(percentage)%"
    }

    /// Normalized value in `0.0...1.0` suitable for hairline indicators.
    public var normalizedLevel: Double {
        guard let percentage else { return 0 }
        return Double(percentage) / 100.0
    }

    /// True when the component is below the specified low-battery threshold and not charging.
    public func isLow(threshold: Int = 20) -> Bool {
        guard let percentage else { return false }
        return percentage <= threshold && chargingState != .charging
    }
}

/// Complete battery state for Galaxy Buds2 Pro (Left earbud, Right earbud, and Charging Case).
public struct BudsBatteryState: Codable, Sendable, Equatable {
    public var left: BatteryComponent
    public var right: BatteryComponent
    public var chargingCase: BatteryComponent
    public var source: BatteryTelemetrySource

    public init(
        left: BatteryComponent = BatteryComponent(),
        right: BatteryComponent = BatteryComponent(),
        chargingCase: BatteryComponent = BatteryComponent(),
        source: BatteryTelemetrySource = .none
    ) {
        self.left = left
        self.right = right
        self.chargingCase = chargingCase
        self.source = source
    }

    /// Indicates whether at least one battery reading is available.
    public var hasAnyReading: Bool {
        left.percentage != nil || right.percentage != nil || chargingCase.percentage != nil
    }

    /// Indicates whether any component is actively charging.
    public var isAnyCharging: Bool {
        left.chargingState == .charging ||
        right.chargingState == .charging ||
        chargingCase.chargingState == .charging
    }

    /// Lowest available earbud percentage (used for concise summary indicators).
    public var lowestEarbudPercentage: Int? {
        [left.percentage, right.percentage].compactMap { $0 }.min()
    }
}
