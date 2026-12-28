//
//  GalaxyBudsIllustrationView.swift
//  GalaxyBudsControl
//
//  Original, studio-lit procedural SwiftUI vector artwork supporting both
//  Samsung Galaxy Buds form factors:
//  - Pebble (Buds Pro, Buds2, Buds2 Pro, Buds FE)
//  - Blade-Stem (Buds3, Buds3 Pro, Buds3 FE, Buds4, Buds4 Pro)
//  with fluid spring lid-opening kinematics and subtle acoustic presence rings.
//

import SwiftUI

/// Display presentation style for the Galaxy Buds illustration.
public enum BudsArtworkStyle: Equatable {
    /// Clamshell charging case with animated lid hinge and rising earbuds (connection popup).
    case caseWithOpeningLid(
        lidOpenProgress: Double,
        isConnected: Bool,
        formFactor: BudsFormFactor = .pebble,
        hasBladeLight: Bool = false
    )
    /// Sculpted floating pair of earbuds for the minimal Home screen.
    case floatingPair(
        listeningMode: ListeningMode,
        isConnected: Bool,
        formFactor: BudsFormFactor = .pebble,
        hasBladeLight: Bool = false
    )
}

/// High-resolution procedural vector artwork adapting automatically between White Mode,
/// Black Mode, Pebble generations (Pro / 2 / 2 Pro / FE), and Blade-Stem generations (3 / 3 Pro / 3 FE / 4 / 4 Pro).
public struct GalaxyBudsIllustrationView: View {
    @Environment(\.monochromePalette) private var palette

    private let style: BudsArtworkStyle
    @State private var ambientPulse = false

    public init(style: BudsArtworkStyle) {
        self.style = style
    }

    public var body: some View {
        Group {
            switch style {
            case let .caseWithOpeningLid(lidOpenProgress, isConnected, formFactor, hasBladeLight):
                caseAnimationView(
                    lidOpenProgress: lidOpenProgress,
                    isConnected: isConnected,
                    formFactor: formFactor,
                    hasBladeLight: hasBladeLight
                )
            case let .floatingPair(listeningMode, isConnected, formFactor, hasBladeLight):
                floatingPairView(
                    listeningMode: listeningMode,
                    isConnected: isConnected,
                    formFactor: formFactor,
                    hasBladeLight: hasBladeLight
                )
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - Animated Charging Case + Emerging Earbuds

    private func caseAnimationView(
        lidOpenProgress: Double,
        isConnected: Bool,
        formFactor: BudsFormFactor,
        hasBladeLight: Bool
    ) -> some View {
        let clamped = min(max(lidOpenProgress, 0), 1)
        let isBlade = formFactor == .bladeStem
        let caseWidth: CGFloat = isBlade ? 142 : 162
        let caseHeight: CGFloat = isBlade ? 132 : 122
        let cornerRadius: CGFloat = isBlade ? 34 : 38

        return ZStack {
            // Soft studio floor contact shadow
            Ellipse()
                .fill(Color.black.opacity(palette.mode == .white ? 0.11 : 0.55))
                .frame(width: (caseWidth - 4) + clamped * 14, height: 22)
                .blur(radius: 14)
                .offset(y: 78)

            // Subtle breathing connection halo when connected
            if isConnected {
                Circle()
                    .stroke(palette.hairline, lineWidth: 1)
                    .frame(width: 210, height: 210)
                    .scaleEffect(ambientPulse ? 1.06 : 0.96)
                    .opacity(ambientPulse ? 0.12 : 0.45)
            }

            // Back hinged lid
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius - 4, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [palette.caseInterior, palette.caseOuterDark],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius - 4, style: .continuous)
                            .strokeBorder(palette.caseStroke, lineWidth: 1)
                    )
                    .frame(width: caseWidth - 8, height: isBlade ? 84 : 90)

                RoundedRectangle(cornerRadius: cornerRadius - 12, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 1)
                    .frame(width: caseWidth - 30, height: isBlade ? 62 : 68)
            }
            .offset(y: -26 - clamped * 44)
            .rotation3DEffect(
                .degrees(62 - clamped * 56),
                axis: (x: 1, y: 0, z: 0),
                anchor: .bottom,
                perspective: 0.42
            )
            .opacity(clamped > 0.04 ? min(clamped * 1.4, 1.0) : 0)

            // Lower charging case body
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [palette.caseOuterLight, palette.caseOuterDark],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: caseWidth, height: caseHeight)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(palette.caseStroke, lineWidth: 1)
                    )

