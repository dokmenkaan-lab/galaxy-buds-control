//
//  GalaxyBudsUUIDs.swift
//  GalaxyBudsControl
//
//  Bluetooth GATT service, characteristic, and descriptor UUIDs for
//  Samsung Galaxy Buds Pro, Buds2, Buds2 Pro, Buds FE, Buds3, Buds3 Pro,
//  Buds3 FE, Buds4, and Buds4 Pro over CoreBluetooth BLE.
//

import CoreBluetooth
import Foundation

/// Central registry of Bluetooth SIG and Samsung GATT UUIDs.
/// Uses computed `CBUUID` properties backed by immutable `String` constants
/// to remain strictly Swift 6 concurrency-safe without non-Sendable globals.
public enum GalaxyBudsUUIDs {
    // MARK: - Samsung Bluetooth Classic RFCOMM / SPP Service UUIDs (macOS & Windows)

    /// Primary Samsung SPP RFCOMM UUID for Buds2, Buds2 Pro, Buds FE, Buds Core, Buds3, Buds3 Pro, Buds3 FE, Buds4, and Buds4 Pro.
    public static let samsungRFCOMMNewUUIDString = "2E73A4AD-332D-41FC-90E2-16BEF06523F2"
    /// Standard Bluetooth SIG SPP RFCOMM UUID (primary for Galaxy Buds Pro; fallback for all generations).
    public static let samsungRFCOMMStandardUUIDString = "00001101-0000-1000-8000-00805F9B34FB"
    /// Samsung SMEP alternative RFCOMM SPP UUID.
    public static let samsungRFCOMMSmepUUIDString = "F8620674-A1ED-41AB-A8B9-DE9AD655729D"
    /// Legacy Samsung SPP RFCOMM UUID fallback.
    public static let samsungRFCOMMLegacyUUIDString = "00001102-0000-1000-8000-00805F9B34FD"

    /// Ordered RFCOMM service UUIDs queried when connecting over Bluetooth Classic SPP on macOS/Windows.
    public static let rfcommServiceUUIDStrings: [String] = [
        samsungRFCOMMNewUUIDString,
        samsungRFCOMMStandardUUIDString,
        samsungRFCOMMSmepUUIDString,
        samsungRFCOMMLegacyUUIDString
    ]

    // MARK: - Samsung Private BLE Control Pipe

    /// Samsung vendor GATT service exposing the serial data path over BLE.
    public static let samsungControlServiceString = "A7A473E9-19C6-491B-AEA6-7EA92B8F043A"
    /// Write characteristic (iPhone -> Galaxy Buds) accepting framed `FD ... DD` packets.
    public static let samsungWriteCharacteristicString = "A7A48311-19C6-491B-AEA6-7EA92B8F043A"
    /// Notify characteristic (Galaxy Buds -> iPhone) activating the BES datapath server CCCD.
    public static let samsungNotifyCharacteristicString = "A7A48322-19C6-491B-AEA6-7EA92B8F043A"

    /// Secondary Samsung 16-bit GATT service observed on Galaxy Buds2 Pro (`SM-R510`).
    public static let samsungSecondaryControlServiceString = "8FE1"
    /// Write characteristic inside Samsung `8FE1`.
    public static let samsungSecondaryWriteCharacteristicString = "8FCC"
    /// Notify characteristic inside Samsung `8FE1`.
    public static let samsungSecondaryNotifyCharacteristicString = "8FCB"

    public static var samsungControlService: CBUUID {
        CBUUID(string: samsungControlServiceString)
    }

    public static var samsungWriteCharacteristic: CBUUID {
        CBUUID(string: samsungWriteCharacteristicString)
    }

    public static var samsungNotifyCharacteristic: CBUUID {
        CBUUID(string: samsungNotifyCharacteristicString)
    }

    public static var samsungSecondaryControlService: CBUUID {
        CBUUID(string: samsungSecondaryControlServiceString)
    }

    public static var samsungSecondaryWriteCharacteristic: CBUUID {
        CBUUID(string: samsungSecondaryWriteCharacteristicString)
    }

    public static var samsungSecondaryNotifyCharacteristic: CBUUID {
        CBUUID(string: samsungSecondaryNotifyCharacteristicString)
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

    // MARK: - LE Audio & Coordinated Set Services (Buds2 Pro / Buds3 / Buds4)

    public static let volumeControlServiceString = "1844"
    public static let coordinatedSetServiceString = "1846"
    public static let microphoneControlServiceString = "184D"
    public static let audioStreamControlServiceString = "184E"
    public static let broadcastAudioScanServiceString = "184F"
    public static let publishedAudioCapabilitiesServiceString = "1850"
    public static let commonAudioServiceString = "1853"

    public static var volumeControlService: CBUUID { CBUUID(string: volumeControlServiceString) }
    public static var coordinatedSetService: CBUUID { CBUUID(string: coordinatedSetServiceString) }
    public static var microphoneControlService: CBUUID { CBUUID(string: microphoneControlServiceString) }
    public static var audioStreamControlService: CBUUID { CBUUID(string: audioStreamControlServiceString) }
    public static var broadcastAudioScanService: CBUUID { CBUUID(string: broadcastAudioScanServiceString) }
    public static var publishedAudioCapabilitiesService: CBUUID { CBUUID(string: publishedAudioCapabilitiesServiceString) }
    public static var commonAudioService: CBUUID { CBUUID(string: commonAudioServiceString) }

    public static var leAudioServices: Set<CBUUID> {
        [
            volumeControlService,
            coordinatedSetService,
            microphoneControlService,
            audioStreamControlService,
            broadcastAudioScanService,
            publishedAudioCapabilitiesService,
            commonAudioService
        ]
    }

    /// Primary Samsung GATT query: ANY peripheral returned by `retrieveConnectedPeripherals`
    /// for this UUID is unconditionally a Samsung Galaxy Buds peripheral (even if renamed).
    public static var samsungPrimaryRetrievalServices: [CBUUID] {
        [samsungControlService]
    }

    /// Secondary LE Audio and standard GATT services queried via `retrieveConnectedPeripherals`
    /// to locate paired Galaxy Buds across all iOS versions and firmware builds.
    public static var secondaryRetrievalServices: [CBUUID] {
        [
            coordinatedSetService,
            volumeControlService,
            audioStreamControlService,
            broadcastAudioScanService,
            publishedAudioCapabilitiesService,
            microphoneControlService,
            commonAudioService,
            batteryService,
            deviceInformationService
        ]
    }

    /// Combined retrieval service list.
    public static var retrievalServices: [CBUUID] {
        samsungPrimaryRetrievalServices + secondaryRetrievalServices
    }
}
