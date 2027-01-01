//
//  DeviceView.swift
//  GalaxyBudsControl
//
//  Unboxed Apple Settings-inspired Device inspection screen showing Firmware,
//  Bluetooth GATT telemetry, live RSSI signal history, and filterable Device Logs.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public struct DeviceView: View {
    @Environment(\.monochromePalette) private var palette
    private let session: BudsSessionViewModel
    private let diagnostics: DeviceDiagnosticsViewModel
    @State private var didCopyLog = false

    public init(session: BudsSessionViewModel, diagnostics: DeviceDiagnosticsViewModel) {
        self.session = session
        self.diagnostics = diagnostics
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Device")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(palette.primary)
                    Spacer()
                    if session.isConnected {
                        Button("Refresh") {
                            session.refreshTelemetry()
                        }
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(palette.primary)
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 22)
                .padding(.horizontal, LayoutMetrics.horizontalPadding)

                // 1. Firmware & Hardware
                firmwareSection
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                // 2. Bluetooth Information
                bluetoothSection
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                // 3. Live RSSI Signal
                rssiSection
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, LayoutMetrics.sectionSpacing)

                // 4. Device Logs
                logsSection
                    .padding(.bottom, 44)
            }
        }
        .scrollIndicators(.hidden)
        .background(palette.background.ignoresSafeArea())
    }

    // MARK: - 1. Firmware & Hardware

    private var firmwareSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            MinimalSectionHeader("Firmware")

            Menu {
                ForEach(GalaxyBudsModel.allCases) { model in
                    Button {
                        session.selectModelOverride(model)
                    } label: {
                        if model == session.activeModel {
                            Label("\(model.displayName) (\(model.modelNumber))", systemImage: "checkmark")
                        } else {
                            Text("\(model.displayName) (\(model.modelNumber))")
                        }
                    }
                }
            } label: {
                HStack(spacing: 12) {
                    Text("Model Profile")
                        .font(.system(size: 16))
                        .foregroundStyle(palette.primary)
                    Spacer()
                    Text(session.activeModel.displayName)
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

            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            MinimalInfoRow("Model Number", value: session.deviceInfo.modelNumber, monospacedValue: true)
            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            MinimalInfoRow("Firmware Version", value: session.deviceInfo.formattedFirmware, monospacedValue: true)

            if let hardware = session.deviceInfo.hardwareRevision {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                MinimalInfoRow("Hardware Revision", value: hardware, monospacedValue: true)
            }

            if let software = session.deviceInfo.softwareRevision {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                MinimalInfoRow("Software Revision", value: software, monospacedValue: true)
            }

            if let color = session.deviceInfo.colorName {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                MinimalInfoRow("Finish", value: color)
            }

            if let serial = session.deviceInfo.serialNumber {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                MinimalInfoRow("Serial Number", value: serial, monospacedValue: true)
            }

            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
            MinimalInfoRow("Manufacturer", value: session.deviceInfo.manufacturerName)
        }
    }

    // MARK: - 2. Bluetooth Information

    private var bluetoothSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            MinimalSectionHeader("Bluetooth Information")

            MinimalInfoRow("State", value: session.connectionState.statusTitle)
            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            MinimalInfoRow("Device Name", value: session.displayDeviceName)
            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            MinimalInfoRow("Peripheral UUID", value: session.deviceInfo.formattedPeripheralID, monospacedValue: true)
            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            #if os(macOS)
            MinimalInfoRow(
                "Control Pipe",
                value: session.deviceInfo.hasSamsungControlPipe ? "Ready (RFCOMM / BLE)" : "Unavailable"
            )
            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            MinimalInfoRow(
                "State Readback",
                value: session.deviceInfo.hasReceivedInboundProtocolFrame
                    ? "Live Hardware Sync"
                    : "Waiting for Status Frame"
            )
            #else
            MinimalInfoRow(
                "Control Pipe (A7A4)",
                value: controlPipeSummary
            )
            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            MinimalInfoRow(
                "State Readback",
                value: session.deviceInfo.hasReceivedInboundProtocolFrame
                    ? "Live BLE Notify"
                    : "Write-Only (RFCOMM Restricted on iOS)"
            )
            #endif
            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            MinimalInfoRow("Last Command", value: session.lastWriteFeedback ?? "None")
            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            MinimalInfoRow("ATT Write Limit", value: "\(session.deviceInfo.maxWriteLength) bytes", monospacedValue: true)

            if !session.deviceInfo.discoveredServiceUUIDs.isEmpty {
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                MinimalInfoRow(
                    "GATT Services",
                    value: session.deviceInfo.discoveredServiceUUIDs.joined(separator: ", "),
                    monospacedValue: true
                )
            }

            HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("BLE Write Mode")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(palette.secondary)
                    Spacer()
                    Text(session.bleWriteMode.description)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.tertiary)
                }

                MonochromeSegmentedControl(
                    options: BLEWriteMode.allCases,
                    selection: session.bleWriteMode,
                    title: { $0.title },
                    onSelect: { mode in
                        session.setBLEWriteMode(mode)
                    }
                )
            }
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
            .padding(.vertical, 14)

            VStack(spacing: 10) {
                if session.isConnected {
                    if !session.deviceInfo.hasSamsungControlPipe {
                        Button("Retry Control Pipe Discovery") {
                            session.retryControlPipe()
                        }
                        .buttonStyle(MonochromePrimaryButtonStyle())
                    } else {
                        Button("Run Hardware Protocol Probe") {
                            session.runProtocolProbe()
                        }
                        .buttonStyle(MonochromeSecondaryButtonStyle())

                        Button("Send 0x88 Handshake (Optional)") {
                            session.sendManagerHandshake()
                        }
                        .buttonStyle(MonochromeSecondaryButtonStyle())
                    }

                    Button("Disconnect") {
                        session.disconnect()
                    }
                    .buttonStyle(MonochromeSecondaryButtonStyle())
                } else {
                    Button("Connect") {
                        session.presentConnectionSheet()
                    }
                    .buttonStyle(MonochromePrimaryButtonStyle())
                }
            }
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
            .padding(.top, 12)
        }
    }

    private var controlPipeSummary: String {
        guard session.deviceInfo.hasSamsungControlPipe else {
            return "Unavailable"
        }
        var tags: [String] = []
        if session.deviceInfo.activeControlHandleCount > 1 {
            tags.append("\(session.deviceInfo.activeControlHandleCount) Buds")
        }
        if session.deviceInfo.isControlPipeNotifying {
            tags.append("CCCD On")
        }
        if session.deviceInfo.hasSecondarySamsungPipe {
            tags.append("+8FE1")
        }
        return tags.isEmpty ? "Available" : "Available (\(tags.joined(separator: " · ")))"
    }

    // MARK: - 3. Live RSSI Signal

    private var rssiSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            MinimalSectionHeader(
                "Signal (RSSI)",
                trailing: session.signalQuality.title
            )

            HStack(alignment: .lastTextBaseline, spacing: 14) {
                Text(diagnostics.formattedCurrentRSSI)
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(session.currentRSSI == nil ? palette.tertiary : palette.primary)
                    .monospacedDigit()
                    .contentTransition(.numericText())

                SignalBarsView(quality: session.signalQuality)

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("Average")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.tertiary)
                    Text(diagnostics.formattedAverageRSSI)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(palette.secondary)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, LayoutMetrics.horizontalPadding)

            SignalSparklineView(samples: session.rssiHistory)
                .frame(height: 62)
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
        }
    }

    // MARK: - 4. Device Logs

    private var logsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("DEVICE LOGS")
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(0.4)
                    .foregroundStyle(palette.secondary)

                Spacer()

                Button(didCopyLog ? "Copied" : "Copy") {
                    copyDiagnosticsToClipboard()
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(palette.primary)

                Text("·")
                    .foregroundStyle(palette.tertiary)

                ShareLink(item: diagnostics.buildDiagnosticReport()) {
                    Text("Export")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.primary)
                }

                if !session.logs.isEmpty {
                    Text("·")
                        .foregroundStyle(palette.tertiary)
                    Button("Clear") {
                        session.clearLogs()
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.secondary)
                }
            }
            .padding(.horizontal, LayoutMetrics.horizontalPadding)

            // Monochrome category filter bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    categoryFilterPill(title: "All", category: nil)
                    ForEach(LogCategory.allCases) { category in
                        categoryFilterPill(title: category.rawValue, category: category)
                    }
                }
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
            }

            if diagnostics.filteredLogs.isEmpty {
                Text("No diagnostic events recorded yet.")
                    .font(.system(size: 14))
                    .foregroundStyle(palette.tertiary)
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)
                    .padding(.vertical, 16)
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(diagnostics.filteredLogs.prefix(80)) { entry in
                        logRow(entry)
                        HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                    }
                }
            }
        }
    }

    private func categoryFilterPill(title: String, category: LogCategory?) -> some View {
        let isSelected = diagnostics.selectedCategory == category
        return Button {
            withAnimation(Motion.controlSpring) {
                diagnostics.selectedCategory = category
            }
        } label: {
            Text(title)
                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? palette.inversePrimary : palette.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? palette.primary : palette.controlTrack)
                )
        }
        .buttonStyle(.plain)
    }

    private func logRow(_ entry: DeviceLogEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(entry.category.rawValue)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.primary)
                    .frame(width: 30, alignment: .leading)

                Text(entry.message)
                    .font(.system(size: 13))
                    .foregroundStyle(palette.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                Text(entry.shortTimeString)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(palette.tertiary)
            }

            if let hex = entry.hexPayload, !hex.isEmpty {
                Text(hex)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(palette.secondary)
                    .padding(.leading, 38)
            }
        }
        .padding(.horizontal, LayoutMetrics.horizontalPadding)
        .padding(.vertical, 10)
    }

    private func copyDiagnosticsToClipboard() {
        let report = diagnostics.buildDiagnosticReport()
        #if canImport(UIKit)
        UIPasteboard.general.string = report
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        #endif
        didCopyLog = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            didCopyLog = false
        }
    }
}
