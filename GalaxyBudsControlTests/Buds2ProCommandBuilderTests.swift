//
//  Buds2ProCommandBuilderTests.swift
//  GalaxyBudsControlTests
//
//  Verifies exact wire payloads for every supported Samsung Galaxy Buds Pro,
//  Buds2, Buds2 Pro, Buds FE, Buds3, Buds3 Pro, Buds3 FE, Buds4, and Buds4 Pro command.
//

import Foundation
import XCTest
@testable import GalaxyBudsControl

final class Buds2ProCommandBuilderTests: XCTestCase {
    func testAllListeningModesIncludingAdaptiveEncodeExpectedPayload() {
        for mode in ListeningMode.allCases {
            let decoded = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setListeningMode(mode))
            XCTAssertEqual(decoded?.knownMessageID, .noiseControls)
            XCTAssertEqual(decoded?.payload, Data([mode.rawValue]))
        }
    }

    func testAllEqualizerPresetsAndNineBandCustomEQEncodeExpectedPayload() {
        let expected: [(EqualizerPreset, UInt8)] = [
            (.normal, 0x00),
            (.bassBoost, 0x01),
            (.soft, 0x02),
            (.dynamic, 0x03),
            (.clear, 0x04),
            (.trebleBoost, 0x05),
            (.custom, 0x06)
        ]

        for (preset, byte) in expected {
            let decoded = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setEqualizer(preset))
            XCTAssertEqual(decoded?.knownMessageID, .equalizer)
            XCTAssertEqual(decoded?.payload, Data([byte]))
        }

        let custom = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setCustomEqualizer(bands: [12, 4, 0, -2, -15, 3, 5, 7, -1])
        )
        XCTAssertEqual(custom?.knownMessageID, .customEqualizerSend)
        // Clamped signed Int8 values: [9, 10, 4, 0, -2 (0xFE), -10 (0xF6), 3, 5, 7, -1 (0xFF)]
        XCTAssertEqual(custom?.payload, Data([0x09, 0x0A, 0x04, 0x00, 0xFE, 0xF6, 0x03, 0x05, 0x07, 0xFF]))
    }

    func testAmbientANCStrengthAndSmartAudioCommands() {
        let ambientBuds2Pro = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setAmbientVolume(.maximum, model: .buds2Pro)
        )
        XCTAssertEqual(ambientBuds2Pro?.knownMessageID, .ambientVolume)
        XCTAssertEqual(ambientBuds2Pro?.payload, Data([0x02])) // Clamped to max step 2 on Buds2 Pro

        let ambientBuds4Pro = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setAmbientVolume(.maximum, model: .buds4Pro)
        )
        XCTAssertEqual(ambientBuds4Pro?.payload, Data([0x04])) // 5-step ambient on Buds4 Pro

        let ancStrength = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setANCStrength(4, model: .buds3Pro)
        )
        XCTAssertEqual(ancStrength?.knownMessageID, .setANCStrength)
        XCTAssertEqual(ancStrength?.payload, Data([0x04]))

        let ancOneBuds2Pro = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setANCWithOneEarbud(true, model: .buds2Pro)
        )
        XCTAssertEqual(ancOneBuds2Pro?.knownMessageID, .setANCWithOneEarbud)
        XCTAssertEqual(ancOneBuds2Pro?.payload, Data([0x01]))

        let ancOneBuds3 = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setANCWithOneEarbud(true, model: .buds3)
        )
        XCTAssertEqual(ancOneBuds3?.payload, Data([0x00, 0x00, 0x01]))

        let extraHigh = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setExtraHighAmbient(true))
        XCTAssertEqual(extraHigh?.knownMessageID, .setExtraHighAmbient)
        XCTAssertEqual(extraHigh?.payload, Data([0x01]))

        let voice = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setVoiceDetect(true))
        XCTAssertEqual(voice?.knownMessageID, .setVoiceDetect)
        XCTAssertEqual(voice?.payload, Data([0x01]))

        let duration = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setVoiceDetectDuration(.fifteenSeconds))
        XCTAssertEqual(duration?.knownMessageID, .setVoiceDetectDuration)
        XCTAssertEqual(duration?.payload, Data([0x02]))

        let siren = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setSirenDetect(true))
        XCTAssertEqual(siren?.knownMessageID, .setSirenDetect)
        XCTAssertEqual(siren?.payload, Data([0x01]))

        let adaptiveVol = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setAdaptiveVolume(true))
        XCTAssertEqual(adaptiveVol?.knownMessageID, .setAdaptiveVolume)
        XCTAssertEqual(adaptiveVol?.payload, Data([0x01]))

        let pauseRemoved = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.setPauseMediaWhenRemoved(true))
        XCTAssertEqual(pauseRemoved?.knownMessageID, .setPauseMediaWhenRemoved)
        XCTAssertEqual(pauseRemoved?.payload, Data([0x01]))
    }

    func testTouchControlsGenerationSpecificPayloads() {
        let state = TouchControlsState(
            touchEnabled: true,
            singleTap: true,
            doubleTap: false,
            tripleTap: true,
            touchAndHold: true,
            doubleTapInCalls: false,
            touchAndHoldInCalls: true,
            swipeVolume: true,
            bladeLightStyle: .breathing
        )

        // Buds2 Pro: 7-byte payload
        let buds2Pro = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setTouchControls(state, model: .buds2Pro)
        )
        XCTAssertEqual(buds2Pro?.knownMessageID, .lockTouchpad)
        XCTAssertEqual(buds2Pro?.payload, Data([1, 1, 0, 1, 1, 0, 1]))

        // Buds Pro: 1-byte lock flag (0 = unlocked)
        let budsPro = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setTouchControls(state, model: .budsPro)
        )
        XCTAssertEqual(budsPro?.payload, Data([0]))

        // Buds3 Pro: 10-byte payload with leading 0x01 and Blade Light style at index 8
        let buds3Pro = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setTouchControls(state, model: .buds3Pro)
        )
        XCTAssertEqual(buds3Pro?.payload, Data([1, 1, 0, 1, 1, 0, 1, 1, BladeLightStyle.breathing.rawValue, 1]))

        // Buds4 Pro: 10-byte payload with swipeVolume
        let buds4Pro = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setTouchControls(state, model: .buds4Pro)
        )
        XCTAssertEqual(buds4Pro?.payload, Data([1, 1, 0, 1, 1, 0, 1, 1, 1, 1]))
    }

    func testTouchHoldActionsAndNoiseCycleAcrossGenerations() {
        let hold = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setTouchHoldActions(left: .volume, right: .switchNoiseControls)
        )
        XCTAssertEqual(hold?.knownMessageID, .setTouchpadOption)
        XCTAssertEqual(hold?.payload, Data([0x03, 0x02]))

        // Buds2 Pro: 6-byte payload
        let cycleBuds2Pro = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setTouchHoldNoiseCycle(
                left: TouchHoldNoiseCycle(anc: true, ambient: true, adaptive: false, off: false),
                right: TouchHoldNoiseCycle(anc: true, ambient: false, adaptive: false, off: true),
                model: .buds2Pro
            )
        )
        XCTAssertEqual(cycleBuds2Pro?.knownMessageID, .setTouchHoldNoiseControls)
        XCTAssertEqual(cycleBuds2Pro?.payload, Data([1, 1, 0, 1, 0, 1]))

        // Buds4 Pro: 2-byte bitmask (ANC=0x08, Off=0x04, Adaptive=0x02, Ambient=0x01)
        let cycleBuds4Pro = SamsungPacketCodec.decodeSingleFrame(
            Buds2ProCommandBuilder.setTouchHoldNoiseCycle(
                left: TouchHoldNoiseCycle(anc: true, ambient: true, adaptive: true, off: false),
                right: TouchHoldNoiseCycle(anc: true, ambient: false, adaptive: true, off: true),
                model: .buds4Pro
            )
        )
        XCTAssertEqual(cycleBuds4Pro?.payload, Data([0x0B, 0x0E]))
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
