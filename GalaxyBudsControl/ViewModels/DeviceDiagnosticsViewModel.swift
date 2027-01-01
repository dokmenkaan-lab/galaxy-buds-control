//
//  DeviceDiagnosticsViewModel.swift
//  GalaxyBudsControl
//
//  Presentation ViewModel for the Device tab: live RSSI analytics, GATT inspection,
//  filtered diagnostic logs, and plain-text report generation.
//

import Foundation
import Observation

@MainActor
@Observable
public final class DeviceDiagnosticsViewModel {
    public var selectedCategory: LogCategory?

    private let session: BudsSessionViewModel

    public init(session: BudsSessionViewModel) {
        self.session = session
    }

    public var filteredLogs: [DeviceLogEntry] {
        guard let selectedCategory else {
            return session.logs
        }
        return session.logs.filter { $0.category == selectedCategory }
    }

    public var averageRSSI: Int? {
        guard !session.rssiHistory.isEmpty else { return session.currentRSSI }
        let sum = session.rssiHistory.reduce(0) { $0 + $1.rssi }
        return sum / session.rssiHistory.count
    }

    public var formattedCurrentRSSI: String {
        guard let rssi = session.currentRSSI else { return "—" }
        return "\(rssi) dBm"
    }

    public var formattedAverageRSSI: String {
        guard let avg = averageRSSI else { return "—" }
        return "\(avg) dBm"
    }

    /// Generates a clean plain-text diagnostic export suitable for `ShareLink` or clipboard copy.
    public func buildDiagnosticReport() -> String {
        let shortVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.5"
        let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "7"
        var lines: [String] = []
        lines.append("Galaxy Buds Control \(shortVersion) (\(buildNumber)) — Diagnostic Report")
        lines.append("Generated: \(Date().ISO8601Format())")
        lines.append("Connection State: \(session.connectionState.statusTitle)")
        lines.append("Device Name: \(session.deviceInfo.name)")
        lines.append("Detected Model: \(session.activeModel.displayName) (\(session.deviceInfo.modelNumber))")
        lines.append("Firmware Version: \(session.deviceInfo.formattedFirmware)")
        if let hw = session.deviceInfo.hardwareRevision {
            lines.append("Hardware Revision: \(hw)")
        }
        if let sw = session.deviceInfo.softwareRevision {
            lines.append("Software Revision: \(sw)")
        }
        if let color = session.deviceInfo.colorName {
            lines.append("Color Finish: \(color)")
        }
        lines.append("Peripheral UUID: \(session.deviceInfo.formattedPeripheralID)")
        lines.append("Samsung Control Pipe (A7A473E9): \(session.deviceInfo.hasSamsungControlPipe ? "Available" : "Unavailable")")
        lines.append("BES Notify CCCD (A7A48322): \(session.deviceInfo.isControlPipeNotifying ? "Subscribed" : "Inactive")")
        lines.append("Active Control Handles: \(session.deviceInfo.activeControlHandleCount) earbud(s)")
        lines.append("Secondary Samsung Pipe (8FE1): \(session.deviceInfo.hasSecondarySamsungPipe ? "Present" : "Not Exposed")")
        lines.append("BLE Write Mode: \(session.bleWriteMode.description)")
        lines.append("Last Command: \(session.lastWriteFeedback ?? "None")")
        lines.append("Inbound Protocol Readback: \(session.deviceInfo.hasReceivedInboundProtocolFrame ? "Active" : "RFCOMM-Only on Current Firmware")")
        lines.append("MTU Write Limit: \(session.deviceInfo.maxWriteLength) bytes")
        lines.append("Current RSSI: \(formattedCurrentRSSI) (\(session.signalQuality.title))")
        lines.append("Battery — Left: \(session.battery.left.formattedPercentage), Right: \(session.battery.right.formattedPercentage), Case: \(session.battery.chargingCase.formattedPercentage)")
        lines.append("Services: \(session.deviceInfo.discoveredServiceUUIDs.joined(separator: ", "))")
        lines.append("")
        lines.append("--- Device Logs (\(filteredLogs.count)) ---")
        for entry in filteredLogs.prefix(200) {
            lines.append(entry.formattedExportLine)
        }
        return lines.joined(separator: "\n")
    }
}
