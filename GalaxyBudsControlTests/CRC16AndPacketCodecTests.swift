//
//  CRC16AndPacketCodecTests.swift
//  GalaxyBudsControlTests
//
//  Verifies CRC-16/XMODEM checksums, FD...DD framing, and chunked BLE stream
//  reassembly against hardware-confirmed Galaxy Buds2 Pro wire vectors.
//

import Foundation
import XCTest
@testable import GalaxyBudsControl

final class CRC16AndPacketCodecTests: XCTestCase {
    func testNoiseControlANCMatchesHardwareTestVector() {
        let frame = Buds2ProCommandBuilder.setListeningMode(.anc)
        XCTAssertEqual(frame.hexDescription, "FD 04 00 78 01 D1 91 DD")
    }

    func testVersionRequestMatchesHardwareTestVector() {
        let frame = Buds2ProCommandBuilder.requestVersionInfo()
        XCTAssertEqual(frame.hexDescription, "FD 03 00 63 C5 5C DD")
    }

    func testRoundTripEncodeAndDecode() {
        let payload: [UInt8] = [0x01, 0x01, 0x01, 0x00, 0x01, 0x01, 0x01]
        let encoded = SamsungPacketCodec.encode(messageID: .lockTouchpad, payload: payload)
        let decoded = SamsungPacketCodec.decodeSingleFrame(encoded)

        XCTAssertNotNil(decoded)
        XCTAssertEqual(decoded?.messageID, SamsungMessageID.lockTouchpad.rawValue)
        XCTAssertEqual(decoded?.payload, Data(payload))
        XCTAssertEqual(decoded?.isResponse, false)
        XCTAssertEqual(decoded?.isFragment, false)
    }

    func testStreamAssemblerReassemblesChunkedAndNoisyStream() {
        let first = Buds2ProCommandBuilder.setListeningMode(.ambient)
        let second = Buds2ProCommandBuilder.setEqualizer(.bassBoost)

        var combined = Data([0x00, 0xAA, 0xFD, 0x02, 0x00]) // Leading garbage + bogus SOM
        combined.append(first)
        combined.append(contentsOf: [0xFF]) // Noise between frames
        combined.append(second)

        var assembler = SamsungFrameStreamAssembler()
        var decoded: [SamsungFrame] = []

        // Feed 3 bytes at a time to simulate small BLE notification MTU chunks.
        var offset = 0
        while offset < combined.count {
            let end = min(offset + 3, combined.count)
            decoded.append(contentsOf: assembler.append(combined.subdata(in: offset..<end)))
            offset = end
        }

        XCTAssertEqual(decoded.count, 2)
        XCTAssertEqual(decoded[0].knownMessageID, .noiseControls)
        XCTAssertEqual(decoded[0].payload, Data([ListeningMode.ambient.rawValue]))
        XCTAssertEqual(decoded[1].knownMessageID, .equalizer)
        XCTAssertEqual(decoded[1].payload, Data([EqualizerPreset.bassBoost.rawValue]))
    }

    func testCorruptedCRCFrameIsRejected() {
        var frame = [UInt8](Buds2ProCommandBuilder.setListeningMode(.anc))
        frame[4] ^= 0xFF // Corrupt payload byte without updating CRC
        XCTAssertNil(SamsungPacketCodec.decodeSingleFrame(Data(frame)))
    }
}
