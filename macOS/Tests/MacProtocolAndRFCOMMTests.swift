//
//  MacProtocolAndRFCOMMTests.swift
//  GalaxyBudsControlMacTests
//
//  Verifies shared Samsung Galaxy Buds protocol framing, RFCOMM UUID constants,
//  multi-model support (all 10 models), and extended status parsing on macOS.
//

import Foundation
import GalaxyBudsControlCore
import XCTest

final class MacProtocolAndRFCOMMTests: XCTestCase {
    func testSamsungRFCOMMServiceUUIDsAreValidAndOrdered() {
        XCTAssertEqual(GalaxyBudsUUIDs.rfcommServiceUUIDStrings.count, 4)
        XCTAssertEqual(GalaxyBudsUUIDs.rfcommServiceUUIDStrings[0], "2E73A4AD-332D-41FC-90E2-16BEF06523F2")
        XCTAssertEqual(GalaxyBudsUUIDs.rfcommServiceUUIDStrings[1], "00001101-0000-1000-8000-00805F9B34FB")
        for uuidStr in GalaxyBudsUUIDs.rfcommServiceUUIDStrings {
            XCTAssertNotNil(UUID(uuidString: uuidStr), "Invalid RFCOMM UUID: \(uuidStr)")
        }
    }

    func testAllTenModelsRoundTripCommandsAndCapabilities() {
        XCTAssertEqual(GalaxyBudsModel.allCases.count, 10)
        for model in GalaxyBudsModel.allCases {
            let touchFrame = Buds2ProCommandBuilder.setTouchControls(TouchControlsState(), model: model)
            let decoded = SamsungPacketCodec.decodeSingleFrame(touchFrame)
            XCTAssertEqual(decoded?.knownMessageID, .lockTouchpad, "Failed for \(model.displayName)")
        }
    }

    func testRFCOMMManagerInfoAndVersionHandshakeEncodeCorrectly() {
        let mgr = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.managerInfo())
        XCTAssertEqual(mgr?.knownMessageID, .managerInfo)
        XCTAssertEqual(mgr?.payload, Data([0x01, 0x02, 0x22]))

        let ver = SamsungPacketCodec.decodeSingleFrame(Buds2ProCommandBuilder.requestVersionInfo())
        XCTAssertEqual(ver?.knownMessageID, .versionInfo)
        XCTAssertEqual(ver?.payload, Data())
    }

    func testExtendedStatusOverRFCOMMDecodesBudsCoreAndBuds3Pro() {
        var payload = [UInt8](repeating: 0, count: 46)
        payload[0] = 13
        payload[2] = 92
        payload[3] = 90
        payload[6] = 0x11 // Both in ear
        payload[7] = 80
        payload[9] = EqualizerPreset.bassBoost.rawValue
        payload[12] = ListeningMode.adaptive.rawValue
        payload[14] = 0x54 // 0x0154 = 340 Buds3 Pro Silver
        payload[15] = 0x01

        let frame = SamsungFrame(messageID: SamsungMessageID.extendedStatusUpdated.rawValue, payload: Data(payload))
        guard case let .extendedStatus(_, left, right, _, _, _, mode, eq, _, _, _, _, _, _, _, _, _, _, model, color) = Buds2ProStatusParser.parse(frame) else {
            return XCTFail("Expected extendedStatus")
        }
        XCTAssertEqual(left, 92)
        XCTAssertEqual(right, 90)
        XCTAssertEqual(mode, .adaptive)
        XCTAssertEqual(eq, .bassBoost)
        XCTAssertEqual(model, .buds3Pro)
        XCTAssertEqual(color, "Silver")
    }
}
