//
//  Buds2ProCommandBuilderTests.swift
//  GalaxyBudsControlTests
//
//  Verifies exact wire payloads for every supported Samsung Galaxy Buds2 Pro feature.
//

import Foundation
import XCTest
@testable import GalaxyBudsControl

final class Buds2ProCommandBuilderTests: XCTestCase {
    func testAllListeningModesEncodeExpectedPayload() {
        for mode in ListeningMode.allCases {
            let decoded = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setListeningMode(mode))
            XCTAssertEqual(decoded?.knownMessageID, .noiseControls)
            XCTAssertEqual(decoded?.payload, Data([mode.rawValue]))
        }
    }

    func testAllSixEqualizerPresetsEncodeExpectedPayload() {
        let expected: [(EqualizerPreset, UInt8)] = [
            (.normal, 0x00),
            (.bassBoost, 0x01),
            (.soft, 0x02),
            (.dynamic, 0x03),
            (.clear, 0x04),
            (.trebleBoost, 0x05)
        ]

        for (preset, byte) in expected {
            let decoded = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setEqualizer(preset))
            XCTAssertEqual(decoded?.knownMessageID, .equalizer)
            XCTAssertEqual(decoded?.payload, Data([byte]))
        }
    }

    func testAmbientAndVoiceDetectCommands() {
        let ambient = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setAmbientVolume(.high))
        XCTAssertEqual(ambient?.knownMessageID, .ambientVolume)
        XCTAssertEqual(ambient?.payload, Data([0x02]))

        let extraHigh = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setExtraHighAmbient(true))
        XCTAssertEqual(extraHigh?.knownMessageID, .setExtraHighAmbient)
        XCTAssertEqual(extraHigh?.payload, Data([0x01]))

        let voice = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setVoiceDetect(true))
        XCTAssertEqual(voice?.knownMessageID, .setVoiceDetect)
        XCTAssertEqual(voice?.payload, Data([0x01]))

        let duration = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setVoiceDetectDuration(.fifteenSeconds))
        XCTAssertEqual(duration?.knownMessageID, .setVoiceDetectDuration)
        XCTAssertEqual(duration?.payload, Data([0x02]))
    }

    func testTouchControlsSevenByteBuds2ProPayload() {
        let state = TouchControlsState(
            touchEnabled: true,
            singleTap: true,
            doubleTap: false,
            tripleTap: true,
            touchAndHold: true,
            doubleTapInCalls: false,
            touchAndHoldInCalls: true
        )
        let decoded = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setTouchControls(state))
        XCTAssertEqual(decoded?.knownMessageID, .lockTouchpad)
        XCTAssertEqual(decoded?.payload, Data([1, 1, 0, 1, 1, 0, 1]))
    }

    func testTouchHoldActionsAndNoiseCycle() {
        let hold = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setTouchHoldActions(left: .volume, right: .switchNoiseControls)
        )
        XCTAssertEqual(hold?.knownMessageID, .setTouchpadOption)
        XCTAssertEqual(hold?.payload, Data([0x03, 0x02]))

        let cycle = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setTouchHoldNoiseCycle(
                left: TouchHoldNoiseCycle(anc: true, ambient: true, off: false),
                right: TouchHoldNoiseCycle(anc: true, ambient: false, off: true)
            )
        )
        XCTAssertEqual(cycle?.knownMessageID, .setTouchHoldNoiseControls)
        XCTAssertEqual(cycle?.payload, Data([1, 1, 0, 1, 0, 1]))
    }

    func testFindMyEarbudsAndFactoryReset() {
        let start = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.startFindMyEarbuds())
        XCTAssertEqual(start?.knownMessageID, .findMyEarbudsStart)
        XCTAssertEqual(start?.payload, Data())

        let stop = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.stopFindMyEarbuds())
        XCTAssertEqual(stop?.knownMessageID, .findMyEarbudsStop)
        XCTAssertEqual(stop?.payload, Data())

        let mute = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setFindMyEarbudsMute(leftMuted: true, rightMuted: false)
        )
        XCTAssertEqual(mute?.knownMessageID, .muteEarbud)
        XCTAssertEqual(mute?.payload, Data([1, 0]))

        let reset = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.factoryReset())
        XCTAssertEqual(reset?.knownMessageID, .reset)
        XCTAssertEqual(reset?.payload, Data())
    }
}
