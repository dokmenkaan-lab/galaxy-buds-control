//
//  MacBudsControlApp.swift
//  GalaxyBudsControlMac
//
//  Native macOS 14+ application entry point featuring a full Apple-minimal
//  desktop window and live Menu Bar companion.
//

import AppKit
import GalaxyBudsControlCore
import SwiftUI

@main
public struct MacBudsControlApp: App {
    @State private var container = MacAppContainer()

    public init() {}

    public var body: some Scene {
        WindowGroup("Galaxy Buds Control", id: "main") {
            MacRootView(container: container)
                .frame(minWidth: 780, minHeight: 580)
                .task {
                    container.sessionViewModel.start()
                }
        }
        .defaultSize(width: 940, height: 700)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Connect Earbuds…") {
                    container.sessionViewModel.presentConnectionSheet()
                }
                .keyboardShortcut("k", modifiers: [.command])

                Button("Refresh Telemetry") {
                    container.sessionViewModel.refreshTelemetry()
                }
                .keyboardShortcut("r", modifiers: [.command])
            }
        }

        MenuBarExtra("Galaxy Buds Control", systemImage: "earbuds") {
            MacMenuBarView(container: container)
        }
        .menuBarExtraStyle(.window)
    }
}
