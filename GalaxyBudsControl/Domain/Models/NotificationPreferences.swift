//
//  NotificationPreferences.swift
//  GalaxyBudsControl
//
//  User preferences for local notifications across connection, battery, and charging events.
//

import Foundation

/// Persisted user configuration governing local notification delivery.
public struct NotificationPreferences: Codable, Sendable, Equatable {
    public var isEnabled: Bool
    public var notifyOnConnected: Bool
    public var notifyOnDisconnected: Bool
    public var notifyOnLowBattery: Bool
    public var notifyOnChargingStarted: Bool
    public var notifyOnChargingCompleted: Bool
    public var lowBatteryThreshold: Int

    public init(
        isEnabled: Bool = true,
        notifyOnConnected: Bool = true,
        notifyOnDisconnected: Bool = true,
        notifyOnLowBattery: Bool = true,
        notifyOnChargingStarted: Bool = true,
        notifyOnChargingCompleted: Bool = true,
        lowBatteryThreshold: Int = 20
    ) {
        self.isEnabled = isEnabled
        self.notifyOnConnected = notifyOnConnected
        self.notifyOnDisconnected = notifyOnDisconnected
        self.notifyOnLowBattery = notifyOnLowBattery
        self.notifyOnChargingStarted = notifyOnChargingStarted
        self.notifyOnChargingCompleted = notifyOnChargingCompleted
        self.lowBatteryThreshold = lowBatteryThreshold
    }
}

/// High-level notification event dispatched by the session coordinator.
public enum BudsNotificationEvent: Sendable, Equatable {
    case connected(deviceName: String)
    case disconnected(deviceName: String)
    case lowBattery(componentName: String, percentage: Int)
    case chargingStarted(componentName: String, percentage: Int?)
    case chargingCompleted(componentName: String)

    public var identifier: String {
        switch self {
        case .connected:
            return "com.galaxybudscontrol.event.connected"
        case .disconnected:
            return "com.galaxybudscontrol.event.disconnected"
        case .lowBattery(let componentName, _):
            return "com.galaxybudscontrol.event.lowBattery.\(componentName.lowercased())"
        case .chargingStarted(let componentName, _):
            return "com.galaxybudscontrol.event.chargingStarted.\(componentName.lowercased())"
        case .chargingCompleted(let componentName):
            return "com.galaxybudscontrol.event.chargingCompleted.\(componentName.lowercased())"
        }
    }

    public var title: String {
        switch self {
        case .connected(let deviceName):
            return "\(deviceName) Connected"
        case .disconnected(let deviceName):
            return "\(deviceName) Disconnected"
        case .lowBattery(let componentName, let percentage):
            return "Low Battery — \(componentName) (\(percentage)%)"
        case .chargingStarted(let componentName, _):
            return "Charging Started"
        case .chargingCompleted(let componentName):
            return "\(componentName) Fully Charged"
        }
    }

    public var body: String {
        switch self {
        case .connected:
            return "Direct BLE control link is active."
        case .disconnected:
            return "Bluetooth Low Energy connection closed."
        case .lowBattery(let componentName, let percentage):
            return "\(componentName) is at \(percentage)%. Place in the charging case soon."
        case .chargingStarted(let componentName, let percentage):
            if let percentage {
                return "\(componentName) began charging at \(percentage)%."
            }
            return "\(componentName) began charging."
        case .chargingCompleted(let componentName):
            return "\(componentName) has reached 100% charge."
        }
    }
}
