//
//  HairlineDivider.swift
//  GalaxyBudsControl
//
//  True display-scale 1-pixel separator matching native iOS Settings and Apple Music.
//

import SwiftUI

/// Renders a razor-sharp 1-physical-pixel horizontal hairline divider.
public struct HairlineDivider: View {
    @Environment(\.monochromePalette) private var palette
    @Environment(\.displayScale) private var displayScale

    private let leadingInset: CGFloat
    private let trailingInset: CGFloat

    public init(leadingInset: CGFloat = 0, trailingInset: CGFloat = 0) {
        self.leadingInset = leadingInset
        self.trailingInset = trailingInset
    }

    public var body: some View {
        Rectangle()
            .fill(palette.hairline)
            .frame(height: 1.0 / max(displayScale, 1.0))
            .padding(.leading, leadingInset)
            .padding(.trailing, trailingInset)
            .accessibilityHidden(true)
    }
}
