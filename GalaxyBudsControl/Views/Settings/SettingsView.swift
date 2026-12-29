//
//  SettingsView.swift
//  GalaxyBudsControl
//
//  Strictly minimal Settings screen containing only the four specified sections:
//  White / Black appearance, Auto reconnect, Notifications, and About.
//

import SwiftUI
#if os(iOS)
import UIKit
#endif

public struct SettingsView: View {
    @Environment(\.monochromePalette) private var palette
    @Environment(\.openURL) private var openURL
    @Bindable var settings: SettingsViewModel

    public init(settings: SettingsViewModel) {
        self._settings = Bindable(wrappedValue: settings)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Settings")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(palette.primary)
                        .padding(.top, 12)
                        .padding(.bottom, 26)
                        .padding(.horizontal, LayoutMetrics.horizontalPadding)

                    // 1. White / Black Appearance
                    appearanceSection
                        .padding(.bottom, LayoutMetrics.sectionSpacing)

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                        .padding(.bottom, LayoutMetrics.sectionSpacing)

                    // 2. Auto Reconnect
                    autoReconnectSection
                        .padding(.bottom, LayoutMetrics.sectionSpacing)

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                        .padding(.bottom, LayoutMetrics.sectionSpacing)

                    // 3. Notifications
                    notificationsSection
                        .padding(.bottom, LayoutMetrics.sectionSpacing)

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                        .padding(.bottom, LayoutMetrics.sectionSpacing)

                    // 4. About
                    aboutSection
                        .padding(.bottom, 44)
                }
            }
            .scrollIndicators(.hidden)
            .background(palette.background.ignoresSafeArea())
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
            .task {
                await settings.refreshNotificationStatus()
            }
        }
    }

    // MARK: - 1. White / Black Appearance

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            MinimalSectionHeader(
                "Appearance",
                trailing: settings.appearanceMode.displayName
            )

            MonochromeSegmentedControl(
                options: AppearanceMode.allCases,
                selection: settings.appearanceMode,
                title: { $0.displayName },
                symbol: { $0.symbolName },
                onSelect: { mode in
                    settings.appearanceMode = mode
                }
            )
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
        }
    }

    // MARK: - 2. Auto Reconnect

    private var autoReconnectSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            MinimalSectionHeader("Connection")

            Toggle(isOn: $settings.autoReconnectEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Auto Reconnect")
                        .font(.system(size: 16))
                        .foregroundStyle(palette.primary)
                    Text("Automatically restore the BLE link to your last paired Galaxy Buds")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.secondary)
                }
            }
            .toggleStyle(MonochromeToggleStyle())
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
            .padding(.vertical, 12)
        }
    }

    // MARK: - 3. Notifications

    private var notificationsSection: some View {
        let prefs = settings.notificationPreferences

        return VStack(alignment: .leading, spacing: 0) {
            MinimalSectionHeader(
                "Notifications",
                trailing: settings.notificationAuthStatus.displayLabel
            )

            Toggle(
                isOn: Binding(
                    get: { prefs.isEnabled },
                    set: { settings.setNotificationsEnabled($0) }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Allow Notifications")
                        .font(.system(size: 16))
                        .foregroundStyle(palette.primary)
                    Text("Connection, low battery, and charging alerts")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.secondary)
                }
            }
            .toggleStyle(MonochromeToggleStyle())
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
            .padding(.vertical, 12)

            if settings.notificationAuthStatus == .denied {
                #if os(iOS)
                Button("Open iOS Notification Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                .buttonStyle(MonochromeSecondaryButtonStyle())
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .padding(.top, 8)
                #elseif os(macOS)
                Button("Open macOS Notification Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                        openURL(url)
                    }
                }
                .buttonStyle(MonochromeSecondaryButtonStyle())
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .padding(.top, 8)
                #endif
            }

            if prefs.isEnabled {
                VStack(spacing: 0) {
                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                    notificationToggleRow(
                        "Connected",
                        isOn: Binding(
                            get: { prefs.notifyOnConnected },
                            set: { val in settings.updateNotificationPreference { $0.notifyOnConnected = val } }
                        )
                    )

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                    notificationToggleRow(
                        "Disconnected",
                        isOn: Binding(
                            get: { prefs.notifyOnDisconnected },
                            set: { val in settings.updateNotificationPreference { $0.notifyOnDisconnected = val } }
                        )
                    )

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                    notificationToggleRow(
                        "Low Battery (\(prefs.lowBatteryThreshold)%)",
                        isOn: Binding(
                            get: { prefs.notifyOnLowBattery },
                            set: { val in settings.updateNotificationPreference { $0.notifyOnLowBattery = val } }
                        )
                    )

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                    notificationToggleRow(
                        "Charging Started",
                        isOn: Binding(
                            get: { prefs.notifyOnChargingStarted },
                            set: { val in settings.updateNotificationPreference { $0.notifyOnChargingStarted = val } }
                        )
                    )

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                    notificationToggleRow(
                        "Charging Completed",
                        isOn: Binding(
                            get: { prefs.notifyOnChargingCompleted },
                            set: { val in settings.updateNotificationPreference { $0.notifyOnChargingCompleted = val } }
                        )
                    )
                }
                .transition(.opacity)
            }
        }
        .animation(Motion.controlSpring, value: prefs.isEnabled)
    }

    private func notificationToggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(.system(size: 16))
                .foregroundStyle(palette.primary)
        }
        .toggleStyle(MonochromeToggleStyle())
        .padding(.horizontal, LayoutMetrics.horizontalPadding)
        .padding(.vertical, 13)
    }

    // MARK: - 4. About

    private var aboutSection: some View {
        let shortVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.2"
        return VStack(alignment: .leading, spacing: 0) {
            MinimalSectionHeader("About")

            NavigationLink {
                AboutView()
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("About Galaxy Buds Control")
                            .font(.system(size: 16))
                            .foregroundStyle(palette.primary)
                        Text("Version \(shortVersion) · Bluetooth Protocol & Details")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.tertiary)
                }
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .padding(.vertical, LayoutMetrics.rowVerticalPadding)
                .contentShape(Rectangle())
            }
            .buttonStyle(MonochromeRowButtonStyle())
        }
    }
}
