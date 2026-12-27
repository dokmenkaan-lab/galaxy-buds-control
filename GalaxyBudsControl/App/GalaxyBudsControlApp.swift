//
//  GalaxyBudsControlApp.swift
//  GalaxyBudsControl
//
//  Application entry point initializing the DI container, BLE lifecycle,
//  and foreground scene restoration.
//

import SwiftUI

@main
public struct GalaxyBudsControlApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var container = AppContainer()

    public init() {}

    public var body: some Scene {
        WindowGroup {
            RootView(container: container)
                .task {
                    container.sessionViewModel.start()
                }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                container.sessionViewModel.handleSceneDidBecomeActive()
            }
        }
    }
}
