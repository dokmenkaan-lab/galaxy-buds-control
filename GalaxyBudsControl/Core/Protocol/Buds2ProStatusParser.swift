//
//  Buds2ProStatusParser.swift
//  GalaxyBudsControl
//
//  Decodes inbound Samsung Galaxy Buds2 Pro (SM-R510) protocol frames when emitted
//  over the notify characteristic (`A7A48322`).
//

import Foundation

/// Parses inbound `SamsungFrame` packets into strongly typed `InboundBudsEvent` values.
public enum Buds2ProStatusParser {
    /// Parses a validated Samsung frame. Returns `nil` for unrecognised or truncated messages.
    public static func parse(_ frame: SamsungFrame) -> InboundBudsEvent? {
        guard let messageID = frame.knownMessageID else { return nil }
        let bytes = [UInt8](frame.payload)

        switch messageID {
        case .statusUpdated:
            return parseShortStatus(bytes)
        case .extendedStatusUpdated:
            return parseExtendedStatus(bytes)
        case .versionInfo:
            return parseVersionInfo(bytes)
        case .noiseControlsUpdate:
            guard let raw = bytes.first, let mode = ListeningMode(rawValue: raw) else { return nil }
            return .noiseControlChanged(mode)
        case .ambientVolume:
            guard let raw = bytes.first, let level = AmbientVolumeLevel(rawValue: raw) else { return nil }
            return .ambientVolumeChanged(level)
        case .touchUpdated:
            guard let raw = bytes.first else { return nil }
            return .touchLockChanged(isLocked: raw == 0x01)
        case .muteEarbudStatusUpdated:
            guard bytes.count >= 2 else { return nil }
            return .findMuteChanged(leftMuted: bytes[0] != 0, rightMuted: bytes[1] != 0)
        case .universalAck:
            guard let ackedID = bytes.first else { return nil }
            return .acknowledgement(messageID: ackedID, payload: Data(bytes.dropFirst()))
        default:
            return nil
        }
    }

    // MARK: - Message 0x60 (Short Status Update)

    private static func parseShortStatus(_ bytes: [UInt8]) -> InboundBudsEvent? {
        // Layout: [0]=rev, [1]=earType, [2]=leftBat, [3]=rightBat, [4]=coupled, [5]=places, [6]=caseBat, [7]=chargingBits
        guard bytes.count >= 7 else { return nil }
        let placements = decodePlacements(bytes[5])
        let leftBat = placements.left == .disconnected ? nil : validPercent(bytes[2])
        let rightBat = placements.right == .disconnected ? nil : validPercent(bytes[3])
        let hasBudInCase = placements.left == .inOpenCase || placements.left == .inClosedCase ||
            placements.right == .inOpenCase || placements.right == .inClosedCase
        let caseBat = hasBudInCase ? validPercent(bytes[6]) : nil

        let charging = bytes.count >= 8 ? decodeChargingBits(bytes[7], leftBat: leftBat, rightBat: rightBat, caseBat: caseBat) : (nil, nil, nil)

        return .shortStatus(
            leftBattery: leftBat,
            rightBattery: rightBat,
            caseBattery: caseBat,
            leftPlacement: placements.left,
            rightPlacement: placements.right,
            leftCharging: charging.0,
            rightCharging: charging.1,
            caseCharging: charging.2
        )
    }

    // MARK: - Message 0x61 (Extended Status Update — Buds2 Pro SM-R510)

