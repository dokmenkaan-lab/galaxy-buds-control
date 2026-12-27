//
//  TouchControlsSectionView.swift
//  GalaxyBudsControl
//
//  Clean Apple Settings-style touch control configuration for Galaxy Buds2 Pro:
//  master touch switch, individual gestures (0x90), Left/Right Touch & Hold
//  actions (0x92), noise mode cycle (0x79), and edge double-tap volume (0x95).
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

        VStack(alignment: .leading, spacing: 0) {
            MinimalSectionHeader(
                "Touch Controls",
                trailing: touch.touchEnabled ? "Enabled" : "Locked"
            )

            // Master Touch Controls Toggle
            toggleRow(
                title: "Touch Controls",
                subtitle: "Enable tap and hold gestures on the earbuds",
                isOn: Binding(
                    get: { session.controls.touchControls.touchEnabled },
                    set: { newValue in
                        session.updateTouchControls { $0.touchEnabled = newValue }
                    }
                )
            )

            if touch.touchEnabled {
                VStack(spacing: 0) {
                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                    toggleRow(
                        title: "Single Tap",
                        subtitle: "Play or pause media",
                        isOn: Binding(
                            get: { session.controls.touchControls.singleTap },
                            set: { val in session.updateTouchControls { $0.singleTap = val } }
                        )
                    )

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                    toggleRow(
                        title: "Double Tap",
                        subtitle: "Play next track",
                        isOn: Binding(
                            get: { session.controls.touchControls.doubleTap },
                            set: { val in session.updateTouchControls { $0.doubleTap = val } }
                        )
                    )

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                    toggleRow(
                        title: "Triple Tap",
                        subtitle: "Play previous track",
                        isOn: Binding(
                            get: { session.controls.touchControls.tripleTap },
                            set: { val in session.updateTouchControls { $0.tripleTap = val } }
                        )
                    )

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                    toggleRow(
                        title: "Touch and Hold",
                        subtitle: "Trigger assigned left or right action",
                        isOn: Binding(
                            get: { session.controls.touchControls.touchAndHold },
                            set: { val in session.updateTouchControls { $0.touchAndHold = val } }
                        )
                    )

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                    toggleRow(
                        title: "Double Tap During Calls",
                        subtitle: "Answer or end voice calls",
                        isOn: Binding(
                            get: { session.controls.touchControls.doubleTapInCalls },
                            set: { val in session.updateTouchControls { $0.doubleTapInCalls = val } }
                        )
                    )

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                    toggleRow(
                        title: "Touch and Hold During Calls",
                        subtitle: "Decline incoming calls or mute microphone",
                        isOn: Binding(
                            get: { session.controls.touchControls.touchAndHoldInCalls },
                            set: { val in session.updateTouchControls { $0.touchAndHoldInCalls = val } }
                        )
                    )

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                    // Touch & Hold Left / Right Action Pickers
                    holdActionRow(side: .left, currentAction: touch.leftHoldAction)

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                    holdActionRow(side: .right, currentAction: touch.rightHoldAction)

                    if touch.leftHoldAction == .switchNoiseControls || touch.rightHoldAction == .switchNoiseControls {
                        HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                        noiseCycleRow(
                            cycle: touch.leftHoldAction == .switchNoiseControls ? touch.leftNoiseCycle : touch.rightNoiseCycle
                        )
                    }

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
                .transition(.opacity)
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

    private func holdActionRow(side: EarbudSide, currentAction: TouchHoldAction) -> some View {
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
                Text("Touch & Hold (\(side.title))")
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

    private func noiseCycleRow(cycle: TouchHoldNoiseCycle) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Noise Controls Cycled on Hold")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(palette.secondary)

            HStack(spacing: 8) {
                cyclePill(title: "ANC", isActive: cycle.anc) {
                    var updated = cycle
                    updated.anc.toggle()
                    applyCycleToBothSides(updated)
                }
                cyclePill(title: "Ambient", isActive: cycle.ambient) {
                    var updated = cycle
                    updated.ambient.toggle()
                    applyCycleToBothSides(updated)
                }
                cyclePill(title: "Off", isActive: cycle.off) {
                    var updated = cycle
                    updated.off.toggle()
                    applyCycleToBothSides(updated)
                }
            }
        }
        .padding(.horizontal, LayoutMetrics.horizontalPadding)
        .padding(.vertical, 14)
    }

    private func cyclePill(title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: isActive ? .semibold : .regular))
                .foregroundStyle(isActive ? palette.inversePrimary : palette.primary)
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

    private func applyCycleToBothSides(_ cycle: TouchHoldNoiseCycle) {
        guard cycle.enabledCount >= 2 else { return }
        session.setTouchHoldNoiseCycle(cycle, for: .left)
        session.setTouchHoldNoiseCycle(cycle, for: .right)
    }
}
