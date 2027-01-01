//
//  BudsDeviceInfo.swift
//  GalaxyBudsControl
//
//  Hardware, firmware, model identification, color finish, and GATT transport metadata
//  for Samsung Galaxy Buds Pro, Buds2, Buds2 Pro, Buds FE, Buds3, Buds3 Pro, Buds3 FE,
//  Buds4, and Buds4 Pro.
//

import Foundation

/// Metadata collected from BLE Device Information Service (`0x180A`), Samsung advertisements,
/// protocol responses (`0x63`), and GATT service discovery.
public struct BudsDeviceInfo: Codable, Sendable, Equatable {
    public var peripheralID: UUID?
    public var model: GalaxyBudsModel
    public var name: String
    public var modelNumber: String
    public var firmwareVersion: String?
    public var hardwareRevision: String?
    public var softwareRevision: String?
    public var serialNumber: String?
    public var manufacturerName: String
    public var colorName: String?
    public var statusRevision: Int?
    public var hasSamsungControlPipe: Bool
    public var hasSecondarySamsungPipe: Bool
    public var isControlPipeNotifying: Bool
    public var activeControlHandleCount: Int
    public var hasBatteryService: Bool
    public var hasDeviceInfoService: Bool
    public var hasVolumeService: Bool
    public var hasReceivedInboundProtocolFrame: Bool
    public var maxWriteLength: Int
    public var discoveredServiceUUIDs: [String]

    public init(
        peripheralID: UUID? = nil,
        model: GalaxyBudsModel = .buds2Pro,
        name: String = "Galaxy Buds",
        modelNumber: String? = nil,
        firmwareVersion: String? = nil,
        hardwareRevision: String? = nil,
        softwareRevision: String? = nil,
        serialNumber: String? = nil,
        manufacturerName: String = "Samsung Electronics",
        colorName: String? = nil,
        statusRevision: Int? = nil,
        hasSamsungControlPipe: Bool = false,
        hasSecondarySamsungPipe: Bool = false,
        isControlPipeNotifying: Bool = false,
        activeControlHandleCount: Int = 0,
        hasBatteryService: Bool = false,
        hasDeviceInfoService: Bool = false,
        hasVolumeService: Bool = false,
        hasReceivedInboundProtocolFrame: Bool = false,
        maxWriteLength: Int = 20,
        discoveredServiceUUIDs: [String] = []
    ) {
        self.peripheralID = peripheralID
        self.model = model
        self.name = name
        self.modelNumber = modelNumber ?? model.modelNumber
        self.firmwareVersion = firmwareVersion
        self.hardwareRevision = hardwareRevision
        self.softwareRevision = softwareRevision
        self.serialNumber = serialNumber
        self.manufacturerName = manufacturerName
        self.colorName = colorName
        self.statusRevision = statusRevision
        self.hasSamsungControlPipe = hasSamsungControlPipe
        self.hasSecondarySamsungPipe = hasSecondarySamsungPipe
        self.isControlPipeNotifying = isControlPipeNotifying
        self.activeControlHandleCount = activeControlHandleCount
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
