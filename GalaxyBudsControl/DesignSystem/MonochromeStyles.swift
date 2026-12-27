//
//  MonochromeStyles.swift
//  GalaxyBudsControl
//
//  Reusable monochrome Apple-minimal controls: primary/secondary buttons,
//  custom monochrome toggle switch (no chromatic green), full-width segmented
//  selector, signal bars, and clean section headers.
//

import SwiftUI

// MARK: - Primary Full-Width Monochrome Pill Button

public struct MonochromePrimaryButtonStyle: ButtonStyle {
    @Environment(\.monochromePalette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(palette.inversePrimary)
            .frame(maxWidth: .infinity)
            .frame(height: LayoutMetrics.controlHeight)
            .background(
                Capsule(style: .continuous)
                    .fill(palette.primary)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.84 : 1.0) : 0.32)
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(Motion.pressSpring, value: configuration.isPressed)
    }
}

// MARK: - Secondary Hairline Monochrome Pill Button

public struct MonochromeSecondaryButtonStyle: ButtonStyle {
    @Environment(\.monochromePalette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(palette.primary)
            .frame(maxWidth: .infinity)
            .frame(height: LayoutMetrics.controlHeight)
            .background(
                Capsule(style: .continuous)
                    .fill(configuration.isPressed ? palette.controlTrack : Color.clear)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 1)
            )
            .opacity(isEnabled ? 1.0 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(Motion.pressSpring, value: configuration.isPressed)
    }
}

// MARK: - Subtle Row Press Style

public struct MonochromeRowButtonStyle: ButtonStyle {
    @Environment(\.monochromePalette) private var palette

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? palette.rowHighlight : Color.clear)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

// MARK: - Monochrome Native-Geometry Toggle Switch (Zero Green)

public struct MonochromeToggleStyle: ToggleStyle {
    @Environment(\.monochromePalette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 16) {
            configuration.label
            Spacer(minLength: 8)
            Button {
                withAnimation(Motion.controlSpring) {
                    configuration.isOn.toggle()
                }
            } label: {
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule(style: .continuous)
                        .fill(configuration.isOn ? palette.primary : palette.controlTrack)
                        .frame(width: 51, height: 31)

                    Circle()
                        .fill(configuration.isOn ? palette.inversePrimary : palette.background)
                        .frame(width: 27, height: 27)
                        .shadow(color: Color.black.opacity(0.14), radius: 2, x: 0, y: 1)
                        .padding(2)
                }
            }
            .buttonStyle(.plain)
            .opacity(isEnabled ? 1.0 : 0.38)
            .accessibilityLabel(Text(configuration.isOn ? "On" : "Off"))
            .accessibilityAddTraits(.isButton)
        }
    }
}

// MARK: - Full-Width Monochrome Segmented Selector

public struct MonochromeSegmentedControl<Option: Identifiable & Hashable>: View {
    @Environment(\.monochromePalette) private var palette
    @Environment(\.isEnabled) private var isEnabled
    @Namespace private var selectionNamespace

    private let options: [Option]
    private let selection: Option
    private let titleForOption: (Option) -> String
    private let symbolForOption: ((Option) -> String)?
    private let onSelect: (Option) -> Void

    public init(
        options: [Option],
        selection: Option,
        title: @escaping (Option) -> String,
        symbol: ((Option) -> String)? = nil,
        onSelect: @escaping (Option) -> Void
    ) {
        self.options = options
        self.selection = selection
        self.titleForOption = title
        self.symbolForOption = symbol
        self.onSelect = onSelect
    }

    public var body: some View {
        HStack(spacing: 3) {
            ForEach(options) { option in
                let isSelected = option == selection
                Button {
                    guard option != selection else { return }
                    withAnimation(Motion.controlSpring) {
                        onSelect(option)
                    }
                } label: {
                    HStack(spacing: 6) {
                        if let symbol = symbolForOption?(option) {
                            Image(systemName: symbol)
                                .font(.system(size: 13, weight: .medium))
                        }
                        Text(titleForOption(option))
                            .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(isSelected ? palette.inversePrimary : palette.primary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background {
                        if isSelected {
                            Capsule(style: .continuous)
                                .fill(palette.primary)
                                .matchedGeometryEffect(id: "activeSegment", in: selectionNamespace)
                        }
                    }
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            Capsule(style: .continuous)
                .fill(palette.controlTrack)
        )
        .opacity(isEnabled ? 1.0 : 0.40)
    }
}

// MARK: - Minimal Typographic Section Header

public struct MinimalSectionHeader: View {
    @Environment(\.monochromePalette) private var palette

    private let title: String
    private let trailingText: String?

    public init(_ title: String, trailing: String? = nil) {
        self.title = title
        self.trailingText = trailing
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .tracking(0.4)
                .textCase(.uppercase)
                .foregroundStyle(palette.secondary)
            Spacer()
            if let trailingText {
                Text(trailingText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, LayoutMetrics.horizontalPadding)
        .padding(.bottom, 10)
    }
}

// MARK: - Bluetooth Signal Strength Bars

public struct SignalBarsView: View {
    @Environment(\.monochromePalette) private var palette

    private let quality: SignalQuality

    public init(quality: SignalQuality) {
        self.quality = quality
    }

    public var body: some View {
        HStack(alignment: .bottom, spacing: 2.5) {
            ForEach(1...4, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(index <= quality.barCount ? palette.primary : palette.hairline)
                    .frame(width: 3, height: CGFloat(4 + index * 3))
            }
        }
        .accessibilityLabel("Signal \(quality.title)")
    }
}

// MARK: - Clean Key-Value Row

public struct MinimalInfoRow: View {
    @Environment(\.monochromePalette) private var palette

    private let title: String
    private let value: String
    private let monospacedValue: Bool

    public init(_ title: String, value: String, monospacedValue: Bool = false) {
        self.title = title
        self.value = value
        self.monospacedValue = monospacedValue
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(palette.primary)
            Spacer(minLength: 12)
            Text(value)
                .font(monospacedValue ? .system(size: 15, weight: .regular, design: .monospaced) : .system(size: 16, weight: .regular))
                .foregroundStyle(palette.secondary)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .monospacedDigit()
        }
        .padding(.horizontal, LayoutMetrics.horizontalPadding)
        .padding(.vertical, LayoutMetrics.rowVerticalPadding)
    }
}
