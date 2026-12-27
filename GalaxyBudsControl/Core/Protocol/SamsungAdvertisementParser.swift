//
//  SamsungAdvertisementParser.swift
//  GalaxyBudsControl
//
//  Parses Samsung BLE Easy Setup manufacturer advertisements (company ID 0x0075)
//  and service data to identify Galaxy Buds2 Pro (SM-R510), detect case lid open
//  events, and decode advertised battery levels.
//

import Foundation

/// Parsed metadata from a Samsung Galaxy Buds2 Pro BLE advertisement packet.
public struct ParsedBudsAdvertisement: Sendable, Equatable {
    public let isSamsungBuds: Bool
    public let isBuds2Pro: Bool
    public let modelColorID: UInt16?
    public let colorVariant: Buds2ProColorVariant?
    public let isLidOpenPopupInvited: Bool
    public let caseBattery: Int?
    public let leftBattery: Int?
    public let rightBattery: Int?

    public var hasBatteryReadings: Bool {
        caseBattery != nil || leftBattery != nil || rightBattery != nil
    }
}

/// Decodes Samsung BLE manufacturer data (`0x0075`) and `A7A473E9` service data.
public enum SamsungAdvertisementParser {
    /// Samsung Electronics Bluetooth SIG Company Identifier (`0x0075`, little-endian `[0x75, 0x00]`).
    public static let samsungCompanyID: [UInt8] = [0x75, 0x00]
    /// Samsung Easy Setup Nearby advertisement type header (`0x42, 0x09`).
    public static let easySetupHeader: [UInt8] = [0x42, 0x09]
    /// Model/color ID range assigned to Samsung Galaxy Buds2 Pro (SM-R510): 325...328 (`0x0145...0x0148`).
    public static let buds2ProModelRange: ClosedRange<UInt16> = 0x0145...0x0148

    /// Parses CoreBluetooth manufacturer data and optional Samsung service data.
    public static func parse(
        manufacturerData: Data?,
        serviceData: Data? = nil,
        advertisedName: String? = nil
    ) -> ParsedBudsAdvertisement? {
        var modelColorID: UInt16?
        var isSamsungBuds = false
        var isLidOpenPopupInvited = false
        var caseBattery: Int?
        var leftBattery: Int?
        var rightBattery: Int?

        // 1. Check `A7A473E9` service data (2-byte big-endian model/color ID prefix).
        if let serviceData, serviceData.count >= 2 {
            let bytes = [UInt8](serviceData)
            let candidateID = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
            if buds2ProModelRange.contains(candidateID) {
                modelColorID = candidateID
                isSamsungBuds = true
            }
        }

        // 2. Check Samsung manufacturer data (Company ID 0x0075 + Easy Setup header 0x42 0x09).
        if let manufacturerData, manufacturerData.count >= 4 {
            let bytes = [UInt8](manufacturerData)
            if bytes[0] == samsungCompanyID[0],
               bytes[1] == samsungCompanyID[1],
               bytes[2] == easySetupHeader[0],
               bytes[3] == easySetupHeader[1] {
                isSamsungBuds = true

                // Model/color ID is encoded big-endian at bytes 14...15 in the concatenated blob.
                if bytes.count >= 16 {
                    let parsedID = (UInt16(bytes[14]) << 8) | UInt16(bytes[15])
                    if parsedID > 0 {
                        modelColorID = parsedID
                    }
                }

                // Popup invitation bit: payload byte 15 (overall offset 17) has MSB clear (0x3C)
                // when the case lid opens and invites a pairing/connection sheet; 0xBC when suppressed.
                if bytes.count >= 18 {
                    let popupFlagByte = bytes[17]
                    if (popupFlagByte & 0x80) == 0 {
                        isLidOpenPopupInvited = true
                    }
                }

                // iOS concatenates the 26-byte advertising packet and the 13-byte scan response (total 39 bytes)
                // when the charging case is open. The scan response carries:
                // [status(1)] [setToken(6)] [case(1)] [budA(1)] [budB(1)] [suffix(3)]
                if bytes.count >= 36 {
                    isLidOpenPopupInvited = true
                    let blockStart = bytes.count >= 39 ? (bytes.count - 13) : 26
                    if blockStart + 10 <= bytes.count {
                        let rawCase = bytes[blockStart + 7]
                        let rawLeft = bytes[blockStart + 8]
                        let rawRight = bytes[blockStart + 9]
                        caseBattery = rawCase <= 100 ? Int(rawCase) : nil
                        leftBattery = rawLeft <= 100 ? Int(rawLeft) : nil
                        rightBattery = rawRight <= 100 ? Int(rawRight) : nil
                    }
                }
            }
        }

        // 3. Name-based fallback for renamed or generic advertisements.
        let nameMatchesBuds2Pro: Bool
        if let advertisedName {
            let lowered = advertisedName.lowercased()
            nameMatchesBuds2Pro = lowered.contains("buds2 pro") || lowered.contains("sm-r510")
            if lowered.contains("galaxy buds") {
                isSamsungBuds = true
            }
        } else {
            nameMatchesBuds2Pro = false
        }

        let isBuds2Pro: Bool
        if let modelColorID {
            isBuds2Pro = buds2ProModelRange.contains(modelColorID)
        } else {
            isBuds2Pro = nameMatchesBuds2Pro
        }

        guard isSamsungBuds || isBuds2Pro else { return nil }

        return ParsedBudsAdvertisement(
            isSamsungBuds: isSamsungBuds,
            isBuds2Pro: isBuds2Pro,
            modelColorID: modelColorID,
            colorVariant: modelColorID.flatMap { Buds2ProColorVariant(rawValue: $0) },
            isLidOpenPopupInvited: isLidOpenPopupInvited,
            caseBattery: caseBattery,
            leftBattery: leftBattery,
            rightBattery: rightBattery
        )
    }
}