                RoundedRectangle(cornerRadius: cornerRadius - 8, style: .continuous)
                    .fill(palette.caseInterior)
                    .frame(width: caseWidth - 18, height: 74)
                    .offset(y: -14)
                    .opacity(clamped)

                HStack(spacing: 14) {
                    chargingWell(isBlade: isBlade)
                    chargingWell(isBlade: isBlade)
                }
                .offset(y: -14)
                .opacity(clamped)

                Capsule(style: .continuous)
                    .fill(palette.caseStroke)
                    .frame(width: 34, height: 3)
                    .offset(y: 12)

                Circle()
                    .fill(isConnected ? palette.connectedCheckmark : palette.secondary.opacity(0.65))
                    .frame(width: 4.5, height: 4.5)
                    .offset(y: 32)
            }
            .offset(y: 18)

            // Emerging Earbuds
            HStack(spacing: (isBlade ? 18 : 12) + clamped * 16) {
                if isBlade {
                    BladeStemBudSingleView(side: .left, hasBladeLight: hasBladeLight)
                        .frame(width: 52, height: 82)
                        .rotationEffect(.degrees(-6 - clamped * 6))
                    BladeStemBudSingleView(side: .right, hasBladeLight: hasBladeLight)
                        .frame(width: 52, height: 82)
                        .rotationEffect(.degrees(6 + clamped * 6))
                } else {
                    PebbleBudSingleView(side: .left)
                        .frame(width: 56, height: 64)
                        .rotationEffect(.degrees(-8 - clamped * 8))
                    PebbleBudSingleView(side: .right)
                        .frame(width: 56, height: 64)
                        .rotationEffect(.degrees(8 + clamped * 8))
                }
            }
            .offset(y: (isBlade ? -2 : 4) - clamped * 34)
            .scaleEffect(0.84 + clamped * 0.22)
            .opacity(clamped > 0.10 ? min((clamped - 0.08) * 1.35, 1.0) : 0)

            // Closed top lid overlay
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [palette.caseOuterLight, palette.caseOuterDark],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(palette.caseStroke, lineWidth: 1)
                )
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: caseWidth - 14, height: 1)
                        .offset(y: -10)
                }
                .frame(width: caseWidth, height: isBlade ? 64 : 68)
                .offset(y: -10 - clamped * 36)
                .rotation3DEffect(
                    .degrees(-clamped * 78),
                    axis: (x: 1, y: 0, z: 0),
                    anchor: .top,
                    perspective: 0.45
                )
                .opacity(max(0, 1.0 - clamped * 1.45))
        }
        .frame(width: 220, height: 196)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                ambientPulse = true
            }
        }
    }

    private func chargingWell(isBlade: Bool) -> some View {
        ZStack {
            Capsule(style: .continuous)
                .fill(palette.caseCavity)
                .frame(width: isBlade ? 42 : 52, height: 56)

            HStack(spacing: 5) {
                Circle()
                    .fill(palette.tertiary)
                    .frame(width: 3, height: 3)
                Circle()
                    .fill(palette.tertiary)
                    .frame(width: 3, height: 3)
            }
            .offset(y: 12)
        }
    }

    // MARK: - Sculpted Floating Pair (Home Hero)

    private func floatingPairView(
        listeningMode: ListeningMode,
        isConnected: Bool,
        formFactor: BudsFormFactor,
        hasBladeLight: Bool
    ) -> some View {
        let isBlade = formFactor == .bladeStem

        return ZStack {
            if isConnected && listeningMode != .off {
                ForEach(0..<2, id: \.self) { index in
                    Circle()
                        .stroke(
                            palette.primary.opacity(listeningMode == .anc || listeningMode == .adaptive ? 0.08 : 0.06),
                            style: StrokeStyle(
                                lineWidth: 1,
                                dash: listeningMode == .ambient ? [4, 5] : (listeningMode == .adaptive ? [8, 4] : [])
                            )
                        )
                        .frame(
                            width: CGFloat(164 + index * 34),
                            height: CGFloat(164 + index * 34)
                        )
                        .scaleEffect(ambientPulse ? 1.04 : 0.96)
                        .opacity(ambientPulse ? 0.35 : 0.90)
                }
            }

            HStack(spacing: 56) {
                Ellipse()
                    .fill(Color.black.opacity(palette.mode == .white ? 0.09 : 0.50))
                    .frame(width: isBlade ? 44 : 58, height: 12)
                    .blur(radius: 8)
                Ellipse()
                    .fill(Color.black.opacity(palette.mode == .white ? 0.09 : 0.50))
                    .frame(width: isBlade ? 44 : 58, height: 12)
                    .blur(radius: 8)
            }
            .offset(y: 68)

            HStack(spacing: isBlade ? 36 : 30) {
                if isBlade {
                    BladeStemBudSingleView(side: .left, hasBladeLight: hasBladeLight)
                        .frame(width: 68, height: 112)
                        .rotationEffect(.degrees(-7))
                        .offset(y: isConnected ? (ambientPulse ? -4 : 2) : 0)

                    BladeStemBudSingleView(side: .right, hasBladeLight: hasBladeLight)
                        .frame(width: 68, height: 112)
                        .rotationEffect(.degrees(7))
                        .offset(y: isConnected ? (ambientPulse ? 2 : -4) : 0)
                } else {
                    PebbleBudSingleView(side: .left)
                        .frame(width: 78, height: 92)
                        .rotationEffect(.degrees(-10))
                        .offset(y: isConnected ? (ambientPulse ? -4 : 2) : 0)

                    PebbleBudSingleView(side: .right)
                        .frame(width: 78, height: 92)
                        .rotationEffect(.degrees(10))
                        .offset(y: isConnected ? (ambientPulse ? 2 : -4) : 0)
                }
            }
            .opacity(isConnected ? 1.0 : 0.52)
            .animation(Motion.sheetSpring, value: isConnected)
        }
        .frame(width: 240, height: 186)
        .onAppear {
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) {
                ambientPulse = true
            }
        }
    }
}