    private static func parseExtendedStatus(_ bytes: [UInt8]) -> InboundBudsEvent? {
        // Common prefix: [0]=rev, [1]=earType, [2]=leftBat, [3]=rightBat, [4]=coupled, [5]=primary, [6]=places, [7]=caseBat
        guard bytes.count >= 13 else { return nil }
        let revision = Int(bytes[0])
        let placements = decodePlacements(bytes[6])
        let leftBat = placements.left == .disconnected ? nil : validPercent(bytes[2])
        let rightBat = placements.right == .disconnected ? nil : validPercent(bytes[3])
        let hasBudInCase = placements.left == .inOpenCase || placements.left == .inClosedCase ||
            placements.right == .inOpenCase || placements.right == .inClosedCase
        let caseBat = hasBudInCase ? validPercent(bytes[7]) : nil

        let eq = EqualizerPreset(rawValue: bytes[9])
        let mode = ListeningMode(rawValue: bytes[12])

        var detectedModel: GalaxyBudsModel?
        var colorName: String?
        if bytes.count >= 16 {
            let colorCode = UInt16(bytes[14]) | (UInt16(bytes[15]) << 8)
            if let match = GalaxyBudsModel.identify(modelColorID: colorCode) {
                detectedModel = match.model
                colorName = match.colorName
            }
        }

        let ambientVolume: AmbientVolumeLevel? = bytes.count > 23 ? AmbientVolumeLevel(rawValue: bytes[23]) : nil
        let voiceDetectEnabled: Bool? = bytes.count > 26 ? (bytes[26] != 0) : nil
        let voiceDetectDuration: VoiceDetectDuration? = bytes.count > 27 ? VoiceDetectDuration(rawValue: bytes[27]) : nil
        let ancWithOneEarbud: Bool? = bytes.count > 28 ? (bytes[28] != 0) : nil
        let doubleTapEdgeVolume: Bool = bytes.count > 32 ? (bytes[32] != 0) : false
        let ambientDuringCalls: Bool? = bytes.count > 33 ? (bytes[33] != 0) : nil
        let extraHighAmbient: Bool? = (revision >= 13 && bytes.count > 45) ? (bytes[45] != 0) : nil

        let touchBits = bytes[10]
        let holdByte = bytes[11]
        let leftHold = TouchHoldAction(rawValue: (holdByte >> 4) & 0x0F) ?? .switchNoiseControls
        let rightHold = TouchHoldAction(rawValue: holdByte & 0x0F) ?? .switchNoiseControls

        var leftCycle = TouchHoldNoiseCycle()
        var rightCycle = TouchHoldNoiseCycle()
        if bytes.count > 21 {
            let cycleByte = bytes[21]
            leftCycle = TouchHoldNoiseCycle(
                anc: (cycleByte & 0x01) != 0,
                ambient: (cycleByte & 0x02) != 0,
                adaptive: false,
                off: (cycleByte & 0x04) != 0
            )
            rightCycle = TouchHoldNoiseCycle(
                anc: (cycleByte & 0x10) != 0,
                ambient: (cycleByte & 0x20) != 0,
                adaptive: false,
                off: (cycleByte & 0x40) != 0
            )
        }

        let touchControls = TouchControlsState(
            touchEnabled: (touchBits & 0x80) != 0,
            singleTap: (touchBits & 0x08) != 0,
            doubleTap: (touchBits & 0x04) != 0,
            tripleTap: (touchBits & 0x02) != 0,
            touchAndHold: (touchBits & 0x01) != 0,
            doubleTapInCalls: (touchBits & 0x10) != 0,
            touchAndHoldInCalls: (touchBits & 0x20) != 0,
            leftHoldAction: leftHold,
            rightHoldAction: rightHold,
            leftNoiseCycle: leftCycle,
            rightNoiseCycle: rightCycle,
            doubleTapEdgeVolume: doubleTapEdgeVolume
        )

        let charging: (ChargingState?, ChargingState?, ChargingState?)
        if revision >= 11, bytes.count > 43 {
            charging = decodeChargingBits(bytes[43], leftBat: leftBat, rightBat: rightBat, caseBat: caseBat)
        } else {
            charging = (nil, nil, nil)
        }

        return .extendedStatus(
            revision: revision,
            leftBattery: leftBat,
            rightBattery: rightBat,
            caseBattery: caseBat,
            leftPlacement: placements.left,
            rightPlacement: placements.right,
            listeningMode: mode,
            equalizerPreset: eq,
            ambientVolume: ambientVolume,
            extraHighAmbient: extraHighAmbient,
            ambientDuringCalls: ambientDuringCalls,
            ancWithOneEarbud: ancWithOneEarbud,
            voiceDetectEnabled: voiceDetectEnabled,
            voiceDetectDuration: voiceDetectDuration,
            touchControls: touchControls,
            leftCharging: charging.0,
            rightCharging: charging.1,
            caseCharging: charging.2,
            detectedModel: detectedModel,
            colorName: colorName
        )
    }

