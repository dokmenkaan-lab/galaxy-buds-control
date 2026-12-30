//
//  ControlsView.swift
//  GalaxyBudsControl
//
//  Minimalist, unboxed Controls screen dynamically adapting to all supported
//  Samsung Galaxy Buds 2, 3, 4, FE, and Pro series capabilities: ANC, Adaptive,
//  ANC Strength, Ambient Sound, Voice/Siren Detect, Adaptive Volume, Equalizer,
//  Touch/Pinch Controls, Blade Lights, Find My Earbuds, and Device Reset.
//

import SwiftUI

public struct ControlsView: View {
    @Environment(\.monochromePalette) private var palette
    private let session: BudsSessionViewModel

    @State private var isResetConfirmationPresented = false

    public init(session: BudsSessionViewModel) {
        self.session = session
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Large Screen Title
                Text("Controls")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(palette.primary)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)

                if !session.isConnected {
                    disconnectedPrompt
                        .padding(.horizontal, LayoutMetrics.horizontalPadding)
                        .padding(.bottom, 24)
                } else if !session.deviceInfo.hasSamsungControlPipe {
                    protocolLimitationBanner
                        .padding(.horizontal, LayoutMetrics.horizontalPadding)
                        .padding(.bottom, 24)
                } else if let feedback = session.lastErrorMessage ?? session.lastWriteFeedback {
                    HStack(spacing: 8) {
                        Image(systemName: session.lastErrorMessage != nil ? "exclamationmark.circle" : "checkmark.circle")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(palette.primary)
                        Text(feedback)
                            .font(.system(size: 13))
                            .foregroundStyle(palette.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)
                    .padding(.bottom, 18)
                }

                // 1. ANC & Noise Control Selector
                noiseControlSection
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                // 2. Ambient Sound & Intelligent Audio
                ambientAndSmartAudioSection
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                // 3. Equalizer (6 Hardware Presets + 9-Band Custom on Buds3/Buds4)
                EqualizerSectionView(session: session)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                // 4. Touch / Pinch Controls & Blade Lights
                TouchControlsSectionView(session: session)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                // 5. Find My Earbuds
                FindMyEarbudsSectionView(session: session)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                // 6. Device Reset (Confirmation Required)
                deviceResetSection
                    .padding(.bottom, 44)
            }
        }
        .scrollIndicators(.hidden)
        .background(palette.background.ignoresSafeArea())
        .confirmationDialog(
            "Reset \(session.activeModel.displayName)?",
            isPresented: $isResetConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Reset Earbuds", role: .destructive) {
                session.performFactoryReset()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This sends the factory reset command (0x50) and clears locally stored settings. Some firmware builds restrict factory reset to Bluetooth Classic SPP; if the earbuds do not reboot, reset them from the charging case.")
        }
    }

    // MARK: - Disconnected & Pipe Notices

    private var disconnectedPrompt: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Connect your \(session.activeModel.displayName) to adjust noise cancellation, equalizer, and gesture controls.")
                .font(.system(size: 14))
                .foregroundStyle(palette.secondary)

            Button("Open Connection Sheet") {
                session.presentConnectionSheet()
            }
            .buttonStyle(MonochromeSecondaryButtonStyle())
        }
    }

    private var protocolLimitationBanner: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(
                session.lastErrorMessage
                    ?? "This Bluetooth handle did not expose the Samsung BLE control service (A7A473E9). Standard battery and firmware readouts remain active."
            )
            .font(.system(size: 14))
            .foregroundStyle(palette.secondary)

            HStack(spacing: 10) {
                Button("Retry Control Pipe") {
                    session.retryControlPipe()
                }
                .buttonStyle(MonochromePrimaryButtonStyle())

                Button("Switch Device") {
                    session.presentConnectionSheet()
                }
                .buttonStyle(MonochromeSecondaryButtonStyle())
            }
        }
    }

    // MARK: - 1. ANC Selector

    private var noiseControlSection: some View {
        let caps = session.capabilities
        let modes = caps.supportedListeningModes
        let activeMode = modes.contains(session.controls.listeningMode) ? session.controls.listeningMode : .anc
        let strengthSteps = max(caps.ancStrengthSteps, 2)
        let strengthOptions = (0..<strengthSteps).map { ANCStrengthOption(level: $0, totalSteps: strengthSteps) }
        let clampedStrength = min(max(session.controls.ancStrength, 0), strengthSteps - 1)
        let activeStrengthOption = ANCStrengthOption(level: clampedStrength, totalSteps: strengthSteps)

        return VStack(alignment: .leading, spacing: 0) {
            MinimalSectionHeader(
                "Active Noise Control",
                trailing: activeMode.title
            )

            MonochromeSegmentedControl(
                options: modes,
                selection: activeMode,
                title: { $0.shortTitle },
                symbol: { $0.symbolName },
                onSelect: { mode in
                    session.setListeningMode(mode)
                }
            )
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
            .padding(.bottom, 16)

            if caps.supportsANCStrength {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("ANC Level")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.secondary)
                        Spacer()
                        Text(activeStrengthOption.detailLabel)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(palette.secondary)
                            .monospacedDigit()
                    }

                    MonochromeSegmentedControl(
                        options: strengthOptions,
                        selection: activeStrengthOption,
                        title: { $0.shortLabel },
                        onSelect: { option in
                            session.setANCStrength(option.level)
                        }
                    )
                    .disabled(!session.canSendCommands)
                }
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .padding(.vertical, 14)
            }

            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            Toggle(
                isOn: Binding(
                    get: { session.controls.ancWithOneEarbud },
                    set: { session.setANCWithOneEarbud($0) }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Noise Controls with One Earbud")
                        .font(.system(size: 16))
                        .foregroundStyle(palette.primary)
                    Text("Allow ANC when wearing a single earbud")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.secondary)
                }
            }
            .toggleStyle(MonochromeToggleStyle())
            .disabled(!session.canSendCommands)
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
            .padding(.vertical, 14)

            if caps.supportsPauseMediaWhenRemoved {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                Toggle(
                    isOn: Binding(
                        get: { session.controls.pauseMediaWhenRemoved },
                        set: { session.setPauseMediaWhenRemoved($0) }
                    )
                ) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pause Media When Removed")
                            .font(.system(size: 16))
                            .foregroundStyle(palette.primary)
                        Text("Pause playback when taking an earbud out")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.secondary)
                    }
                }
                .toggleStyle(MonochromeToggleStyle())
                .disabled(!session.canSendCommands)
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .padding(.vertical, 14)
            }
        }
        .opacity(session.canSendCommands ? 1.0 : 0.45)
    }

    // MARK: - 2. Ambient Sound & Intelligent Audio

    private var ambientAndSmartAudioSection: some View {
        let caps = session.capabilities
        let ambientLevels = caps.supportedAmbientLevels
        let selectedAmbient = ambientLevels.contains(session.controls.ambientVolume)
            ? session.controls.ambientVolume
            : (ambientLevels.last ?? .medium)

        return VStack(alignment: .leading, spacing: 0) {
            MinimalSectionHeader(
                caps.supportsVoiceDetect || caps.supportsSirenDetect || caps.supportsAdaptiveVolume
                    ? "Ambient & Smart Audio"
                    : "Ambient Sound",
                trailing: selectedAmbient.title
            )

            VStack(alignment: .leading, spacing: 10) {
                Text("Ambient Sound Level")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(palette.secondary)

                MonochromeSegmentedControl(
                    options: ambientLevels,
                    selection: selectedAmbient,
                    title: { $0.title },
                    onSelect: { level in
                        session.setAmbientVolume(level)
                    }
                )
                .disabled(!session.canSendCommands)
            }
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
            .padding(.bottom, 16)

            if caps.supportsExtraHighAmbient {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                Toggle(
                    isOn: Binding(
                        get: { session.controls.extraHighAmbient },
                        set: { session.setExtraHighAmbient($0) }
                    )
                ) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Extra High Ambient Volume")
                            .font(.system(size: 16))
                            .foregroundStyle(palette.primary)
                        Text("Adds an amplified pass-through stage")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.secondary)
                    }
                }
                .toggleStyle(MonochromeToggleStyle())
                .disabled(!session.canSendCommands)
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .padding(.vertical, 14)
            }

            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            Toggle(
                isOn: Binding(
                    get: { session.controls.ambientDuringCalls },
                    set: { session.setAmbientDuringCalls($0) }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ambient Sound During Calls")
                        .font(.system(size: 16))
                        .foregroundStyle(palette.primary)
                    Text("Hear your own voice naturally during calls")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.secondary)
                }
            }
            .toggleStyle(MonochromeToggleStyle())
            .disabled(!session.canSendCommands)
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
            .padding(.vertical, 14)

            if caps.supportsVoiceDetect {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                Toggle(
                    isOn: Binding(
                        get: { session.controls.voiceDetectEnabled },
                        set: { session.setVoiceDetect($0) }
                    )
                ) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Voice Detect")
                            .font(.system(size: 16))
                            .foregroundStyle(palette.primary)
                        Text("Switch to Ambient Sound automatically when you speak")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.secondary)
                    }
                }
                .toggleStyle(MonochromeToggleStyle())
                .disabled(!session.canSendCommands)
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .padding(.vertical, 14)

                if session.controls.voiceDetectEnabled {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("End Conversation After")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.secondary)

                        MonochromeSegmentedControl(
                            options: VoiceDetectDuration.allCases,
                            selection: session.controls.voiceDetectDuration,
                            title: { $0.title },
                            onSelect: { duration in
                                session.setVoiceDetectDuration(duration)
                            }
                        )
                        .disabled(!session.canSendCommands)
                    }
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)
                    .padding(.top, 4)
                    .padding(.bottom, 8)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }

            if caps.supportsSirenDetect {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                Toggle(
                    isOn: Binding(
                        get: { session.controls.sirenDetectEnabled },
                        set: { session.setSirenDetect($0) }
                    )
                ) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Siren Detect")
                            .font(.system(size: 16))
                            .foregroundStyle(palette.primary)
                        Text("Lower media and switch to Ambient for emergency sirens")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.secondary)
                    }
                }
                .toggleStyle(MonochromeToggleStyle())
                .disabled(!session.canSendCommands)
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .padding(.vertical, 14)
            }

            if caps.supportsAdaptiveVolume {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

                Toggle(
                    isOn: Binding(
                        get: { session.controls.adaptiveVolumeEnabled },
                        set: { session.setAdaptiveVolume($0) }
                    )
                ) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Adaptive Volume")
                            .font(.system(size: 16))
                            .foregroundStyle(palette.primary)
                        Text("Automatically balance media volume with surroundings")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.secondary)
                    }
                }
                .toggleStyle(MonochromeToggleStyle())
                .disabled(!session.canSendCommands)
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .padding(.vertical, 14)
            }
        }
        .opacity(session.canSendCommands ? 1.0 : 0.45)
        .animation(Motion.controlSpring, value: session.controls.voiceDetectEnabled)
    }

    // MARK: - 6. Device Reset

    private var deviceResetSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            MinimalSectionHeader("Reset")

            VStack(alignment: .leading, spacing: 14) {
                Text("Restore \(session.activeModel.displayName) to factory default settings. Confirmation is required before sending the reset frame.")
                    .font(.system(size: 14))
                    .foregroundStyle(palette.secondary)

                Button("Reset Earbuds") {
                    isResetConfirmationPresented = true
                }
                .buttonStyle(MonochromeSecondaryButtonStyle())
                .disabled(!session.canSendCommands)
            }
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
        }
        .opacity(session.canSendCommands ? 1.0 : 0.45)
    }
}

private struct ANCStrengthOption: Identifiable, Hashable {
    let level: Int
    let totalSteps: Int

    var id: Int { level }

    var shortLabel: String {
        if totalSteps == 2 {
            return level == 0 ? "Low" : "High"
        }
        return "\(level + 1)"
    }

    var detailLabel: String {
        if totalSteps == 2 {
            return level == 0 ? "Low" : "High"
        }
        return "Level \(level + 1) of \(totalSteps)"
    }
}
