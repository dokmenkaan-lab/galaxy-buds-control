//
//  ControlsView.swift
//  GalaxyBudsControl
//
//  Minimalist, unboxed Controls screen providing every supported Samsung Galaxy Buds2 Pro
//  feature: ANC, Ambient Sound, Voice Detect, Equalizer, Touch Controls, Find My Earbuds,
//  and confirmed Device Reset.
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
                }

                // 1. ANC & Noise Control Selector
                noiseControlSection
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                // 2. Ambient Sound & Voice Detect
                ambientAndVoiceDetectSection
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                // 3. Equalizer (6 Hardware Presets)
                EqualizerSectionView(session: session)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                // 4. Touch Controls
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
            "Reset Galaxy Buds2 Pro?",
            isPresented: $isResetConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Reset Earbuds", role: .destructive) {
                session.performFactoryReset()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This sends the factory reset command (0x50) and clears locally stored settings. Note: some firmware builds restrict factory reset to Bluetooth Classic SPP; if the earbuds do not reboot, place both earbuds in the case and hold both touchpads for 7 seconds.")
        }
    }

    // MARK: - Disconnected & Pipe Notices

    private var disconnectedPrompt: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Connect your Galaxy Buds2 Pro to adjust noise cancellation, equalizer, and touch controls.")
                .font(.system(size: 14))
                .foregroundStyle(palette.secondary)

            Button("Open Connection Sheet") {
                session.presentConnectionSheet()
            }
            .buttonStyle(MonochromeSecondaryButtonStyle())
        }
    }

    private var protocolLimitationBanner: some View {
        Text("This BLE connection did not expose the Samsung control service (A7A473E9). Standard battery and firmware readouts remain active.")
            .font(.system(size: 14))
            .foregroundStyle(palette.secondary)
    }

    // MARK: - 1. ANC Selector

    private var noiseControlSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            MinimalSectionHeader(
                "Active Noise Control",
                trailing: session.controls.listeningMode.title
            )

            MonochromeSegmentedControl(
                options: ListeningMode.allCases,
                selection: session.controls.listeningMode,
                title: { $0.shortTitle },
                symbol: { $0.symbolName },
                onSelect: { mode in
                    session.setListeningMode(mode)
                }
            )
            .disabled(!session.canSendCommands)
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
            .padding(.bottom, 16)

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
        }
        .opacity(session.canSendCommands ? 1.0 : 0.45)
    }

    // MARK: - 2. Ambient Selector & Voice Detect

    private var ambientAndVoiceDetectSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            MinimalSectionHeader(
                "Ambient Sound & Voice Detect",
                trailing: session.controls.ambientVolume.title
            )

            VStack(alignment: .leading, spacing: 10) {
                Text("Ambient Sound Level")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(palette.secondary)

                MonochromeSegmentedControl(
                    options: AmbientVolumeLevel.allCases,
                    selection: session.controls.ambientVolume,
                    title: { $0.title },
                    onSelect: { level in
                        session.setAmbientVolume(level)
                    }
                )
                .disabled(!session.canSendCommands)
            }
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
            .padding(.bottom, 16)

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
        .opacity(session.canSendCommands ? 1.0 : 0.45)
        .animation(Motion.controlSpring, value: session.controls.voiceDetectEnabled)
    }

    // MARK: - 6. Device Reset

    private var deviceResetSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            MinimalSectionHeader("Reset")

            VStack(alignment: .leading, spacing: 14) {
                Text("Restore Galaxy Buds2 Pro to factory default settings. Confirmation is required before sending the reset frame.")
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
