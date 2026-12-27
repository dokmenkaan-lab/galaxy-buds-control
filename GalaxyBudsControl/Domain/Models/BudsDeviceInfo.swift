//
//  BudsDeviceInfo.swift
//  GalaxyBudsControl
//
//  Hardware, firmware, color finish, and GATT transport metadata for Galaxy Buds2 Pro.
//

import Foundation

/// Color finish variants broadcast in Samsung's Easy Setup BLE advertisement (model IDs 325...328).
public enum Buds2ProColorVariant: UInt16, Codable, Sendable, Equatable {
    case unknown = 325   // 0x0145
    case graphite = 326  // 0x0146
    case white = 327     // 0x0147
    case boraPurple = 328 // 0x0148

    public var displayName: String {
        switch self {
        case .unknown:
            return "Standard"
        case .graphite:
            return "Graphite"
        case .white:
            return "White"
        case .boraPurple:
            return "Bora Purple"
        }
    }
}

/// Metadata collected from BLE Device Information Service (`0x180A`),
/// Samsung protocol responses (`0x63`), and GATT service discovery.
public struct BudsDeviceInfo: Codable, Sendable, Equatable {
    public var peripheralID: UUID?
    public var name: String
    public var modelNumber: String
    public var firmwareVersion: String?
    public var hardwareRevision: String?
    public var softwareRevision: String?
    public var serialNumber: String?
    public var manufacturerName: String
    public var colorVariant: Buds2ProColorVariant?
    public var statusRevision: Int?
    public var hasSamsungControlPipe: Bool
    public var hasBatteryService: Bool
    public var hasDeviceInfoService: Bool
    public var hasVolumeService: Bool
    public var hasReceivedInboundProtocolFrame: Bool
    public var maxWriteLength: Int
    public var discoveredServiceUUIDs: [String]

    public init(
        peripheralID: UUID? = nil,
        name: String = "Galaxy Buds2 Pro",
        modelNumber: String = "SM-R510",
        firmwareVersion: String? = nil,
        hardwareRevision: String? = nil,
        softwareRevision: String? = nil,
        serialNumber: String? = nil,
        manufacturerName: String = "Samsung Electronics",
        colorVariant: Buds2ProColorVariant? = nil,
        statusRevision: Int? = nil,
        hasSamsungControlPipe: Bool = false,
        hasBatteryService: Bool = false,
        hasDeviceInfoService: Bool = false,
        hasVolumeService: Bool = false,
        hasReceivedInboundProtocolFrame: Bool = false,
        maxWriteLength: Int = 20,
        discoveredServiceUUIDs: [String] = []
    ) {
        self.peripheralID = peripheralID
        self.name = name
        self.modelNumber = modelNumber
        self.firmwareVersion = firmwareVersion
        self.hardwareRevision = hardwareRevision
        self.softwareRevision = softwareRevision
        self.serialNumber = serialNumber
        self.manufacturerName = manufacturerName
        self.colorVariant = colorVariant
        self.statusRevision = statusRevision
        self.hasSamsungControlPipe = hasSamsungControlPipe
        self.hasBatteryService = hasBatteryService
        self.hasDeviceInfoService = hasDeviceInfoService
        self.hasVolumeService = hasVolumeService
        self.hasReceivedInboundProtocolFrame = hasReceivedInboundProtocolFrame
        self.maxWriteLength = maxWriteLength
        self.discoveredServiceUUIDs = discoveredServiceUUIDs
    }

    public var formattedFirmware: String {
        firmwareVersion ?? "Unavailable"
    }

    public var formattedPeripheralID: String {
        peripheralID?.uuidString ?? "Not Assigned"
    }
}
