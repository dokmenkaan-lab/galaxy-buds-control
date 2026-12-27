//
//  GalaxyBudsIllustrationView.swift
//  GalaxyBudsControl
//
//  Original, studio-lit procedural SwiftUI vector illustration of Samsung
//  Galaxy Buds2 Pro (SM-R510) and its square-pebble charging case with
//  fluid spring lid-opening kinematics and subtle acoustic presence rings.
//

import SwiftUI

/// Display presentation style for the Galaxy Buds2 Pro illustration.
public enum BudsArtworkStyle: Equatable {
    /// Clamshell charging case with animated lid hinge and rising earbuds (connection popup).
    case caseWithOpeningLid(lidOpenProgress: Double, isConnected: Bool)
    /// Sculpted floating pair of Galaxy Buds2 Pro earbuds for the minimal Home screen.
    case floatingPair(listeningMode: ListeningMode, isConnected: Bool)
}

/// High-resolution procedural vector artwork of Samsung Galaxy Buds2 Pro (SM-R510).
/// Adapts seamlessly between White Mode and Black Mode using neutral monochrome studio shading.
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
            case let .caseWithOpeningLid(lidOpenProgress, isConnected):
                caseAnimationView(lidOpenProgress: lidOpenProgress, isConnected: isConnected)
            case let .floatingPair(listeningMode, isConnected):
                floatingPairView(listeningMode: listeningMode, isConnected: isConnected)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - Animated Charging Case + Emerging Earbuds

    private func caseAnimationView(lidOpenProgress: Double, isConnected: Bool) -> some View {
        let clamped = min(max(lidOpenProgress, 0), 1)

        return ZStack {
            // Soft studio floor contact shadow
            Ellipse()
                .fill(Color.black.opacity(palette.mode == .white ? 0.11 : 0.55))
                .frame(width: 158 + clamped * 14, height: 22)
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

            // Back hinged lid (rotates open cleanly around rear top edge)
            ZStack {
                // Inner lid shell visible as lid lifts
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [palette.caseInterior, palette.caseOuterDark],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 34, style: .continuous)
                            .strokeBorder(palette.caseStroke, lineWidth: 1)
                    )
                    .frame(width: 154, height: 90)

                // Sculpted inner rim detail
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 1)
                    .frame(width: 132, height: 68)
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
                // Outer matte clamshell base
                RoundedRectangle(cornerRadius: 38, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [palette.caseOuterLight, palette.caseOuterDark],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 162, height: 122)
                    .overlay(
                        RoundedRectangle(cornerRadius: 38, style: .continuous)
                            .strokeBorder(palette.caseStroke, lineWidth: 1)
                    )

                // Recessed inner cradle deck (revealed as lid opens)
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(palette.caseInterior)
                    .frame(width: 144, height: 74)
                    .offset(y: -14)
                    .opacity(clamped)

                // Left & right charging cavities with pogo-pin accents
                HStack(spacing: 14) {
                    chargingWell
                    chargingWell
                }
                .offset(y: -14)
                .opacity(clamped)

                // Front seam groove & thumb-opening lip
                Capsule(style: .continuous)
                    .fill(palette.caseStroke)
                    .frame(width: 34, height: 3)
                    .offset(y: 12)

                // Front micro status LED dot
                Circle()
                    .fill(isConnected ? palette.connectedCheckmark : palette.secondary.opacity(0.65))
                    .frame(width: 4.5, height: 4.5)
                    .offset(y: 30)
            }
            .offset(y: 18)

            // Left & Right Galaxy Buds2 Pro emerging from the cradle
            HStack(spacing: 12 + clamped * 16) {
                GalaxyBud2ProSingleView(side: .left)
                    .frame(width: 56, height: 64)
                    .rotationEffect(.degrees(-8 - clamped * 8))

                GalaxyBud2ProSingleView(side: .right)
                    .frame(width: 56, height: 64)
                    .rotationEffect(.degrees(8 + clamped * 8))
            }
            .offset(y: 4 - clamped * 34)
            .scaleEffect(0.84 + clamped * 0.22)
            .opacity(clamped > 0.10 ? min((clamped - 0.08) * 1.35, 1.0) : 0)

            // Closed top lid overlay (smoothly recedes as lid opens)
            RoundedRectangle(cornerRadius: 38, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [palette.caseOuterLight, palette.caseOuterDark],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 38, style: .continuous)
                        .strokeBorder(palette.caseStroke, lineWidth: 1)
                )
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 148, height: 1)
                        .offset(y: -10)
                }
                .frame(width: 162, height: 68)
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

    private var chargingWell: some View {
        ZStack {
            Capsule(style: .continuous)
                .fill(palette.caseCavity)
                .frame(width: 52, height: 56)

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

    private func floatingPairView(listeningMode: ListeningMode, isConnected: Bool) -> some View {
        ZStack {
            // Subtle monochrome acoustic presence rings for active ANC / Ambient modes
            if isConnected && listeningMode != .off {
                ForEach(0..<2, id: \.self) { index in
                    Circle()
                        .stroke(
                            palette.primary.opacity(listeningMode == .anc ? 0.08 : 0.06),
                            style: StrokeStyle(
                                lineWidth: 1,
                                dash: listeningMode == .ambient ? [4, 5] : []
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

            // Ground ambient shadows
            HStack(spacing: 56) {
                Ellipse()
                    .fill(Color.black.opacity(palette.mode == .white ? 0.09 : 0.50))
                    .frame(width: 58, height: 12)
                    .blur(radius: 8)
                Ellipse()
                    .fill(Color.black.opacity(palette.mode == .white ? 0.09 : 0.50))
                    .frame(width: 58, height: 12)
                    .blur(radius: 8)
            }
            .offset(y: 66)

            // Left & Right sculpted Galaxy Buds2 Pro pair
            HStack(spacing: 30) {
                GalaxyBud2ProSingleView(side: .left)
                    .frame(width: 78, height: 92)
                    .rotationEffect(.degrees(-10))
                    .offset(y: isConnected ? (ambientPulse ? -4 : 2) : 0)

                GalaxyBud2ProSingleView(side: .right)
                    .frame(width: 78, height: 92)
                    .rotationEffect(.degrees(10))
                    .offset(y: isConnected ? (ambientPulse ? 2 : -4) : 0)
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

// MARK: - Single Sculpted Galaxy Buds2 Pro Earbud Vector View

/// Original studio-shaded vector representation of a single compact, stemless
/// Samsung Galaxy Buds2 Pro earbud (outer acoustic shell, wind-shield grille,
/// and angled ergonomic silicone ear tip).
private struct GalaxyBud2ProSingleView: View {
    @Environment(\.monochromePalette) private var palette
    let side: EarbudSide

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // Silicone ear tip emerging at natural ergonomic angle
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

                // Ear tip acoustic opening
                Ellipse()
                    .fill(palette.mode == .white ? Color.black.opacity(0.65) : Color.black.opacity(0.55))
                    .frame(width: w * 0.16, height: h * 0.08)
                    .rotationEffect(.degrees(26))
                    .offset(x: w * 0.34, y: h * 0.31)

                // Sculpted pebble main housing (distinct compact Galaxy Buds2 Pro silhouette)
                Buds2ProBodyShape()
                    .fill(
                        LinearGradient(
                            colors: [palette.budsBodyLight, palette.budsBodyMid, palette.budsBodyDark],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        Buds2ProBodyShape()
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

                // Subtle studio specular highlight on matte touch dome
                Ellipse()
                    .fill(Color.white.opacity(palette.mode == .white ? 0.14 : 0.28))
                    .frame(width: w * 0.34, height: h * 0.18)
                    .rotationEffect(.degrees(-22))
                    .offset(x: -w * 0.14, y: -h * 0.22)
                    .blur(radius: 2)

                // Authentic recessed outer acoustic wind-shield vent grille along outer shoulder
                Capsule(style: .continuous)
                    .fill(palette.budsAccentDetail.opacity(0.55))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                    )
                    .frame(width: max(w * 0.08, 4.5), height: h * 0.24)
                    .rotationEffect(.degrees(-8))
                    .offset(x: -w * 0.27, y: -h * 0.03)

                // Subtle touch-zone contour ring
                Ellipse()
                    .strokeBorder(
                        palette.mode == .white
                            ? Color.white.opacity(0.08)
                            : Color.black.opacity(0.10),
                        lineWidth: 0.8
                    )
                    .frame(width: w * 0.44, height: h * 0.48)
                    .offset(x: -w * 0.02, y: -h * 0.04)
            }
            .frame(width: w, height: h)
            .scaleEffect(x: side == .left ? 1 : -1, y: 1)
        }
    }
}

/// Custom organic pebble silhouette inspired by the stemless ergonomic geometry of Galaxy Buds2 Pro.
private struct Buds2ProBodyShape: InsettableShape {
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

/// Tapered silicone ear-tip dome silhouette.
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