// MARK: - Blade-Stem Earbud (Galaxy Buds3 / 3 Pro / 3 FE / 4 / 4 Pro)

private struct BladeStemBudSingleView: View {
    @Environment(\.monochromePalette) private var palette
    let side: EarbudSide
    let hasBladeLight: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // Ergonomic silicone ear tip angled inward
                EarbudTipShape()
                    .fill(
                        LinearGradient(
                            colors: [palette.budsTipSurface, palette.budsBodyDark],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: w * 0.44, height: h * 0.24)
                    .rotationEffect(.degrees(22))
                    .offset(x: w * 0.24, y: -h * 0.16)

                // Sculpted acoustic head
                Ellipse()
                    .fill(
                        LinearGradient(
                            colors: [palette.budsBodyLight, palette.budsBodyMid, palette.budsBodyDark],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: w * 0.64, height: h * 0.38)
                    .offset(x: -w * 0.02, y: -h * 0.24)

                // Signature angular triangular blade stem
                RoundedRectangle(cornerRadius: w * 0.12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [palette.budsBodyLight, palette.budsBodyMid, palette.budsBodyDark],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: w * 0.12, style: .continuous)
                            .strokeBorder(
                                Color.white.opacity(palette.mode == .white ? 0.20 : 0.30),
                                lineWidth: 0.9
                            )
                    )
                    .frame(width: w * 0.25, height: h * 0.62)
                    .offset(x: -w * 0.14, y: h * 0.14)

                // Faceted blade crease line or subtle monochrome Blade Light strip (Buds3 Pro)
                Capsule(style: .continuous)
                    .fill(
                        hasBladeLight
                            ? (palette.mode == .white ? Color.white.opacity(0.90) : Color.white.opacity(0.95))
                            : palette.budsAccentDetail.opacity(0.45)
                    )
                    .frame(width: max(w * 0.055, 2.5), height: h * 0.36)
                    .shadow(
                        color: hasBladeLight ? Color.white.opacity(palette.mode == .black ? 0.55 : 0.25) : .clear,
                        radius: hasBladeLight ? 3.5 : 0
                    )
                    .offset(x: -w * 0.14, y: h * 0.14)

                // Subtle specular sheen on acoustic dome
                Ellipse()
                    .fill(Color.white.opacity(palette.mode == .white ? 0.14 : 0.28))
                    .frame(width: w * 0.28, height: h * 0.12)
                    .offset(x: -w * 0.08, y: -h * 0.32)
                    .blur(radius: 1.5)
            }
            .frame(width: w, height: h)
            .scaleEffect(x: side == .left ? 1 : -1, y: 1)
        }
    }
}

