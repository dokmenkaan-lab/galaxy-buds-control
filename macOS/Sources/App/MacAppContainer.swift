//
//  MacAppContainer.swift
//  GalaxyBudsControlMac
//
//  Composition root wiring the macOS RFCOMM + BLE hybrid transport into the
//  shared Clean Architecture MVVM ViewModels.
//

import Foundation
import GalaxyBudsControlCore

@MainActor
public final class MacAppContainer {
    public let bluetoothService: BudsBluetoothServiceProtocol
    public let settingsStore: SettingsStoreProtocol
    public let notificationService: NotificationServiceProtocol
    public let haptics: HapticFeedbackProtocol

    public let sessionViewModel: BudsSessionViewModel
    public let diagnosticsViewModel: DeviceDiagnosticsViewModel
    public let settingsViewModel: SettingsViewModel

    public init() {
        let bluetooth = MacHybridBluetoothService()
        let settings = UserDefaultsSettingsStore()
        let notifications = LocalNotificationService()
        let hapticsEngine = HapticEngine()

        self.bluetoothService = bluetooth
        self.settingsStore = settings
        self.notificationService = notifications
        self.haptics = hapticsEngine

        let session = BudsSessionViewModel(
            bluetoothService: bluetooth,
            settingsStore: settings,
            notificationService: notifications,
            haptics: hapticsEngine
        )
        self.sessionViewModel = session
        self.diagnosticsViewModel = DeviceDiagnosticsViewModel(session: session)
        self.settingsViewModel = SettingsViewModel(
            settingsStore: settings,
            notificationService: notifications,
            haptics: hapticsEngine
        )
    }
}
