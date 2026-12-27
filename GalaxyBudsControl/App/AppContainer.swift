//
//  AppContainer.swift
//  GalaxyBudsControl
//
//  Composition root assembling all Clean Architecture services and MVVM ViewModels
//  via protocol-based Dependency Injection.
//

import Foundation

/// Application-scoped dependency injection container.
@MainActor
public final class AppContainer {
    public let bluetoothService: BudsBluetoothServiceProtocol
    public let settingsStore: SettingsStoreProtocol
    public let notificationService: NotificationServiceProtocol
    public let haptics: HapticFeedbackProtocol

    public let sessionViewModel: BudsSessionViewModel
    public let diagnosticsViewModel: DeviceDiagnosticsViewModel
    public let settingsViewModel: SettingsViewModel

    public init(
        bluetoothService: BudsBluetoothServiceProtocol? = nil,
        settingsStore: SettingsStoreProtocol? = nil,
        notificationService: NotificationServiceProtocol? = nil,
        haptics: HapticFeedbackProtocol? = nil
    ) {
        let resolvedBluetooth = bluetoothService ?? CoreBluetoothService()
        let resolvedSettings = settingsStore ?? UserDefaultsSettingsStore()
        let resolvedNotifications = notificationService ?? LocalNotificationService()
        let resolvedHaptics = haptics ?? HapticEngine()

        self.bluetoothService = resolvedBluetooth
        self.settingsStore = resolvedSettings
        self.notificationService = resolvedNotifications
        self.haptics = resolvedHaptics

        let session = BudsSessionViewModel(
            bluetoothService: resolvedBluetooth,
            settingsStore: resolvedSettings,
            notificationService: resolvedNotifications,
            haptics: resolvedHaptics
        )
        self.sessionViewModel = session
        self.diagnosticsViewModel = DeviceDiagnosticsViewModel(session: session)
        self.settingsViewModel = SettingsViewModel(
            settingsStore: resolvedSettings,
            notificationService: resolvedNotifications,
            haptics: resolvedHaptics
        )
    }
}
