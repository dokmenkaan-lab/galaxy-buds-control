//
//  MacMenuBarView.swift
//  GalaxyBudsControlMac
//
//  Minimalist Pure White / Pure Black macOS Menu Bar popover offering instant
//  battery readouts and one-click ANC / Ambient / Adaptive / Off switching.
//

import AppKit
import GalaxyBudsControlCore
import SwiftUI

public struct MacMenuBarView: View {
    let container: MacAppContainer
    @Environment(\.openWindow) private var openWindow

    private var session: BudsSessionViewModel { container.sessionViewModel }
    private var settings: SettingsViewModel { container.settingsViewModel }
    private var palette: MonochromePalette { MonochromePalette.palette(for: settings.appearanceMode) }

    public init(container: MacAppContainer) {
        self.container = container
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.displayDeviceName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.primary)
                        .lineLimit(1)
                    Text(session.connectionState.statusTitle)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.secondary)
                }
                Spacer()
                Circle()
                    .fill(session.isConnected ? palette.connectedCheckmark : palette.tertiary)
                    .frame(width: 8, height: 8)
            }

            HairlineDivider()

            HStack(spacing: 0) {
                miniBattery("Left", session.battery.left)
                Rectangle().fill(palette.hairline).frame(width: 0.5, height: 28)
                miniBattery("Right", session.battery.right)
                Rectangle().fill(palette.hairline).frame(width: 0.5, height: 28)
                miniBattery("Case", session.battery.chargingCase)
            }

            if session.isConnected {
                HairlineDivider()

                VStack(alignment: .leading, spacing: 8) {
                    Text("LISTENING MODE")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(palette.secondary)

                    MonochromeSegmentedControl(
                        options: session.capabilities.supportedListeningModes,
                        selection: session.controls.listeningMode,
                        title: { $0.shortTitle },
                        onSelect: { mode in
                            session.setListeningMode(mode)
                        }
                    )
                    .disabled(!session.canSendCommands)
                }
            }

            HairlineDivider()

            HStack(spacing: 10) {
                Button(session.isConnected ? "Open App" : "Connect…") {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                    if !session.isConnected {
                        session.presentConnectionSheet()
                    }
                }
                .buttonStyle(MonochromePrimaryButtonStyle())

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(MonochromeSecondaryButtonStyle())
                .frame(width: 78)
            }
        }
        .padding(16)
        .frame(width: 300)
        .background(palette.background)
        .monochromePalette(palette)
        .preferredColorScheme(settings.appearanceMode.colorScheme)
    }

    private func miniBattery(_ label: String, _ component: BatteryComponent) -> some View {
        VStack(spacing: 2) {
            Text(component.formattedPercentage)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(component.percentage == nil ? palette.tertiary : palette.primary)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(palette.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