    // MARK: - Message 0x63 (Version Info)

    private static func parseVersionInfo(_ bytes: [UInt8]) -> InboundBudsEvent? {
        if bytes.count >= 8 {
            let asciiCandidate = String(bytes: bytes, encoding: .utf8)?
                .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines))
            let knownPrefixes = ["R190", "R177", "R510", "R400", "R410", "R530", "R630", "R420", "R540", "R640"]
            if let asciiCandidate, knownPrefixes.contains(where: { asciiCandidate.contains($0) }) {
                return .versionInfo(leftFirmware: asciiCandidate, rightFirmware: asciiCandidate)
            }
        }
        guard bytes.count >= 10 else { return nil }
        let leftSW = decodeSamsungBuildCode(prefix: "R510XXU", b0: bytes[2], b1: bytes[3], b2: bytes[4])
        let rightSW = decodeSamsungBuildCode(prefix: "R510XXU", b0: bytes[5], b1: bytes[6], b2: bytes[7])
        return .versionInfo(leftFirmware: leftSW, rightFirmware: rightSW)
    }

    // MARK: - Helpers

    private static func validPercent(_ byte: UInt8) -> Int? {
        byte <= 100 ? Int(byte) : nil
    }

    private static func decodePlacements(_ byte: UInt8) -> (left: EarbudPlacement, right: EarbudPlacement) {
        let leftRaw = (byte >> 4) & 0x0F
        let rightRaw = byte & 0x0F
        return (
            EarbudPlacement(rawValue: leftRaw) ?? .disconnected,
            EarbudPlacement(rawValue: rightRaw) ?? .disconnected
        )
    }

    private static func decodeChargingBits(
        _ bitmask: UInt8,
        leftBat: Int?,
        rightBat: Int?,
        caseBat: Int?
    ) -> (ChargingState?, ChargingState?, ChargingState?) {
        let leftIsCharging = (bitmask & 0x10) != 0
        let rightIsCharging = (bitmask & 0x04) != 0
        let caseIsCharging = (bitmask & 0x01) != 0

        let leftState: ChargingState = leftIsCharging ? ((leftBat == 100) ? .fullyCharged : .charging) : .discharging
        let rightState: ChargingState = rightIsCharging ? ((rightBat == 100) ? .fullyCharged : .charging) : .discharging
        let caseState: ChargingState = caseIsCharging ? ((caseBat == 100) ? .fullyCharged : .charging) : .discharging
        return (leftState, rightState, caseState)
    }

    private static func decodeSamsungBuildCode(prefix: String, b0: UInt8, b1: UInt8, b2: UInt8) -> String {
        let revisionDigit = Int(b0 & 0x0F)
        let yearAlphabet = Array("OPQRSTUVWXYZABCDEFGHIJKLMN")
        let monthAlphabet = Array("ABCDEFGHIJKL")
        let yearChar = yearAlphabet[Int(b1 >> 4) % yearAlphabet.count]
        let monthChar = monthAlphabet[Int(b1 & 0x0F) % monthAlphabet.count]
        let buildChar = String(format: "%X", b2 & 0x0F)
        return "\(prefix)\(revisionDigit)A\(yearChar)\(monthChar)\(buildChar)"
    }
}
