//
//  RootView.swift
//  GalaxyBudsControl
//
//  Root monochrome tab navigation hosting Home, Controls, Device, and Settings,
//  plus the signature animated ConnectionBottomSheet presentation overlay.
//

import SwiftUI
import UIKit

/// Top-level application tab destinations.
public enum AppTab: Int, Hashable, Sendable {
    case home
    case controls
    case device
    case settings
}

public struct RootView: View {
    private let container: AppContainer
    private let session: BudsSessionViewModel
    private let settings: SettingsViewModel
    @State private var selectedTab: AppTab = .home

    public init(container: AppContainer) {
        self.container = container
        self.session = container.sessionViewModel
        self.settings = container.settingsViewModel
    }

    public var body: some View {
        let palette = settings.palette

        ZStack {
            TabView(selection: $selectedTab) {
                HomeView(session: container.sessionViewModel)
                    .toolbarBackground(palette.background, for: .tabBar)
                    .toolbarBackground(.visible, for: .tabBar)
                    .tabItem {
                        Label("Home", systemImage: "earbuds")
                    }
                    .tag(AppTab.home)

                ControlsView(session: container.sessionViewModel)
                    .toolbarBackground(palette.background, for: .tabBar)
                    .toolbarBackground(.visible, for: .tabBar)
                    .tabItem {
                        Label("Controls", systemImage: "slider.horizontal.3")
                    }
                    .tag(AppTab.controls)

                DeviceView(
                    session: container.sessionViewModel,
                    diagnostics: container.diagnosticsViewModel
                )
                .toolbarBackground(palette.background, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
                .tabItem {
                    Label("Device", systemImage: "cpu")
                }
                .tag(AppTab.device)

                SettingsView(settings: container.settingsViewModel)
                    .toolbarBackground(palette.background, for: .tabBar)
                    .toolbarBackground(.visible, for: .tabBar)
                    .tabItem {
                        Label("Settings", systemImage: "gearshape")
                    }
                    .tag(AppTab.settings)
            }
            .tint(palette.primary)

            // Signature animated Galaxy Buds2 Pro Connection Bottom Sheet overlay
            if session.isConnectionSheetPresented {
                ConnectionBottomSheet(session: container.sessionViewModel)
                    .zIndex(10)
            }
        }
        .animation(Motion.sheetSpring, value: session.isConnectionSheetPresented)
        .environment(\.monochromePalette, palette)
        .preferredColorScheme(settings.appearanceMode.colorScheme)
        .onAppear {
            configureTabBarAppearance(for: settings.appearanceMode)
        }
        .onChange(of: settings.appearanceMode) { _, newMode in
            configureTabBarAppearance(for: newMode)
        }
    }

    /// Configures UITabBar chrome to strictly pure White (#FFFFFF) or pure Black (#000000)
    /// with crisp neutral grayscale inactive icons and a thin hairline top separator.
    private func configureTabBarAppearance(for mode: AppearanceMode) {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()

        let bgColor: UIColor = mode == .white ? .white : .black
        let selectedColor: UIColor = mode == .white ? .black : .white
        let unselectedColor: UIColor = mode == .white
            ? UIColor(white: 0.56, alpha: 1.0)
            : UIColor(white: 0.45, alpha: 1.0)
        let separatorColor: UIColor = mode == .white
            ? UIColor.black.withAlphaComponent(0.10)
            : UIColor.white.withAlphaComponent(0.14)

        appearance.backgroundColor = bgColor
        appearance.shadowColor = separatorColor

        let itemAppearance = UITabBarItemAppearance()
        itemAppearance.normal.iconColor = unselectedColor
        itemAppearance.normal.titleTextAttributes = [.foregroundColor: unselectedColor]
        itemAppearance.selected.iconColor = selectedColor
        itemAppearance.selected.titleTextAttributes = [.foregroundColor: selectedColor]

        appearance.stackedLayoutAppearance = itemAppearance
        appearance.inlineLayoutAppearance = itemAppearance
        appearance.compactInlineLayoutAppearance = itemAppearance

        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }
}
