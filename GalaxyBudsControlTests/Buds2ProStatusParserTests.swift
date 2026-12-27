//
//  Buds2ProStatusParserTests.swift
//  GalaxyBudsControlTests
//
//  Verifies decoding of Samsung 0x60/0x61 status frames, 0x0075 Easy Setup BLE
//  advertisements, and Bluetooth BAS v1.1 charging inference.
//

import Foundation
import XCTest
@testable import GalaxyBudsControl

final class Buds2ProStatusParserTests: XCTestCase {
    func testExtendedStatusParserDecodesBuds2ProRevision13Payload() {
        var payload = [UInt8](repeating: 0, count: 46)
        payload[0] = 13           // Revision
        payload[2] = 84           // Left battery 84%
        payload[3] = 88           // Right battery 88%
        payload[6] = 0x31         // Left inOpenCase (3), Right inEar (1)
        payload[7] = 65           // Case battery 65% (valid because left is in case)
        payload[9] = EqualizerPreset.dynamic.rawValue
        payload[10] = 0x8F        // Unlocked + single/double/triple/hold enabled
        payload[11] = 0x23        // Left: switchNoiseControls (2), Right: volume (3)
        payload[12] = ListeningMode.anc.rawValue
        payload[14] = 0x46        // Color 326 (0x0146 = Graphite) little-endian
        payload[15] = 0x01
        payload[23] = AmbientVolumeLevel.high.rawValue
        payload[26] = 1           // Voice Detect on
        payload[27] = VoiceDetectDuration.tenSeconds.rawValue
        payload[28] = 1           // ANC with one earbud on
        payload[32] = 1           // Double-tap edge volume on
        payload[33] = 1           // Ambient during calls on
        payload[43] = 0x11        // Left charging (0x10) + Case charging (0x01)
        payload[45] = 1           // Extra high ambient on

        let frame = SamsungFrame(messageID: SamsungMessageID.extendedStatusUpdated.rawValue, payload: Data(payload))
        let event = Buds2ProStatusParser.parse(frame)

        guard case let .extendedStatus(
            revision, leftBat, rightBat, caseBat, leftPlace, rightPlace,
            mode, eq, ambientVol, extraHigh, ambientCalls, ancOne,
            voiceDetect, voiceDuration, touch, leftChg, rightChg, caseChg, color
        ) = event else {
            return XCTFail("Expected .extendedStatus event")
        }

        XCTAssertEqual(revision, 13)
        XCTAssertEqual(leftBat, 84)
        XCTAssertEqual(rightBat, 88)
        XCTAssertEqual(caseBat, 65)
        XCTAssertEqual(leftPlace, .inOpenCase)
        XCTAssertEqual(rightPlace, .inEar)
        XCTAssertEqual(mode, .anc)
        XCTAssertEqual(eq, .dynamic)
        XCTAssertEqual(ambientVol, .high)
        XCTAssertEqual(extraHigh, true)
        XCTAssertEqual(ambientCalls, true)
        XCTAssertEqual(ancOne, true)
        XCTAssertEqual(voiceDetect, true)
        XCTAssertEqual(voiceDuration, .tenSeconds)
        XCTAssertEqual(touch?.touchEnabled, true)
        XCTAssertEqual(touch?.leftHoldAction, .switchNoiseControls)
        XCTAssertEqual(touch?.rightHoldAction, .volume)
        XCTAssertEqual(touch?.doubleTapEdgeVolume, true)
        XCTAssertEqual(leftChg, .charging)
        XCTAssertEqual(rightChg, .discharging)
        XCTAssertEqual(caseChg, .charging)
        XCTAssertEqual(color, .graphite)
    }

    func testSamsungAdvertisementParserDecodesBuds2ProAndBatteryBlock() {
        // 39-byte iOS concatenated Samsung 0x0075 advertisement + 13-byte scan response block
        var bytes = [UInt8](repeating: 0, count: 39)
        bytes[0] = 0x75
        bytes[1] = 0x00
        bytes[2] = 0x42
        bytes[3] = 0x09
        bytes[14] = 0x01 // Model/color 0x0147 (327 = Buds2 Pro White)
        bytes[15] = 0x47
        bytes[17] = 0x3C // Popup invited (MSB clear)
        // Scan-response block starts at byte 26; case=33, left=34, right=35
        bytes[33] = 72   // Case 72%
        bytes[34] = 95   // Left 95%
        bytes[35] = 0xFF // Right out of case / unavailable

        let parsed = SamsungAdvertisementParser.parse(manufacturerData: Data(bytes))
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.isBuds2Pro, true)
        XCTAssertEqual(parsed?.colorVariant, .white)
        XCTAssertEqual(parsed?.isLidOpenPopupInvited, true)
        XCTAssertEqual(parsed?.caseBattery, 72)
        XCTAssertEqual(parsed?.leftBattery, 95)
        XCTAssertNil(parsed?.rightBattery)
    }

    func testBatteryChargingTrackerDecodesBASStatusAndTrend() {
        // BAS v1.1 0x2BED: flags=0x00, powerState bit6=1 (charging) + bit2=1 (wired power) -> 0x0044
        let statusData = Data([0x00, 0x44, 0x00])
        let charging = BatteryChargingTracker.decodeBatteryLevelStatus(statusData, currentLevel: 60)
        XCTAssertEqual(charging, .charging)

        let full = BatteryChargingTracker.decodeBatteryLevelStatus(statusData, currentLevel: 100)
        XCTAssertEqual(full, .fullyCharged)

        // Trend inference fallback when explicit flags are unavailable
        var tracker = BatteryChargingTracker()
        XCTAssertEqual(tracker.resolvedChargingState(componentKey: "left", newLevel: 70, explicitState: nil), .unknown)
        XCTAssertEqual(tracker.resolvedChargingState(componentKey: "left", newLevel: 75, explicitState: nil), .charging)
        XCTAssertEqual(tracker.resolvedChargingState(componentKey: "left", newLevel: 100, explicitState: nil), .fullyCharged)
        XCTAssertEqual(tracker.resolvedChargingState(componentKey: "left", newLevel: 98, explicitState: nil), .discharging)
    }
}
