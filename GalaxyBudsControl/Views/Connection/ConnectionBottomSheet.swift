//
//  ConnectionBottomSheet.swift
//  GalaxyBudsControl
//
//  Signature original animated bottom sheet inspired by the calm simplicity of
//  Apple's wireless pairing sheet, built exclusively with public SwiftUI APIs.
//

import SwiftUI

/// Custom spring-animated bottom sheet for Galaxy Buds discovery, connection,
/// live battery telemetry, nearby device selection, and immediate ANC control reveal.
public struct ConnectionBottomSheet: View {
    @Environment(\.monochromePalette) private var palette
    private let session: BudsSessionViewModel

    @State private var lidOpenProgress: Double = 0.0
    @State private var checkmarkProgress: CGFloat = 0.0
    @State private var dragOffset: CGFloat = 0.0

    public init(session: BudsSessionViewModel) {
        self.session = session
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            // Subtle backdrop scrim
            palette.scrim
                .ignoresSafeArea()
                .onTapGesture {
                    dismissSheet(userCancelled: !session.isConnected)
                }
                .transition(.opacity)

            // Floating bottom sheet surface
            sheetContent
                .offset(y: max(0, dragOffset) + (dragOffset < 0 ? dragOffset * 0.16 : 0))
                .gesture(dismissDragGesture)
                .transition(
                    .asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .move(edge: .bottom).combined(with: .opacity)
                    )
                )
        }
        .onAppear {
            animateOpeningSequence()
        }
        .onChange(of: session.isConnected) { _, isNowConnected in
            if isNowConnected {
                animateConnectedTransition()
            } else {
                checkmarkProgress = 0
            }
        }
    }

    // MARK: - Sheet Body

    private var sheetContent: some View {
        VStack(spacing: 0) {
            // Subtle top grabber pill
            Capsule(style: .continuous)
                .fill(palette.hairline)
                .frame(width: 38, height: 4.5)
                .padding(.top, 12)
                .padding(.bottom, 16)

            // Header: Device Name + Connected Checkmark / Signal & Readiness Status
            headerSection
                .padding(.horizontal, LayoutMetrics.horizontalPadding)

            // Centerpiece: Large Animated Galaxy Buds Charging Case + Opening Lid
            GalaxyBudsIllustrationView(
                style: .caseWithOpeningLid(
                    lidOpenProgress: lidOpenProgress,
                    isConnected: session.isConnected,
                    formFactor: session.activeModel.formFactor,
                    hasBladeLight: session.capabilities.supportsBladeLights
                )
            )
            .padding(.top, 10)
            .padding(.bottom, 6)

            // Battery Strip (Left / Right / Case)
            batteryStrip
                .padding(.top, 6)

            // Actionable Error / Pairing Hint Banner (unboxed clean typography)
            if !session.isConnected, let notice = connectionNoticeText {
                Text(notice)
                    .font(.system(size: 13))
                    .foregroundStyle(palette.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)
                    .padding(.top, 14)
                    .transition(.opacity)
            }

            // Connected State: Smoothly reveal ANC / Listening Mode controls
            if session.isConnected {
                VStack(spacing: 14) {
                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                        .padding(.top, 18)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Noise Control")
                                .font(.system(size: 13, weight: .semibold))
                                .textCase(.uppercase)
                                .tracking(0.4)
                                .foregroundStyle(palette.secondary)
                            Spacer()
                            Text(session.controls.listeningMode.title)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(palette.primary)
                        }

                        MonochromeSegmentedControl(
                            options: session.capabilities.supportedListeningModes,
                            selection: session.controls.listeningMode,
                            title: { $0.shortTitle },
                            onSelect: { mode in
                                session.setListeningMode(mode)
                            }
                        )
                        .disabled(!session.canSendCommands)
                    }
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else if session.discoveredDevices.count > 1 || (session.showAllNearbyDevices && !session.discoveredDevices.isEmpty) {
                nearbySelectorList
                    .padding(.top, 14)
            }

            // Subtle unboxed toggle to reveal renamed or unfiltered nearby BLE devices
            if !session.isConnected {
                Button {
                    withAnimation(Motion.controlSpring) {
                        session.setShowAllNearbyDevices(!session.showAllNearbyDevices)
                    }
                } label: {
                    Text(session.showAllNearbyDevices ? "Show Galaxy Buds Only" : "Renamed earbuds? Show All Nearby Devices")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.secondary)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
            }

            // Action Buttons (Connect / Cancel or Done / Disconnect)
            actionFooter
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .padding(.top, 16)
                .padding(.bottom, 26)
        }
        .frame(maxWidth: .infinity)
        .background(
            UnevenRoundedRectangle(
                topLeadingRadius: 34,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 34,
                style: .continuous
            )
            .fill(palette.sheetBackground)
            .overlay(alignment: .top) {
                UnevenRoundedRectangle(
                    topLeadingRadius: 34,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 34,
                    style: .continuous
                )
                .strokeBorder(palette.hairline, lineWidth: 0.5)
            }
            .ignoresSafeArea(edges: .bottom)
        )
        .animation(Motion.sheetSpring, value: session.isConnected)
        .animation(Motion.sheetSpring, value: session.connectionState)
        .animation(Motion.controlSpring, value: session.lastErrorMessage)
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(spacing: 8) {
            Text(session.displayDeviceName)
                .font(.system(size: 25, weight: .semibold))
                .foregroundStyle(palette.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            if session.isConnected {
                HStack(spacing: 8) {
                    AnimatedGreenCheckmarkView(progress: checkmarkProgress, color: palette.connectedCheckmark)
                        .frame(width: 20, height: 20)

                    Text("Connected")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(palette.primary)

                    if let rssi = session.currentRSSI {
                        Text("·")
                            .foregroundStyle(palette.tertiary)
                        SignalBarsView(quality: SignalQuality(rssi: rssi))
                        Text("\(rssi) dBm")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(palette.secondary)
                            .monospacedDigit()
                    }
                }
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            } else {
                HStack(spacing: 8) {
                    if let candidate = session.activeCandidateDevice {
                        SignalBarsView(quality: candidate.signalQuality)
                        Text("\(candidate.connectionReadinessLabel) · \(candidate.formattedRSSI)")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(palette.secondary)
                            .monospacedDigit()
                    } else if session.connectionState == .scanning {
                        ProgressView()
                            .scaleEffect(0.75)
                            .tint(palette.primary)
                        Text("Searching for Galaxy Buds…")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(palette.secondary)
                    } else {
                        Text(session.connectionState.statusTitle)
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(palette.secondary)
                    }
                }
            }
        }
    }

    private var connectionNoticeText: String? {
        if let err = session.lastErrorMessage, !err.isEmpty {
            return err
        }
        switch session.connectionState {
        case .bluetoothOff, .unauthorized, .unsupported:
            return session.connectionState.detailMessage
        default:
            if let candidate = session.activeCandidateDevice, !candidate.isConnectable {
                return "Battery broadcast detected. Pair your earbuds in iOS Settings → Bluetooth (or open the case / put them in Pairing Mode) to enable full BLE controls."
            }
            if session.activeCandidateDevice == nil && session.connectionState == .scanning {
                return "Pair your Galaxy Buds in iOS Settings → Bluetooth first, then open the case or wear an earbud."
            }
            return nil
        }
    }

    // MARK: - Battery Telemetry Strip

    private var batteryStrip: some View {
        let displayedBattery = effectiveBattery

        return HStack(spacing: 0) {
            sheetBatteryColumn(title: "Left", component: displayedBattery.left)
            verticalHairline
            sheetBatteryColumn(title: "Right", component: displayedBattery.right)
            verticalHairline
            sheetBatteryColumn(title: "Case", component: displayedBattery.chargingCase)
        }
        .padding(.horizontal, LayoutMetrics.horizontalPadding)
    }

    private func sheetBatteryColumn(title: String, component: BatteryComponent) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 3) {
                if component.chargingState == .charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.primary)
                }
                Text(component.formattedPercentage)
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(component.percentage == nil ? palette.tertiary : palette.primary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }

            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var verticalHairline: some View {
        Rectangle()
            .fill(palette.hairline)
            .frame(width: 0.5, height: 32)
    }

    private var effectiveBattery: BudsBatteryState {
        if session.isConnected || session.battery.hasAnyReading {
            return session.battery
        }
        return session.activeCandidateDevice?.advertisedBattery ?? BudsBatteryState()
    }

    // MARK: - Multiple Nearby Devices Selector

    private var nearbySelectorList: some View {
        ScrollView {
            VStack(spacing: 0) {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)

                ForEach(session.discoveredDevices.prefix(6)) { device in
                    let isSelected = device.id == session.activeCandidateDevice?.id
                    Button {
                        session.selectedDiscoveryID = device.id
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 18, weight: .regular))
                                .foregroundStyle(isSelected ? palette.primary : palette.tertiary)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(device.name)
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(palette.primary)
                                    .lineLimit(1)
                                Text(deviceSubtitle(device))
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.secondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            SignalBarsView(quality: device.signalQuality)
                            Text(device.formattedRSSI)
                                .font(.system(size: 13))
                                .foregroundStyle(palette.secondary)
                                .monospacedDigit()
                        }
                        .padding(.horizontal, LayoutMetrics.horizontalPadding)
                        .padding(.vertical, 11)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(MonochromeRowButtonStyle())

                    HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                }
            }
        }
        .frame(maxHeight: 196)
    }

    private func deviceSubtitle(_ device: DiscoveredBudsDevice) -> String {
        if !device.isConfirmedSamsung {
            return device.connectionReadinessLabel
        }
        let base = device.colorName.map { "\(device.model.modelNumber) · \($0)" } ?? device.model.modelNumber
        return "\(base) · \(device.connectionReadinessLabel)"
    }

    // MARK: - Action Buttons

    private var actionFooter: some View {
        VStack(spacing: 10) {
            if session.isConnected {
                Button("Done") {
                    dismissSheet(userCancelled: false)
                }
                .buttonStyle(MonochromePrimaryButtonStyle())

                Button("Disconnect") {
                    session.disconnect()
                }
                .buttonStyle(MonochromeSecondaryButtonStyle())
            } else {
                let isConnecting = session.connectionState == .connecting ||
                    session.connectionState == .discoveringServices ||
                    session.connectionState == .reconnecting

                Button {
                    session.connectToCandidate()
                } label: {
                    HStack(spacing: 10) {
                        if isConnecting {
                            ProgressView()
                                .tint(palette.inversePrimary)
                                .scaleEffect(0.85)
                        }
                        Text(connectButtonTitle)
                    }
                }
                .buttonStyle(MonochromePrimaryButtonStyle())
                .disabled(isConnecting || session.connectionState == .bluetoothOff || session.connectionState == .unauthorized)

                Button("Cancel") {
                    dismissSheet(userCancelled: true)
                }
                .buttonStyle(MonochromeSecondaryButtonStyle())
            }
        }
    }

    private var connectButtonTitle: String {
        switch session.connectionState {
        case .connecting:
            return "Connecting…"
        case .discoveringServices:
            return "Preparing Controls…"
        case .reconnecting:
            return "Reconnecting…"
        default:
            if let candidate = session.activeCandidateDevice {
                return candidate.isConnectable ? "Connect" : "Retry Paired Connection"
            }
            return "Scan Again"
        }
    }

    // MARK: - Interactive Gesture & Animations

    private var dismissDragGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                dragOffset = value.translation.height
            }
            .onEnded { value in
                let shouldDismiss = value.translation.height > 110 || value.predictedEndTranslation.height > 200
                if shouldDismiss {
                    dismissSheet(userCancelled: !session.isConnected)
                } else {
                    withAnimation(Motion.sheetSpring) {
                        dragOffset = 0
                    }
                }
            }
    }

    private func dismissSheet(userCancelled: Bool) {
        withAnimation(Motion.sheetSpring) {
            dragOffset = 0
            session.dismissConnectionSheet(userCancelled: userCancelled)
        }
    }

    private func animateOpeningSequence() {
        lidOpenProgress = 0
        withAnimation(Motion.lidSpring.delay(0.14)) {
            lidOpenProgress = 1.0
        }
        if session.isConnected {
            animateConnectedTransition()
        }
    }

    private func animateConnectedTransition() {
        checkmarkProgress = 0
        withAnimation(.spring(response: 0.55, dampingFraction: 0.76).delay(0.08)) {
            checkmarkProgress = 1.0
        }
    }
}

// MARK: - Smoothly Drawn Apple-Style Green Checkmark

private struct AnimatedGreenCheckmarkView: View {
    let progress: CGFloat
    let color: Color

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.14))
                .scaleEffect(progress > 0 ? 1.0 : 0.6)

            CheckmarkPathShape()
                .trim(from: 0, to: progress)
                .stroke(color, style: StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round))
                .padding(5)
        }
        .accessibilityHidden(true)
    }
}

private struct CheckmarkPathShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.width * 0.14, y: rect.height * 0.54))
        path.addLine(to: CGPoint(x: rect.width * 0.40, y: rect.height * 0.80))
        path.addLine(to: CGPoint(x: rect.width * 0.88, y: rect.height * 0.22))
        return path
    }
}
