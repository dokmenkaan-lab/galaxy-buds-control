//
//  DeviceLogEntry.swift
//  GalaxyBudsControl
//
//  Structured diagnostic log entry for BLE lifecycle, GATT reads, and protocol TX/RX frames.
//

import Foundation

/// Severity/category classification for device diagnostic logs.
public enum LogCategory: String, CaseIterable, Codable, Sendable, Identifiable {
    case bluetooth = "BLE"
    case tx = "TX"
    case rx = "RX"
    case battery = "BAT"
    case system = "SYS"
    case error = "ERR"

    public var id: String { rawValue }
}

/// Immutable diagnostic entry displayed in the Device screen and exportable as plain text.
public struct DeviceLogEntry: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let category: LogCategory
    public let message: String
    public let hexPayload: String?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        category: LogCategory,
        message: String,
        hexPayload: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.category = category
        self.message = message
        self.hexPayload = hexPayload
    }

    /// Formats the log line for clipboard copy or share sheet export.
    public var formattedExportLine: String {
        let time = timestamp.ISO8601Format(.iso8601(timeZone: .current, includingFractionalSeconds: true))
        if let hexPayload, !hexPayload.isEmpty {
            return "[\(time)] [\(category.rawValue)] \(message) | \(hexPayload)"
        }
        return "[\(time)] [\(category.rawValue)] \(message)"
    }

    public var shortTimeString: String {
        timestamp.formatted(
            .dateTime
                .hour(.twoDigits(amPM: .omitted))
                .minute(.twoDigits)
                .second(.twoDigits)
        )
    }
}
