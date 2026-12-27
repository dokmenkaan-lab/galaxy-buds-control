//
//  EqualizerSectionView.swift
//  GalaxyBudsControl
//
//  Minimalist monochrome Equalizer selector supporting all six Galaxy Buds2 Pro
//  hardware DSP presets with a subtle hairline frequency contour curve.
//

import SwiftUI

public struct EqualizerSectionView: View {
    @Environment(\.monochromePalette) private var palette
    private let session: BudsSessionViewModel

    public init(session: BudsSessionViewModel) {
        self.session = session
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MinimalSectionHeader(
                "Equalizer",
                trailing: session.controls.equalizerPreset.title
            )

            // Subtle monochrome frequency contour wave preview
            VStack(alignment: .leading, spacing: 8) {
                EqualizerContourView(points: session.controls.equalizerPreset.contourProfile)
                    .frame(height: 54)
                    .animation(Motion.controlSpring, value: session.controls.equalizerPreset)

                Text(session.controls.equalizerPreset.summary)
                    .font(.system(size: 13))
                    .foregroundStyle(palette.secondary)
            }
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
            .padding(.bottom, 16)

            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            // Full-width hairline list of all 6 Galaxy Buds2 Pro presets
            ForEach(EqualizerPreset.allCases) { preset in
                let isSelected = session.controls.equalizerPreset == preset

                Button {
                    session.setEqualizerPreset(preset)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.title)
                                .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(palette.primary)
                        }
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(palette.primary)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)
                    .padding(.vertical, 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MonochromeRowButtonStyle())
                .disabled(!session.canSendCommands)

                if preset != EqualizerPreset.allCases.last {
                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                }
            }
        }
        .opacity(session.canSendCommands ? 1.0 : 0.45)
    }
}

/// Minimalist monochrome Catmull-Rom / quadratic frequency contour line.
private struct EqualizerContourView: View {
    @Environment(\.monochromePalette) private var palette
    let points: [Double]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let coords = resolvedPoints(width: w, height: h)

            ZStack {
                // Reference neutral 0 dB hairline
                Path { path in
                    path.move(to: CGPoint(x: 0, y: h * 0.5))
                    path.addLine(to: CGPoint(x: w, y: h * 0.5))
                }
                .stroke(palette.hairline, style: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))

                // Smooth monochrome curve
                Path { path in
                    guard coords.count >= 2 else { return }
                    path.move(to: coords[0])
                    for index in 1..<coords.count {
                        let prev = coords[index - 1]
                        let curr = coords[index]
                        let mid = CGPoint(x: (prev.x + curr.x) / 2, y: (prev.y + curr.y) / 2)
                        if index == 1 {
                            path.addLine(to: mid)
                        } else {
                            path.addQuadCurve(to: mid, control: prev)
                        }
                        if index == coords.count - 1 {
                            path.addQuadCurve(to: curr, control: prev)
                        }
                    }
                }
                .stroke(palette.primary, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))

                // Subtle anchor dots
                ForEach(Array(coords.enumerated()), id: \.offset) { _, point in
                    Circle()
                        .fill(palette.primary)
                        .frame(width: 4.5, height: 4.5)
                        .position(point)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func resolvedPoints(width: CGFloat, height: CGFloat) -> [CGPoint] {
        guard points.count >= 2 else { return [] }
        let insetY: CGFloat = 8
        let usableHeight = max(height - insetY * 2, 1)
        return points.enumerated().map { idx, value in
            let x = width * CGFloat(idx) / CGFloat(points.count - 1)
            let clamped = min(max(value, 0), 1)
            let y = insetY + usableHeight * CGFloat(1.0 - clamped)
            return CGPoint(x: x, y: y)
        }
    }
}
