//
//  NotificationServiceProtocol.swift
//  GalaxyBudsControl
//
//  Domain abstraction for local UserNotifications authorization and event delivery.
//

import Foundation

/// Authorization state surfaced cleanly to the Settings screen.
public enum NotificationAuthStatus: String, Sendable, Equatable {
    case notDetermined
    case authorized
    case denied
    case provisional

    public var displayLabel: String {
        switch self {
        case .notDetermined:
            return "Not Requested"
        case .authorized:
            return "Allowed"
        case .denied:
            return "Denied in Settings"
        case .provisional:
            return "Provisional"
        }
    }
}

/// Main-actor service contract for requesting permission and posting local notifications.
@MainActor
public protocol NotificationServiceProtocol: AnyObject {
    /// Configures the `UNUserNotificationCenter` delegate for foreground presentation.
    func configure()

    /// Fetches the current iOS notification authorization status.
    func authorizationStatus() async -> NotificationAuthStatus

    /// Requests alert and sound notification permissions from iOS.
    @discardableResult
    func requestAuthorization() async -> Bool

    /// Posts a local notification if permitted by both iOS and the user's preferences.
    func post(event: BudsNotificationEvent, preferences: NotificationPreferences) async
}
