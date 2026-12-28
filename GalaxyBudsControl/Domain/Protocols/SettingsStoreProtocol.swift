//
//  SettingsStoreProtocol.swift
//  GalaxyBudsControl
//
//  Persistence contract for appearance, auto-reconnect, notification preferences,
//  remembered peripheral UUID, and locally tracked Galaxy Buds2 Pro control state.
//

import Foundation

/// Abstraction over local settings storage supporting clean dependency injection and unit tests.
@MainActor
public protocol SettingsStoreProtocol: AnyObject {
    var appearanceMode: AppearanceMode { get set }
    var autoReconnectEnabled: Bool { get set }
    var notificationPreferences: NotificationPreferences { get set }
    var lastConnectedPeripheralID: UUID? { get set }
    var knownPeripheralIDs: [UUID] { get }
    var lastConnectedDeviceName: String? { get set }
    var lastConnectedModel: GalaxyBudsModel? { get set }

    /// Records a peripheral UUID (left or right earbud LE identity) for automatic reconnection.
    func rememberPeripheralID(_ id: UUID)

    /// Loads the last applied control state for a specific peripheral UUID.
    func loadControlState(for peripheralID: UUID) -> BudsControlState?

    /// Persists the control state for a specific peripheral UUID (used because BLE GATT is write-only for settings on iOS).
    func saveControlState(_ state: BudsControlState, for peripheralID: UUID)

    /// Removes remembered peripheral identity and cached settings.
    func forgetDevice(peripheralID: UUID?)
}
