//
//  MacRootView.swift
//  GalaxyBudsControlMac
//
//  Pure White / Pure Black Apple-minimal macOS desktop shell with a hairline-divided
//  left navigation rail, generous centered detail pane, and spring-animated
//  ConnectionBottomSheet overlay. Zero boxed dashboard cards.
//

import AppKit
import GalaxyBudsControlCore
import SwiftUI

public enum MacNavigationSection: String, CaseIterable, Identifiable {
    case home = "Home"
    case controls = "Controls"
    case device = "Device"
    case settings = "Settings"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .home: return "earbuds"
        case .controls: return "slider.horizontal.3"
        case .device: return "cpu"
        case .settings: return "gearshape"
        }
    }
}

public struct MacRootView: View {
    let container: MacAppContainer
    @State private var selectedSection: MacNavigationSection = .home

    private var session: BudsSessionViewModel { container.sessionViewModel }
    private var diagnostics: DeviceDiagnosticsViewModel { container.diagnosticsViewModel }
    private var settings: SettingsViewModel { container.settingsViewModel }

    private var palette: MonochromePalette {
        MonochromePalette.palette(for: settings.appearanceMode)
    }

    public init(container: MacAppContainer) {
        self.container = container
    }

    public var body: some View {
        ZStack {
            HStack(spacing: 0) {
                sidebarRail
                    .frame(width: 216)

                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: 0.5)
                    .ignoresSafeArea()

                detailPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(palette.background.ignoresSafeArea())

            if session.isConnectionSheetPresented {
                ConnectionBottomSheet(session: session)
                    .zIndex(10)
            }
        }
        .monochromePalette(palette)
        .preferredColorScheme(settings.appearanceMode.colorScheme)
        .animation(Motion.sheetSpring, value: session.isConnectionSheetPresented)
        .onAppear {
            syncWindowAppearance(settings.appearanceMode)
        }
        .onChange(of: settings.appearanceMode) { _, newMode in
            syncWindowAppearance(newMode)
        }
    }

    // MARK: - Minimal Monochrome Sidebar Rail

    private var sidebarRail: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Galaxy Buds")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(palette.primary)
                Text("Control · macOS")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.tertiary)
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 22)

            HairlineDivider(leadingInset: 20, trailingInset: 20)
                .padding(.bottom, 14)

            VStack(spacing: 4) {
                ForEach(MacNavigationSection.allCases) { section in
                    let isSelected = selectedSection == section
                    Button {
                        withAnimation(Motion.controlSpring) {
                            selectedSection = section
                        }
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: section.symbolName)
                                .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                                .frame(width: 20)
                            Text(section.rawValue)
                                .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                            Spacer()
                        }
                        .foregroundStyle(isSelected ? palette.inversePrimary : palette.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isSelected ? palette.primary : .clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 12)
                }
            }

            Spacer()

            HairlineDivider(leadingInset: 20, trailingInset: 20)

            // Subtle bottom status & quick connect trigger
            Button {
                session.presentConnectionSheet()
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .fill(session.isConnected ? palette.connectedCheckmark : palette.tertiary)
                        .frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.displayDeviceName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.primary)
                            .lineLimit(1)
                        Text(session.connectionState.statusTitle)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(palette.background)
    }

    // MARK: - Centered Detail Pane

    @ViewBuilder
    private var detailPane: some View {
        ZStack {
            palette.background.ignoresSafeArea()

            Group {
                switch selectedSection {
                case .home:
                    HomeView(session: session)
                case .controls:
                    ControlsView(session: session)
                case .device:
                    DeviceView(session: session, diagnostics: diagnostics)
                case .settings:
                    SettingsView(settings: settings)
                }
            }
            .frame(maxWidth: 740, maxHeight: .infinity)
            .padding(.top, 8)
        }
    }

    private func syncWindowAppearance(_ mode: AppearanceMode) {
        let appearanceName: NSAppearance.Name = mode == .white ? .aqua : .darkAqua
        let bgColor: NSColor = mode == .white ? .white : .black
        for window in NSApplication.shared.windows {
            window.appearance = NSAppearance(named: appearanceName)
            window.backgroundColor = bgColor
            window.titlebarAppearsTransparent = true
        }
    }
}
