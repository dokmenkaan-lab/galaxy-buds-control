//
//  GalaxyBudsUUIDs.swift
//  GalaxyBudsControl
//
//  Bluetooth GATT service, characteristic, and descriptor UUIDs for
//  Samsung Galaxy Buds2 Pro (SM-R510) over CoreBluetooth BLE.
//

import CoreBluetooth
import Foundation

/// Central registry of Bluetooth SIG and Samsung GATT UUIDs.
/// Uses computed `CBUUID` properties backed by immutable `String` constants
/// to remain strictly Swift 6 concurrency-safe without non-Sendable globals.
public enum GalaxyBudsUUIDs {
    // MARK: - Samsung Private BLE Control Pipe (SM-R510)

    /// Samsung vendor GATT service exposing the bidirectional serial data path over BLE.
    public static let samsungControlServiceString = "A7A473E9-19C6-491B-AEA6-7EA92B8F043A"
    /// Write characteristic (iPhone -> Galaxy Buds2 Pro) accepting framed `FD ... DD` packets.
    public static let samsungWriteCharacteristicString = "A7A48311-19C6-491B-AEA6-7EA92B8F043A"
    /// Notify characteristic (Galaxy Buds2 Pro -> iPhone) for optional inbound packets.
    public static let samsungNotifyCharacteristicString = "A7A48322-19C6-491B-AEA6-7EA92B8F043A"

    public static var samsungControlService: CBUUID {
        CBUUID(string: samsungControlServiceString)
    }

    public static var samsungWriteCharacteristic: CBUUID {
        CBUUID(string: samsungWriteCharacteristicString)
    }

    public static var samsungNotifyCharacteristic: CBUUID {
        CBUUID(string: samsungNotifyCharacteristicString)
    }

    // MARK: - Standard Bluetooth SIG Battery Service (0x180F)

    public static let batteryServiceString = "180F"
    public static let batteryLevelCharacteristicString = "2A19"
    /// Bluetooth Battery Service v1.1 Battery Level Status characteristic (charging state flags).
    public static let batteryLevelStatusCharacteristicString = "2BED"
    /// Characteristic Presentation Format descriptor (distinguishes Left / Right / Case).
    public static let presentationFormatDescriptorString = "2904"

    public static var batteryService: CBUUID {
        CBUUID(string: batteryServiceString)
    }

    public static var batteryLevelCharacteristic: CBUUID {
        CBUUID(string: batteryLevelCharacteristicString)
    }

    public static var batteryLevelStatusCharacteristic: CBUUID {
        CBUUID(string: batteryLevelStatusCharacteristicString)
    }

    public static var presentationFormatDescriptor: CBUUID {
        CBUUID(string: presentationFormatDescriptorString)
    }

    /// Bluetooth SIG GATT Namespace Description codes found in descriptor `0x2904` bytes 5...6 (LE).
    public enum BatteryLocationCode: UInt16, Sendable {
        case left = 0x010D
        case right = 0x010E
        case chargingCase = 0x0110
    }

    // MARK: - Standard Bluetooth SIG Device Information Service (0x180A)

    public static let deviceInformationServiceString = "180A"
    public static let modelNumberCharacteristicString = "2A24"
    public static let serialNumberCharacteristicString = "2A25"
    public static let firmwareRevisionCharacteristicString = "2A26"
    public static let hardwareRevisionCharacteristicString = "2A27"
    public static let softwareRevisionCharacteristicString = "2A28"
    public static let manufacturerNameCharacteristicString = "2A29"

    public static var deviceInformationService: CBUUID {
        CBUUID(string: deviceInformationServiceString)
    }

    public static var modelNumberCharacteristic: CBUUID {
        CBUUID(string: modelNumberCharacteristicString)
    }

    public static var serialNumberCharacteristic: CBUUID {
        CBUUID(string: serialNumberCharacteristicString)
    }

    public static var firmwareRevisionCharacteristic: CBUUID {
        CBUUID(string: firmwareRevisionCharacteristicString)
    }

    public static var hardwareRevisionCharacteristic: CBUUID {
        CBUUID(string: hardwareRevisionCharacteristicString)
    }

    public static var softwareRevisionCharacteristic: CBUUID {
        CBUUID(string: softwareRevisionCharacteristicString)
    }

    public static var manufacturerNameCharacteristic: CBUUID {
        CBUUID(string: manufacturerNameCharacteristicString)
    }

    // MARK: - Supplementary LE Audio Services (Discovery & Connected Peripheral Retrieval)

    public static let volumeControlServiceString = "1844"
    public static let coordinatedSetServiceString = "1846"

    public static var volumeControlService: CBUUID {
        CBUUID(string: volumeControlServiceString)
    }

    public static var coordinatedSetService: CBUUID {
        CBUUID(string: coordinatedSetServiceString)
    }

    /// Services queried via `CBCentralManager.retrieveConnectedPeripherals(withServices:)`
    /// to locate Galaxy Buds2 Pro that are already paired in iOS Bluetooth settings.
    public static var retrievalServices: [CBUUID] {
        [
            samsungControlService,
            batteryService,
            deviceInformationService,
            coordinatedSetService,
            volumeControlService
        ]
    }

    /// Services discovered immediately after a peripheral connects.
    public static var discoveryServices: [CBUUID] {
        [
            samsungControlService,
            batteryService,
            deviceInformationService,
            volumeControlService
        ]
    }
}
