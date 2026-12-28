//
//  UserDefaultsSettingsStore.swift
//  GalaxyBudsControl
//
//  UserDefaults-backed persistence store for monochrome appearance, auto-reconnect,
//  notification preferences, remembered peripheral UUID, and applied Buds2 Pro controls.
//

import Foundation

/// Concrete `SettingsStoreProtocol` backed by `UserDefaults`.
@MainActor
public final class UserDefaultsSettingsStore: SettingsStoreProtocol {
    private enum Keys {
        static let appearanceMode = "gbc.appearanceMode"
        static let autoReconnect = "gbc.autoReconnect"
        static let notificationPreferences = "gbc.notificationPreferences"
        static let lastPeripheralID = "gbc.lastPeripheralID"
        static let knownPeripheralIDs = "gbc.knownPeripheralIDs"
        static let lastDeviceName = "gbc.lastDeviceName"
        static let lastModel = "gbc.lastModel"
        static let controlStatePrefix = "gbc.controlState."
    }

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var appearanceMode: AppearanceMode {
        get {
            guard let raw = defaults.string(forKey: Keys.appearanceMode),
                  let mode = AppearanceMode(rawValue: raw) else {
                return .white
            }
            return mode
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.appearanceMode)
        }
    }

    public var autoReconnectEnabled: Bool {
        get {
            if defaults.object(forKey: Keys.autoReconnect) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.autoReconnect)
        }
        set {
            defaults.set(newValue, forKey: Keys.autoReconnect)
        }
    }

    public var notificationPreferences: NotificationPreferences {
        get {
            guard let data = defaults.data(forKey: Keys.notificationPreferences),
                  let decoded = try? decoder.decode(NotificationPreferences.self, from: data) else {
                return NotificationPreferences()
            }
            return decoded
        }
        set {
            if let data = try? encoder.encode(newValue) {
                defaults.set(data, forKey: Keys.notificationPreferences)
            }
        }
    }

    public var lastConnectedPeripheralID: UUID? {
        get {
            guard let raw = defaults.string(forKey: Keys.lastPeripheralID) else { return nil }
            return UUID(uuidString: raw)
        }
        set {
            if let newValue {
                defaults.set(newValue.uuidString, forKey: Keys.lastPeripheralID)
                rememberPeripheralID(newValue)
            } else {
                defaults.removeObject(forKey: Keys.lastPeripheralID)
            }
        }
    }

    public var knownPeripheralIDs: [UUID] {
        var result: [UUID] = []
        if let rawList = defaults.stringArray(forKey: Keys.knownPeripheralIDs) {
            for str in rawList {
                if let uuid = UUID(uuidString: str), !result.contains(uuid) {
                    result.append(uuid)
                }
            }
        }
        if let last = lastConnectedPeripheralID, !result.contains(last) {
            result.insert(last, at: 0)
        }
        return result
    }

    public func rememberPeripheralID(_ id: UUID) {
        var list = defaults.stringArray(forKey: Keys.knownPeripheralIDs) ?? []
        list.removeAll { $0 == id.uuidString }
        list.insert(id.uuidString, at: 0)
        if list.count > 6 {
            list = Array(list.prefix(6))
        }
        defaults.set(list, forKey: Keys.knownPeripheralIDs)
    }

    public var lastConnectedDeviceName: String? {
        get {
            defaults.string(forKey: Keys.lastDeviceName)
        }
        set {
            if let newValue {
                defaults.set(newValue, forKey: Keys.lastDeviceName)
            } else {
                defaults.removeObject(forKey: Keys.lastDeviceName)
            }
        }
    }

    public var lastConnectedModel: GalaxyBudsModel? {
        get {
            guard let raw = defaults.string(forKey: Keys.lastModel) else { return nil }
            return GalaxyBudsModel(rawValue: raw)
        }
        set {
            if let newValue {
                defaults.set(newValue.rawValue, forKey: Keys.lastModel)
            } else {
                defaults.removeObject(forKey: Keys.lastModel)
            }
        }
    }

    public func loadControlState(for peripheralID: UUID) -> BudsControlState? {
        guard let data = defaults.data(forKey: Keys.controlStatePrefix + peripheralID.uuidString) else {
            return nil
        }
        return try? decoder.decode(BudsControlState.self, from: data)
    }

    public func saveControlState(_ state: BudsControlState, for peripheralID: UUID) {
        if let data = try? encoder.encode(state) {
            defaults.set(data, forKey: Keys.controlStatePrefix + peripheralID.uuidString)
        }
    }

    public func forgetDevice(peripheralID: UUID?) {
        if let peripheralID {
            defaults.removeObject(forKey: Keys.controlStatePrefix + peripheralID.uuidString)
        }
        for id in knownPeripheralIDs {
            defaults.removeObject(forKey: Keys.controlStatePrefix + id.uuidString)
        }
        defaults.removeObject(forKey: Keys.knownPeripheralIDs)
        lastConnectedPeripheralID = nil
        lastConnectedDeviceName = nil
    }
}
