// swift-tools-version: 6.0
//
//  Package.swift
//  GalaxyBudsControl
//
//  Native macOS 14+ universal (Apple Silicon + Intel) build manifest sharing
//  the exact Domain, Protocol, DesignSystem, ViewModels, and SwiftUI Views
//  with the iOS application while adding native IOBluetooth Classic RFCOMM/SPP
//  support for all 10 Samsung Galaxy Buds models.
//

import PackageDescription

let package = Package(
    name: "GalaxyBudsControlMac",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "GalaxyBudsControlCore",
            targets: ["GalaxyBudsControlCore"]
        ),
        .executable(
            name: "GalaxyBudsControl",
            targets: ["GalaxyBudsControlMac"]
        )
    ],
    targets: [
        .target(
            name: "GalaxyBudsControlCore",
            path: "GalaxyBudsControl",
            exclude: [
                "App",
                "Info.plist",
                "Resources"
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ],
            linkerSettings: [
                .linkedFramework("CoreBluetooth"),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .executableTarget(
            name: "GalaxyBudsControlMac",
            dependencies: ["GalaxyBudsControlCore"],
            path: "macOS/Sources",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ],
            linkerSettings: [
                .linkedFramework("IOBluetooth"),
                .linkedFramework("CoreBluetooth"),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .testTarget(
            name: "GalaxyBudsControlMacTests",
            dependencies: ["GalaxyBudsControlCore"],
            path: "macOS/Tests",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
