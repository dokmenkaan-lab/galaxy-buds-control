//
//  LocalNotificationService.swift
//  GalaxyBudsControl
//
//  Manages iOS UserNotifications permissions and local alert delivery for
//  connected, disconnected, low battery, charging started, and charging completed events.
//

import Foundation
import UserNotifications

/// Production `UNUserNotificationCenter` implementation of `NotificationServiceProtocol`.
@MainActor
public final class LocalNotificationService: NSObject, NotificationServiceProtocol {
    private let center: UNUserNotificationCenter?

    public init(center: UNUserNotificationCenter? = nil) {
        if let center {
            self.center = center
        } else {
            #if os(macOS)
            self.center = Bundle.main.bundleURL.pathExtension == "app"
                ? UNUserNotificationCenter.current()
                : nil
            #else
            self.center = UNUserNotificationCenter.current()
            #endif
        }
        super.init()
    }

    public func configure() {
        center?.delegate = self
    }

    public func authorizationStatus() async -> NotificationAuthStatus {
        guard let center else { return .notDetermined }
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return .notDetermined
        case .authorized, .ephemeral:
            return .authorized
        case .provisional:
            return .provisional
        case .denied:
            return .denied
        @unknown default:
            return .denied
        }
    }

    @discardableResult
    public func requestAuthorization() async -> Bool {
        guard let center else { return false }
        do {
            return try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    public func post(event: BudsNotificationEvent, preferences: NotificationPreferences) async {
        guard let center else { return }
        guard preferences.isEnabled else { return }
        guard shouldDeliver(event: event, preferences: preferences) else { return }

        let status = await authorizationStatus()
        guard status == .authorized || status == .provisional else { return }

        let content = UNMutableNotificationContent()
        content.title = event.title
        content.body = event.body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "\(event.identifier).\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        )

        try? await center.add(request)
    }

    private func shouldDeliver(event: BudsNotificationEvent, preferences: NotificationPreferences) -> Bool {
        switch event {
        case .connected:
            return preferences.notifyOnConnected
        case .disconnected:
            return preferences.notifyOnDisconnected
        case .lowBattery:
            return preferences.notifyOnLowBattery
        case .chargingStarted:
            return preferences.notifyOnChargingStarted
        case .chargingCompleted:
            return preferences.notifyOnChargingCompleted
        }
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension LocalNotificationService: UNUserNotificationCenterDelegate {
    /// Displays notifications cleanly even while the app is open in the foreground.
    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
