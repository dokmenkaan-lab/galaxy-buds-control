//
//  BatteryChargingInference.swift
//  GalaxyBudsControl
//
//  Combines explicit Bluetooth BAS v1.1 (0x2BED) charging flags, Samsung protocol
//  charging bitmasks, and battery-delta trend inference for reliable charging state telemetry.
//

import Foundation

/// Tracks per-component battery levels and decodes charging states across BLE channels.
public struct BatteryChargingTracker: Sendable {
    private var previousLevels: [String: Int] = [:]
    private var lastChargingStates: [String: ChargingState] = [:]

    public init() {}

    /// Resets tracked history on peripheral disconnect.
    public mutating func reset() {
        previousLevels.removeAll()
        lastChargingStates.removeAll()
    }

    /// Decodes Bluetooth SIG Battery Level Status (`0x2BED`, BAS v1.1) power state bits.
    ///
    /// Format (Bluetooth BAS 1.1 Section 3.2):
    /// - Byte 0: Flags
    /// - Bytes 1...2 (little-endian UInt16): Power State
    ///   - Bits 2...3: Wired External Power Source (`0b01` = connected)
    ///   - Bits 4...5: Wireless External Power Source (`0b01` = connected)
    ///   - Bits 6...7: Battery Charge State (`0b01` = charging, `0b10` = discharging active, `0b11` = discharging inactive)
    public static func decodeBatteryLevelStatus(_ data: Data, currentLevel: Int?) -> ChargingState? {
        guard data.count >= 3 else { return nil }
        let bytes = [UInt8](data)
        let powerState = UInt16(bytes[1]) | (UInt16(bytes[2]) << 8)

        let chargeStateBits = (powerState >> 6) & 0x03
        let wiredConnected = ((powerState >> 2) & 0x03) == 0x01
        let wirelessConnected = ((powerState >> 4) & 0x03) == 0x01
        let externalPower = wiredConnected || wirelessConnected

        switch chargeStateBits {
        case 0x01:
            return currentLevel == 100 ? .fullyCharged : .charging
        case 0x02, 0x03:
            if externalPower && currentLevel == 100 {
                return .fullyCharged
            }
            return .discharging
        default:
            if externalPower {
                return currentLevel == 100 ? .fullyCharged : .charging
            }
            return nil
        }
    }

    /// Updates a battery component using either an explicit charging state or a trend inferred
    /// from successive percentage readings when only `0x2A19` / advertisement telemetry is present.
    public mutating func resolvedChargingState(
        componentKey: String,
        newLevel: Int?,
        explicitState: ChargingState?
    ) -> ChargingState {
        defer {
            if let newLevel {
                previousLevels[componentKey] = newLevel
            }
        }

        if let explicitState, explicitState != .unknown {
            let normalized: ChargingState = (explicitState == .charging && newLevel == 100) ? .fullyCharged : explicitState
            lastChargingStates[componentKey] = normalized
            return normalized
        }

        guard let newLevel else {
            return lastChargingStates[componentKey] ?? .unknown
        }

        if let previous = previousLevels[componentKey] {
            if newLevel > previous {
                let state: ChargingState = newLevel == 100 ? .fullyCharged : .charging
                lastChargingStates[componentKey] = state
                return state
            } else if newLevel < previous {
                lastChargingStates[componentKey] = .discharging
                return .discharging
            } else if newLevel == 100, lastChargingStates[componentKey] == .charging {
                lastChargingStates[componentKey] = .fullyCharged
                return .fullyCharged
            }
        }

        return lastChargingStates[componentKey] ?? .unknown
    }
}
