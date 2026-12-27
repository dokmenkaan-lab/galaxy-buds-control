//
//  SignalSparklineView.swift
//  GalaxyBudsControl
//
//  Minimalist monochrome RSSI history sparkline for the Device tab.
//

import SwiftUI

/// Renders live Bluetooth Low Energy RSSI samples (-100 dBm to -30 dBm) as a clean monochrome line.
public struct SignalSparklineView: View {
    @Environment(\.monochromePalette) private var palette
    private let samples: [RSSISample]

    private let minRSSI: Double = -100
    private let maxRSSI: Double = -30

    public init(samples: [RSSISample]) {
        self.samples = samples
    }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // Midpoint reference hairline (-65 dBm)
                Path { path in
                    path.move(to: CGPoint(x: 0, y: h * 0.5))
                    path.addLine(to: CGPoint(x: w, y: h * 0.5))
                }
                .stroke(palette.hairline, style: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))

                if samples.count >= 2 {
                    let coords = samples.enumerated().map { index, sample -> CGPoint in
                        let x = w * CGFloat(index) / CGFloat(samples.count - 1)
                        let clamped = min(max(Double(sample.rssi), minRSSI), maxRSSI)
                        let normalized = (clamped - minRSSI) / (maxRSSI - minRSSI)
                        let y = h - (h * CGFloat(normalized))
                        return CGPoint(x: x, y: min(max(y, 4), h - 4))
                    }

                    Path { path in
                        path.move(to: coords[0])
                        for point in coords.dropFirst() {
                            path.addLine(to: point)
                        }
                    }
                    .stroke(palette.primary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))

                    if let last = coords.last {
                        Circle()
                            .fill(palette.primary)
                            .frame(width: 6, height: 6)
                            .position(last)
                    }
                } else {
                    Text("Waiting for live RSSI samples")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.tertiary)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
