//
//  AppearanceMode.swift
//  GalaxyBudsControl
//
//  Defines the two permitted monochrome visual themes: White Mode and Black Mode.
//

import SwiftUI

/// Strictly defines the application's two monochrome appearance modes.
/// No chromatic accent colors or alternative themes are permitted.
public enum AppearanceMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case white
    case black

    public var id: String { rawValue }

    /// Display label presented in Settings.
    public var displayName: String {
        switch self {
        case .white:
            return "White"
        case .black:
            return "Black"
        }
    }

    /// Maps the appearance mode to SwiftUI's preferred `ColorScheme`.
    public var colorScheme: ColorScheme {
        switch self {
        case .white:
            return .light
        case .black:
            return .dark
        }
    }

    /// Minimal SF Symbol representing each monochrome appearance.
    public var symbolName: String {
        switch self {
        case .white:
            return "sun.max"
        case .black:
            return "moon"
        }
    }
}
