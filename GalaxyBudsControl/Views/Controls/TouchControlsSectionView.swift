//
//  TouchControlsSectionView.swift
//  GalaxyBudsControl
//
//  Clean Apple Settings-style gesture configuration for all Galaxy Buds models:
//  tap/pinch master lock and per-gesture controls (0x90), Swipe for Volume,
//  Buds3 Pro Blade Lights, Left/Right hold actions (0x92), Adaptive-aware noise
//  mode cycling (0x79), and edge double-tap volume (0x95).
//

import SwiftUI

public struct TouchControlsSectionView: View {
    @Environment(\.monochromePalette) private var palette
    private let session: BudsSessionViewModel

    public init(session: BudsSessionViewModel) {
        self.session = session
    }

    public var body: some View {
        let touch = session.controls.touchControls
        let caps = session.capabilities
        let isPinch = caps.usesPinchGestures

        VStack(alignment: .leading, spacing: 0) {
            MinimalSectionHeader(
                isPinch ? "Pinch & Swipe Controls" : "Touch Controls",
                trailing: touch.touchEnabled ? "Enabled" : "Locked"
            )

            // Master Touch / Pinch Controls Toggle
            toggleRow(
                title: isPinch ? "Pinch & Swipe Controls" : "Touch Controls",
                subtitle: isPinch
                    ? "Enable stem pinch and swipe gestures on the earbuds"
                    : "Enable tap and hold gestures on the earbuds",
                isOn: Binding(
                    get: { session.controls.touchControls.touchEnabled },
                    set: { newValue in
                        session.updateTouchControls { $0.touchEnabled = newValue }
                    }
                )
            )

            if touch.touchEnabled {
                VStack(spacing: 0) {
                    if !caps.usesSingleByteTouchLock {
                        HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                        toggleRow(
                            title: isPinch ? "Single Pinch" : "Single Tap",
                            subtitle: "Play or pause media",
                            isOn: Binding(
                                get: { session.controls.touchControls.singleTap },
                                set: { val in session.updateTouchControls { $0.singleTap = val } }
                            )
                        )

                        HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                        toggleRow(
                            title: isPinch ? "Double Pinch" : "Double Tap",
                            subtitle: "Play next track",
                            isOn: Binding(
                                get: { session.controls.touchControls.doubleTap },
                                set: { val in session.updateTouchControls { $0.doubleTap = val } }
                            )
                        )

                        HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                        toggleRow(
                            title: isPinch ? "Triple Pinch" : "Triple Tap",
                            subtitle: "Play previous track",
                            isOn: Binding(
                                get: { session.controls.touchControls.tripleTap },
                                set: { val in session.updateTouchControls { $0.tripleTap = val } }
                            )
                        )

                        HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                        toggleRow(
                            title: isPinch ? "Pinch and Hold" : "Touch and Hold",
                            subtitle: "Trigger assigned left or right action",
                            isOn: Binding(
                                get: { session.controls.touchControls.touchAndHold },
                                set: { val in session.updateTouchControls { $0.touchAndHold = val } }
                            )
                        )

                        HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                        toggleRow(
                            title: isPinch ? "Double Pinch During Calls" : "Double Tap During Calls",
                            subtitle: "Answer or end voice calls",
                            isOn: Binding(
                                get: { session.controls.touchControls.doubleTapInCalls },
                                set: { val in session.updateTouchControls { $0.doubleTapInCalls = val } }
                            )
                        )

                        HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                        toggleRow(
                            title: isPinch ? "Pinch and Hold During Calls" : "Touch and Hold During Calls",
                            subtitle: "Decline incoming calls or mute microphone",
                            isOn: Binding(
                                get: { session.controls.touchControls.touchAndHoldInCalls },
                                set: { val in session.updateTouchControls { $0.touchAndHoldInCalls = val } }
                            )
                        )
                    }

                    if caps.supportsSwipeVolume {
                        HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                        toggleRow(
                            title: "Swipe for Volume",
                            subtitle: "Slide up or down on the stem to adjust volume",
                            isOn: Binding(
                                get: { session.controls.touchControls.swipeVolume },
                                set: { val in session.updateTouchControls { $0.swipeVolume = val } }
                            )
                        )
                    }

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                    // Left / Right Hold Action Pickers
                    holdActionRow(side: .left, currentAction: touch.leftHoldAction, isPinch: isPinch)

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                    holdActionRow(side: .right, currentAction: touch.rightHoldAction, isPinch: isPinch)

                    if touch.leftHoldAction == .switchNoiseControls || touch.rightHoldAction == .switchNoiseControls {
                        HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                        noiseCycleRow(
                            cycle: touch.leftHoldAction == .switchNoiseControls ? touch.leftNoiseCycle : touch.rightNoiseCycle,
                            includeAdaptive: caps.supportsAdaptiveMode
                        )
                    }

                    if caps.supportsEdgeDoubleTapVolume {
                        HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                        toggleRow(
                            title: "Double-Tap Earbud Edge",
                            subtitle: "Adjust volume by tapping the outer edge (Labs)",
                            isOn: Binding(
                                get: { session.controls.touchControls.doubleTapEdgeVolume },
                                set: { val in session.setDoubleTapEdgeVolume(val) }
                            )
                        )
                    }
                }
                .transition(.opacity)
            }

            if caps.supportsBladeLights {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Blade Lights")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.secondary)
                        Spacer()
                        Text(touch.bladeLightStyle.title)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(palette.secondary)
                    }

                    MonochromeSegmentedControl(
                        options: BladeLightStyle.allCases,
                        selection: touch.bladeLightStyle,
                        title: { $0.title },
                        onSelect: { style in
                            session.setBladeLightStyle(style)
                        }
                    )
                    .disabled(!session.canSendCommands)
                }
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .padding(.vertical, 14)
            }
        }
        .opacity(session.canSendCommands ? 1.0 : 0.45)
        .animation(Motion.controlSpring, value: touch.touchEnabled)
    }

    // MARK: - Subcomponents

    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(palette.primary)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(palette.secondary)
            }
        }
        .toggleStyle(MonochromeToggleStyle())
        .disabled(!session.canSendCommands)
        .padding(.horizontal, LayoutMetrics.horizontalPadding)
        .padding(.vertical, 13)
    }

    private func holdActionRow(side: EarbudSide, currentAction: TouchHoldAction, isPinch: Bool) -> some View {
        Menu {
            ForEach(TouchHoldAction.allCases) { action in
                Button {
                    session.setTouchHoldAction(action, for: side)
                } label: {
                    if action == currentAction {
                        Label(action.title(for: side), systemImage: "checkmark")
                    } else {
                        Text(action.title(for: side))
                    }
                }
            }
        } label: {
            HStack(spacing: 12) {
                Text("\(isPinch ? "Pinch" : "Touch") & Hold (\(side.title))")
                    .font(.system(size: 16))
                    .foregroundStyle(palette.primary)
                Spacer()
                Text(currentAction.title(for: side))
                    .font(.system(size: 15))
                    .foregroundStyle(palette.secondary)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.tertiary)
            }
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
            .padding(.vertical, LayoutMetrics.rowVerticalPadding)
            .contentShape(Rectangle())
        }
        .disabled(!session.canSendCommands)
    }

    private func noiseCycleRow(cycle: TouchHoldNoiseCycle, includeAdaptive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Noise Controls Cycled on Hold")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(palette.secondary)

            HStack(spacing: 8) {
                cyclePill(title: "ANC", isActive: cycle.anc) {
                    var updated = cycle
                    updated.anc.toggle()
                    applyCycleToBothSides(updated, includeAdaptive: includeAdaptive)
                }
                cyclePill(title: "Ambient", isActive: cycle.ambient) {
                    var updated = cycle
                    updated.ambient.toggle()
                    applyCycleToBothSides(updated, includeAdaptive: includeAdaptive)
                }
                if includeAdaptive {
                    cyclePill(title: "Adaptive", isActive: cycle.adaptive) {
                        var updated = cycle
                        updated.adaptive.toggle()
                        applyCycleToBothSides(updated, includeAdaptive: includeAdaptive)
                    }
                }
                cyclePill(title: "Off", isActive: cycle.off) {
                    var updated = cycle
                    updated.off.toggle()
                    applyCycleToBothSides(updated, includeAdaptive: includeAdaptive)
                }
            }
        }
        .padding(.horizontal, LayoutMetrics.horizontalPadding)
        .padding(.vertical, 14)
    }

    private func cyclePill(title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                .foregroundStyle(isActive ? palette.inversePrimary : palette.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(
                    Capsule(style: .continuous)
                        .fill(isActive ? palette.primary : palette.controlTrack)
                )
        }
        .buttonStyle(.plain)
        .disabled(!session.canSendCommands)
    }

    private func applyCycleToBothSides(_ cycle: TouchHoldNoiseCycle, includeAdaptive: Bool) {
        guard cycle.enabledCount(includeAdaptive: includeAdaptive) >= 2 else { return }
        session.setTouchHoldNoiseCycle(cycle, for: .left)
        session.setTouchHoldNoiseCycle(cycle, for: .right)
    }
}
