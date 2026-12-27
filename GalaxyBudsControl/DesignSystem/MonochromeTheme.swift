//
//  MonochromeTheme.swift
//  GalaxyBudsControl
//
//  Strictly enforces the White and Black monochrome visual system inspired by
//  Apple Human Interface Design. Zero chromatic themes or accent colors.
//

import SwiftUI

/// Immutable monochrome color palette resolved exclusively from `AppearanceMode`.
public struct MonochromePalette: Sendable, Equatable {
    public let mode: AppearanceMode

    /// Primary canvas background (`#FFFFFF` in White Mode, `#000000` in Black Mode).
    public var background: Color {
        mode == .white ? Color(white: 1.0) : Color(white: 0.0)
    }

    /// Elevated sheet surface for the signature connection popup.
    public var sheetBackground: Color {
        mode == .white ? Color(white: 1.0) : Color(white: 0.06)
    }

    /// Primary high-contrast foreground text and icons.
    public var primary: Color {
        mode == .white ? Color(white: 0.0) : Color(white: 1.0)
    }

    /// Secondary descriptive labels and metadata.
    public var secondary: Color {
        mode == .white ? Color(white: 0.43) : Color(white: 0.56)
    }

    /// Tertiary captions, hints, and inactive icons.
    public var tertiary: Color {
        mode == .white ? Color(white: 0.68) : Color(white: 0.34)
    }

    /// Crisp hairline separator color.
    public var hairline: Color {
        mode == .white ? Color.black.opacity(0.10) : Color.white.opacity(0.14)
    }

    /// Subtle interactive control track fill (segmented controls, switch off-track).
    public var controlTrack: Color {
        mode == .white ? Color.black.opacity(0.06) : Color.white.opacity(0.11)
    }

    /// Subtle pressed highlight fill for full-width rows.
    public var rowHighlight: Color {
        mode == .white ? Color.black.opacity(0.04) : Color.white.opacity(0.06)
    }

    /// Inverted foreground color rendered atop a `primary` fill.
    public var inversePrimary: Color {
        mode == .white ? Color(white: 1.0) : Color(white: 0.0)
    }

    /// Backdrop scrim behind the custom bottom connection sheet.
    public var scrim: Color {
        mode == .white ? Color.black.opacity(0.28) : Color.black.opacity(0.68)
    }

    /// Semantic Apple-style green reserved exclusively for the "Connected" checkmark transition
    /// inside the connection sheet, per specification.
    public var connectedCheckmark: Color {
        Color(red: 0.19, green: 0.82, blue: 0.35)
    }

    // MARK: - Studio Shading Tokens for Galaxy Buds2 Pro Vector Artwork

    public var budsBodyLight: Color {
        mode == .white ? Color(white: 0.24) : Color(white: 0.92)
    }

    public var budsBodyMid: Color {
        mode == .white ? Color(white: 0.14) : Color(white: 0.78)
    }

    public var budsBodyDark: Color {
        mode == .white ? Color(white: 0.07) : Color(white: 0.58)
    }

    public var budsTipSurface: Color {
        mode == .white ? Color(white: 0.19) : Color(white: 0.68)
    }

    public var budsAccentDetail: Color {
        mode == .white ? Color(white: 0.42) : Color(white: 0.40)
    }

    public var caseOuterLight: Color {
        mode == .white ? Color(white: 0.97) : Color(white: 0.20)
    }

    public var caseOuterDark: Color {
        mode == .white ? Color(white: 0.87) : Color(white: 0.10)
    }

    public var caseInterior: Color {
        mode == .white ? Color(white: 0.91) : Color(white: 0.06)
    }

    public var caseCavity: Color {
        mode == .white ? Color(white: 0.82) : Color(white: 0.02)
    }

    public var caseStroke: Color {
        mode == .white ? Color.black.opacity(0.14) : Color.white.opacity(0.18)
    }
}

// MARK: - Design Metrics & Spring Presets

public enum LayoutMetrics {
    public static let horizontalPadding: CGFloat = 24
    public static let sectionSpacing: CGFloat = 34
    public static let rowVerticalPadding: CGFloat = 16
    public static let controlHeight: CGFloat = 50
}

public enum Motion {
    /// Signature fluid spring used for the connection bottom sheet and connected reveal.
    public static let sheetSpring = Animation.spring(response: 0.50, dampingFraction: 0.84)
    /// Crisp responsive spring for listening mode, EQ, and segmented selector transitions.
    public static let controlSpring = Animation.spring(response: 0.34, dampingFraction: 0.82)
    /// Gentle lid-opening spring for the Galaxy Buds2 Pro case animation.
    public static let lidSpring = Animation.spring(response: 0.68, dampingFraction: 0.76)
    /// Micro spring for button press scale feedback.
    public static let pressSpring = Animation.spring(response: 0.22, dampingFraction: 0.78)
}

// MARK: - SwiftUI Environment Integration

private struct MonochromePaletteKey: EnvironmentKey {
    static let defaultValue = MonochromePalette(mode: .white)
}

public extension EnvironmentValues {
    var monochromePalette: MonochromePalette {
        get { self[MonochromePaletteKey.self] }
        set { self[MonochromePaletteKey.self] = newValue }
    }
}
