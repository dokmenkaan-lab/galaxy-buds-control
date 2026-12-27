//
//  SettingsViewModel.swift
//  GalaxyBudsControl
//
//  Presentation ViewModel for Settings covering strictly:
//  White / Black appearance, Auto reconnect, Notifications, and About.
//

import Foundation
import Observation

@MainActor
@Observable
public final class SettingsViewModel {
    public var appearanceMode: AppearanceMode {
        didSet {
            settingsStore.appearanceMode = appearanceMode
            haptics.trigger(.selection)
        }
    }

    public var autoReconnectEnabled: Bool {
        didSet {
            settingsStore.autoReconnectEnabled = autoReconnectEnabled
            haptics.trigger(.selection)
        }
    }

    public var notificationPreferences: NotificationPreferences {
        didSet {
            settingsStore.notificationPreferences = notificationPreferences
        }
    }

    public private(set) var notificationAuthStatus: NotificationAuthStatus = .notDetermined

    public var palette: MonochromePalette {
        MonochromePalette(mode: appearanceMode)
    }

    private let settingsStore: SettingsStoreProtocol
    private let notificationService: NotificationServiceProtocol
    private let haptics: HapticFeedbackProtocol

    public init(
        settingsStore: SettingsStoreProtocol,
        notificationService: NotificationServiceProtocol,
        haptics: HapticFeedbackProtocol
    ) {
        self.settingsStore = settingsStore
        self.notificationService = notificationService
        self.haptics = haptics
        self.appearanceMode = settingsStore.appearanceMode
        self.autoReconnectEnabled = settingsStore.autoReconnectEnabled
        self.notificationPreferences = settingsStore.notificationPreferences
    }

    public func refreshNotificationStatus() async {
        notificationAuthStatus = await notificationService.authorizationStatus()
    }

    public func setNotificationsEnabled(_ enabled: Bool) {
        haptics.trigger(.selection)
        if enabled {
            Task {
                let status = await notificationService.authorizationStatus()
                if status == .notDetermined {
                    let granted = await notificationService.requestAuthorization()
                    notificationAuthStatus = await notificationService.authorizationStatus()
                    notificationPreferences.isEnabled = granted
                } else {
                    notificationAuthStatus = status
                    notificationPreferences.isEnabled = (status == .authorized || status == .provisional)
                }
            }
        } else {
            notificationPreferences.isEnabled = false
        }
    }

    public func updateNotificationPreference(_ mutate: (inout NotificationPreferences) -> Void) {
        haptics.trigger(.selection)
        var updated = notificationPreferences
        mutate(&updated)
        notificationPreferences = updated
    }
}