// MARK: - Pebble Earbud (Galaxy Buds Pro / Buds2 / Buds2 Pro / Buds FE)

private struct PebbleBudSingleView: View {
    @Environment(\.monochromePalette) private var palette
    let side: EarbudSide

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                EarbudTipShape()
                    .fill(
                        LinearGradient(
                            colors: [palette.budsTipSurface, palette.budsBodyDark],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: w * 0.42, height: h * 0.34)
                    .rotationEffect(.degrees(26))
                    .offset(x: w * 0.25, y: h * 0.23)

                Ellipse()
                    .fill(Color.black.opacity(palette.mode == .white ? 0.65 : 0.55))
                    .frame(width: w * 0.16, height: h * 0.08)
                    .rotationEffect(.degrees(26))
                    .offset(x: w * 0.34, y: h * 0.31)

                PebbleBodyShape()
                    .fill(
                        LinearGradient(
                            colors: [palette.budsBodyLight, palette.budsBodyMid, palette.budsBodyDark],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        PebbleBodyShape()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(palette.mode == .white ? 0.22 : 0.35),
                                        Color.clear
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.2
                            )
                    )
                    .frame(width: w * 0.78, height: h * 0.78)
                    .offset(x: -w * 0.06, y: -h * 0.05)

                Ellipse()
                    .fill(Color.white.opacity(palette.mode == .white ? 0.14 : 0.28))
                    .frame(width: w * 0.34, height: h * 0.18)
                    .rotationEffect(.degrees(-22))
                    .offset(x: -w * 0.14, y: -h * 0.22)
                    .blur(radius: 2)

                Capsule(style: .continuous)
                    .fill(palette.budsAccentDetail.opacity(0.55))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                    )
                    .frame(width: max(w * 0.08, 4.5), height: h * 0.24)
                    .rotationEffect(.degrees(-8))
                    .offset(x: -w * 0.27, y: -h * 0.03)
            }
            .frame(width: w, height: h)
            .scaleEffect(x: side == .left ? 1 : -1, y: 1)
        }
    }
}

private struct PebbleBodyShape: InsettableShape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        var path = Path()
        let w = r.width
        let h = r.height
        let ox = r.minX
        let oy = r.minY

        path.move(to: CGPoint(x: ox + w * 0.50, y: oy + h * 0.02))
        path.addCurve(
            to: CGPoint(x: ox + w * 0.96, y: oy + h * 0.44),
            control1: CGPoint(x: ox + w * 0.80, y: oy + h * 0.02),
            control2: CGPoint(x: ox + w * 0.98, y: oy + h * 0.20)
        )
        path.addCurve(
            to: CGPoint(x: ox + w * 0.58, y: oy + h * 0.98),
            control1: CGPoint(x: ox + w * 0.95, y: oy + h * 0.72),
            control2: CGPoint(x: ox + w * 0.80, y: oy + h * 0.98)
        )
        path.addCurve(
            to: CGPoint(x: ox + w * 0.04, y: oy + h * 0.54),
            control1: CGPoint(x: ox + w * 0.26, y: oy + h * 0.98),
            control2: CGPoint(x: ox + w * 0.03, y: oy + h * 0.80)
        )
        path.addCurve(
            to: CGPoint(x: ox + w * 0.50, y: oy + h * 0.02),
            control1: CGPoint(x: ox + w * 0.05, y: oy + h * 0.24),
            control2: CGPoint(x: ox + w * 0.22, y: oy + h * 0.02)
        )
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> some InsettableShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

private struct EarbudTipShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height

        path.move(to: CGPoint(x: w * 0.20, y: h * 0.12))
        path.addCurve(
            to: CGPoint(x: w * 0.86, y: h * 0.20),
            control1: CGPoint(x: w * 0.44, y: -h * 0.04),
            control2: CGPoint(x: w * 0.74, y: h * 0.02)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.78, y: h * 0.92),
            control1: CGPoint(x: w * 1.02, y: h * 0.44),
            control2: CGPoint(x: w * 0.96, y: h * 0.78)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.18, y: h * 0.82),
            control1: CGPoint(x: w * 0.56, y: h * 1.04),
            control2: CGPoint(x: w * 0.30, y: h * 0.96)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.20, y: h * 0.12),
            control1: CGPoint(x: w * 0.04, y: h * 0.62),
            control2: CGPoint(x: w * 0.04, y: h * 0.28)
        )
        path.closeSubpath()
        return path
    }
}
