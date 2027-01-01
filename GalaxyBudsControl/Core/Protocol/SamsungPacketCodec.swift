//
//  SamsungPacketCodec.swift
//  GalaxyBudsControl
//
//  Encodes and decodes Samsung Galaxy Buds2 Pro `FD ... DD` binary protocol frames
//  and reassembles fragmented BLE notifications into validated frames.
//

import Foundation

/// A validated Samsung Galaxy Buds2 Pro protocol frame.
public struct SamsungFrame: Sendable, Equatable {
    public let messageID: UInt8
    public let payload: Data
    public let isResponse: Bool
    public let isFragment: Bool

    public init(
        messageID: UInt8,
        payload: Data = Data(),
        isResponse: Bool = false,
        isFragment: Bool = false
    ) {
        self.messageID = messageID
        self.payload = payload
        self.isResponse = isResponse
        self.isFragment = isFragment
    }

    /// Strongly typed message identifier when known.
    public var knownMessageID: SamsungMessageID? {
        SamsungMessageID(rawValue: messageID)
    }
}

/// Wire framing codec for Samsung Galaxy Buds2 Pro (SM-R510).
///
/// Wire layout:
/// `0xFD | headerLo | headerHi | messageID | payload(N) | crcLo | crcHi | 0xDD`
/// - `header & 0x03FF = 1 (messageID) + N (payload) + 2 (CRC)`
/// - `header & 0x1000` indicates response flag, `header & 0x2000` indicates fragment flag.
/// - `CRC` is CRC-16/XMODEM over `[messageID] + payload`, transmitted little-endian.
public enum SamsungPacketCodec {
    public static let startOfMessage: UInt8 = 0xFD
    public static let endOfMessage: UInt8 = 0xDD
    public static let sizeMask: UInt16 = 0x03FF
    public static let responseFlag: UInt16 = 0x1000
    public static let fragmentFlag: UInt16 = 0x2000
    public static let minimumFrameLength = 7 // SOM(1) + Header(2) + MsgID(1) + CRC(2) + EOM(1)

    /// Encodes a message ID and payload into a complete `FD ... DD` wire frame.
    public static func encode(
        messageID: SamsungMessageID,
        payload: [UInt8] = [],
        isResponse: Bool = false,
        isFragment: Bool = false
    ) -> Data {
        encode(
            rawMessageID: messageID.rawValue,
            payload: Data(payload),
            isResponse: isResponse,
            isFragment: isFragment
        )
    }

    /// Encodes a raw message ID and payload bytes into a complete `FD ... DD` wire frame.
    public static func encode(
        rawMessageID: UInt8,
        payload: Data = Data(),
        isResponse: Bool = false,
        isFragment: Bool = false
    ) -> Data {
        var body = Data(capacity: 1 + payload.count)
        body.append(rawMessageID)
        body.append(payload)

        let crc = CRC16XModem.checksum(body)
        let bodyLength = UInt16(body.count + 2) & sizeMask
        var header = bodyLength
        if isResponse { header |= responseFlag }
        if isFragment { header |= fragmentFlag }

        var frame = Data(capacity: 3 + body.count + 3)
        frame.append(startOfMessage)
        frame.append(UInt8(header & 0xFF))
        frame.append(UInt8((header >> 8) & 0xFF))
        frame.append(body)
        frame.append(UInt8(crc & 0xFF))
        frame.append(UInt8((crc >> 8) & 0xFF))
        frame.append(endOfMessage)
        return frame
    }

    /// Encodes an alternate Samsung SMEP `FC ... CC` frame using the same length header and CRC-16/XMODEM.
    public static func encodeAlternateSMEP(
        messageID: SamsungMessageID,
        payload: [UInt8] = []
    ) -> Data {
        var frame = encode(messageID: messageID, payload: payload)
        if frame.count >= minimumFrameLength {
            frame[0] = 0xFC
            frame[frame.count - 1] = 0xCC
        }
        return frame
    }

    /// Attempts to decode a single standalone frame with full SOM, EOM, length, and CRC verification.
    public static func decodeSingleFrame(_ data: Data) -> SamsungFrame? {
        var assembler = SamsungFrameStreamAssembler()
        return assembler.append(data).first
    }
}

/// Stateful byte-stream assembler that reconstructs complete `FD ... DD` frames across
/// arbitrarily chunked BLE GATT notifications while discarding noise or corrupted frames.
public struct SamsungFrameStreamAssembler: Sendable {
    private var buffer = Data()
    private static let maxBufferBytes = 4096

    public init() {}

    /// Clears all buffered bytes (call on disconnect).
    public mutating func reset() {
        buffer.removeAll(keepingCapacity: false)
    }

    /// Appends incoming bytes and returns any newly completed, CRC-verified frames.
    public mutating func append(_ chunk: Data) -> [SamsungFrame] {
        guard !chunk.isEmpty else { return [] }
        buffer.append(chunk)

        if buffer.count > Self.maxBufferBytes {
            buffer.removeFirst(buffer.count - Self.maxBufferBytes)
        }

        var frames: [SamsungFrame] = []

        while true {
            guard let somIndex = buffer.firstIndex(of: SamsungPacketCodec.startOfMessage) else {
                buffer.removeAll(keepingCapacity: true)
                break
            }

            if somIndex > buffer.startIndex {
                buffer.removeSubrange(buffer.startIndex..<somIndex)
            }

            guard buffer.count >= SamsungPacketCodec.minimumFrameLength else {
                break
            }

            let bytes = [UInt8](buffer)
            let header = UInt16(bytes[1]) | (UInt16(bytes[2]) << 8)
            let innerLength = Int(header & SamsungPacketCodec.sizeMask)

            // Inner length covers msgID (1) + payload (N) + CRC (2), so minimum valid innerLength is 3.
            guard innerLength >= 3, innerLength <= 1020 else {
                buffer.removeFirst()
                continue
            }

            let totalFrameLength = 3 + innerLength + 1
            guard bytes.count >= totalFrameLength else {
                // Wait for additional BLE notification fragments.
                break
            }

            let eomByte = bytes[totalFrameLength - 1]
            guard eomByte == SamsungPacketCodec.endOfMessage else {
                // False start byte; advance past SOM and resynchronize.
                buffer.removeFirst()
                continue
            }

            let crcOffset = 3 + innerLength - 2
            let bodySlice = bytes[3..<crcOffset]
            let expectedCRC = UInt16(bytes[crcOffset]) | (UInt16(bytes[crcOffset + 1]) << 8)
            let computedCRC = CRC16XModem.checksum(bodySlice)

            guard expectedCRC == computedCRC, let messageID = bodySlice.first else {
                buffer.removeFirst()
                continue
            }

            let payloadBytes = bodySlice.dropFirst()
            let frame = SamsungFrame(
                messageID: messageID,
                payload: Data(payloadBytes),
                isResponse: (header & SamsungPacketCodec.responseFlag) != 0,
                isFragment: (header & SamsungPacketCodec.fragmentFlag) != 0
            )
            frames.append(frame)
            buffer.removeFirst(totalFrameLength)
        }

        return frames
    }
}

public extension Data {
    /// Formats bytes as space-separated uppercase hexadecimal pairs (e.g. `"FD 04 00 78 01 D1 91 DD"`).
    var hexDescription: String {
        map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}
