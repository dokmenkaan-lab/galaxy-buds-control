//
//  EqualizerSectionView.swift
//  GalaxyBudsControl
//
//  Minimalist monochrome Equalizer selector supporting all six hardware DSP
//  presets across every Galaxy Buds generation, plus a 9-band Custom Equalizer
//  (63 Hz – 16 kHz, 0x89) on Galaxy Buds3 and Buds4 families.
//

import SwiftUI

public struct EqualizerSectionView: View {
    @Environment(\.monochromePalette) private var palette
    private let session: BudsSessionViewModel

    public init(session: BudsSessionViewModel) {
        self.session = session
    }

    public var body: some View {
        let presets = session.capabilities.supportedEqualizerPresets
        let activePreset = presets.contains(session.controls.equalizerPreset)
            ? session.controls.equalizerPreset
            : .normal

        VStack(alignment: .leading, spacing: 0) {
            MinimalSectionHeader(
                "Equalizer",
                trailing: activePreset.title
            )

            // Subtle monochrome frequency contour wave preview
            VStack(alignment: .leading, spacing: 8) {
                EqualizerContourView(points: activeContourPoints(for: activePreset))
                    .frame(height: 54)
                    .animation(Motion.controlSpring, value: activePreset)
                    .animation(Motion.controlSpring, value: session.controls.customEqualizerBands)

                Text(activePreset.summary)
                    .font(.system(size: 13))
                    .foregroundStyle(palette.secondary)
            }
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
            .padding(.bottom, 16)

            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            // Full-width hairline list of supported presets
            ForEach(presets) { preset in
                let isSelected = activePreset == preset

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

                if preset != presets.last {
                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                }
            }

            // 9-band Custom Equalizer sliders for Buds3 / Buds3 Pro / Buds3 FE / Buds4 / Buds4 Pro
            if session.capabilities.supportsCustomEqualizer && activePreset == .custom {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                customEqualizerSliders
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .opacity(session.canSendCommands ? 1.0 : 0.45)
        .animation(Motion.controlSpring, value: activePreset)
    }

    // MARK: - 9-Band Custom Curve

    private var customEqualizerSliders: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("9-Band Curve")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(palette.secondary)
                Spacer()
                Button("Flat") {
                    session.resetCustomEqualizer()
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(palette.primary)
                .disabled(!session.canSendCommands)
            }
            .padding(.top, 14)

            ForEach(0..<EqualizerPreset.customBandLabels.count, id: \.self) { index in
                let gain = index < session.controls.customEqualizerBands.count
                    ? session.controls.customEqualizerBands[index]
                    : 0

                HStack(spacing: 12) {
                    Text(EqualizerPreset.customBandLabels[index])
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.secondary)
                        .frame(width: 34, alignment: .leading)

                    Slider(
                        value: Binding(
                            get: { Double(gain) },
                            set: { newValue in
                                let rounded = Int(newValue.rounded())
                                if rounded != gain {
                                    session.setCustomEqualizerBand(index: index, value: rounded)
                                }
                            }
                        ),
                        in: -10...10,
                        step: 1
                    )
                    .tint(palette.primary)
                    .disabled(!session.canSendCommands)

                    Text(formattedGain(gain))
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.primary)
                        .frame(width: 44, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, LayoutMetrics.horizontalPadding)
        .padding(.bottom, 8)
    }

    private func activeContourPoints(for preset: EqualizerPreset) -> [Double] {
        guard preset == .custom else {
            return preset.contourProfile
        }
        return session.controls.customEqualizerBands.map { gain in
            let clamped = min(max(gain, -10), 10)
            return (Double(clamped) + 10.0) / 20.0
        }
    }

    private func formattedGain(_ gain: Int) -> String {
        if gain > 0 { return "+\(gain) dB" }
        return "\(gain) dB"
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
