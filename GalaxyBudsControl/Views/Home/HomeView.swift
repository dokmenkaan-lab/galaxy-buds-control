//
//  HomeView.swift
//  GalaxyBudsControl
//
//  Ultra-clean Apple-minimal Home screen featuring sculpted Galaxy Buds2 Pro artwork,
//  live connection status, large typographic battery levels, and current listening mode.
//

import SwiftUI

public struct HomeView: View {
    @Environment(\.monochromePalette) private var palette
    private let session: BudsSessionViewModel

    public init(session: BudsSessionViewModel) {
        self.session = session
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                topHeader
                    .padding(.top, 12)
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)

                // Hero Galaxy Buds Illustration (Pebble or Blade-Stem)
                GalaxyBudsIllustrationView(
                    style: .floatingPair(
                        listeningMode: session.controls.listeningMode,
                        isConnected: session.isConnected,
                        formFactor: session.activeModel.formFactor,
                        hasBladeLight: session.capabilities.supportsBladeLights
                    )
                )
                .padding(.top, 26)
                .padding(.bottom, 16)
                .onTapGesture {
                    session.presentConnectionSheet()
                }

                // Connection Status Headline
                connectionStatusBlock
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)
                    .padding(.bottom, 28)

                // Optional Transient Notice Banner or Missing Control Pipe Notice
                if let notice = session.lastErrorMessage ?? session.lastStatusBanner {
                    noticeStrip(notice)
                        .padding(.horizontal, LayoutMetrics.horizontalPadding)
                        .padding(.bottom, 20)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                } else if session.isConnected && !session.deviceInfo.hasSamsungControlPipe {
                    VStack(spacing: 10) {
                        noticeStrip(
                            session.activeModel.supportsIOSBLEControl
                                ? "Connected for Battery only — Samsung BLE control pipe (A7A473E9) was not exposed by this Bluetooth handle. Retry discovery, switch to the other earbud, or enter Pairing Mode."
                                : "Connected for Battery only — \(session.activeModel.displayName) restricts ANC & EQ to Bluetooth Classic RFCOMM (available in our macOS & Windows apps)."
                        )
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
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)
                    .padding(.bottom, 20)
                    .transition(.opacity)
                }

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)

                // Battery Levels (Unboxed Large Typography)
                batterySection
                    .padding(.vertical, 28)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)

                // Current Listening Mode
                listeningModeSection
                    .padding(.top, 28)
                    .padding(.bottom, 36)
            }
        }
        .scrollIndicators(.hidden)
        .background(palette.background.ignoresSafeArea())
        .refreshable {
            if session.isConnected {
                session.refreshTelemetry()
            } else {
                session.startScanning()
            }
        }
        .animation(Motion.sheetSpring, value: session.isConnected)
        .animation(Motion.controlSpring, value: session.lastErrorMessage)
    }

    // MARK: - Top Header

    private var topHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(session.displayDeviceName)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(palette.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Text(
                    session.deviceInfo.colorName.map { "\(session.activeModel.modelNumber) · \($0)" }
                        ?? session.activeModel.modelNumber
                )
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(palette.secondary)
            }

            Spacer(minLength: 8)

            Button {
                session.presentConnectionSheet()
            } label: {
                Image(systemName: session.isConnected ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(palette.primary)
                    .frame(width: 40, height: 40)
                    .overlay(
                        Circle()
                            .strokeBorder(palette.hairline, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Connection Sheet")
        }
    }

    // MARK: - Connection Status

    private var connectionStatusBlock: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                Circle()
                    .fill(session.isConnected ? palette.primary : palette.tertiary)
                    .frame(width: 7, height: 7)

                Text(session.connectionState.statusTitle)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.primary)

                if session.isConnected, let rssi = session.currentRSSI {
                    Text("·")
                        .foregroundStyle(palette.tertiary)
                    SignalBarsView(quality: SignalQuality(rssi: rssi))
                    Text("\(rssi) dBm")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(palette.secondary)
                        .monospacedDigit()
                }
            }

            if !session.isConnected {
                Text(session.connectionState.detailMessage)
                    .font(.system(size: 14))
                    .foregroundStyle(palette.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)

                let readySamsung = session.activeCandidateDevice.map { $0.isConnectable && $0.isConfirmedSamsung } ?? false
                Button(readySamsung ? "Connect" : "Find Earbuds Nearby") {
                    session.presentConnectionSheet()
                    if readySamsung {
                        session.connectToCandidate()
                    }
                }
                .buttonStyle(MonochromePrimaryButtonStyle())
                .padding(.top, 6)
            }
        }
    }

    // MARK: - Battery Levels

    private var batterySection: some View {
        VStack(alignment: .leading, spacing: 18) {
            MinimalSectionHeader(
                "Battery",
                trailing: session.battery.hasAnyReading ? session.battery.source.description : nil
            )

            HStack(spacing: 0) {
                batteryColumn(title: "Left", component: session.battery.left)
                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: 0.5, height: 64)
                batteryColumn(title: "Right", component: session.battery.right)
                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: 0.5, height: 64)
                batteryColumn(title: "Case", component: session.battery.chargingCase)
            }
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
        }
    }

    private func batteryColumn(title: String, component: BatteryComponent) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                if component.chargingState == .charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.primary)
                }
                Text(component.formattedPercentage)
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(component.percentage == nil ? palette.tertiary : palette.primary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(palette.controlTrack)
                        .frame(height: 2.5)

                    Capsule(style: .continuous)
                        .fill(palette.primary)
                        .frame(width: geo.size.width * component.normalizedLevel, height: 2.5)
                        .animation(Motion.controlSpring, value: component.percentage)
                }
            }
            .frame(height: 3)
            .padding(.horizontal, 16)

            VStack(spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.secondary)

                if component.chargingState == .charging || component.chargingState == .fullyCharged {
                    Text(component.chargingState.label)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(palette.tertiary)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Current Listening Mode

    private var listeningModeSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            MinimalSectionHeader(
                "Listening Mode",
                trailing: session.controls.listeningMode.title
            )

            VStack(alignment: .leading, spacing: 14) {
                MonochromeSegmentedControl(
                    options: session.capabilities.supportedListeningModes,
                    selection: session.controls.listeningMode,
                    title: { $0.shortTitle },
                    symbol: { $0.symbolName },
                    onSelect: { mode in
                        session.setListeningMode(mode)
                    }
                )
                .opacity(session.canSendCommands ? 1.0 : 0.45)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(session.lastWriteFeedback ?? session.controls.listeningMode.subtitle)
                        .font(.system(size: 14))
                        .foregroundStyle(palette.secondary)
                    Spacer()
                    if session.isConnected && !session.controls.isSyncedFromHardware {
                        Text(session.canSendCommands ? "Last applied" : "No control pipe")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.tertiary)
                    }
                }
            }
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
        }
    }

    // MARK: - Notice Strip

    private func noticeStrip(_ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "info.circle")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(palette.primary)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(palette.secondary)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }
}
