//
//  CRC16XModem.swift
//  GalaxyBudsControl
//
//  Pure Swift CRC-16/XMODEM checksum (polynomial 0x1021, initial value 0x0000)
//  used by Samsung Galaxy Buds2 Pro message framing.
//

import Foundation

/// Computes CRC-16/XMODEM checksums over Samsung protocol message IDs and payloads.
public enum CRC16XModem {
    private static let polynomial: UInt16 = 0x1021

    /// Computes the 16-bit CRC-16/XMODEM checksum for the provided byte sequence.
    /// - Parameters:
    ///   - bytes: Contiguous byte buffer covering `[messageID] + payload`.
    /// - Returns: 16-bit unsigned CRC checksum (encoded little-endian on the wire).
    public static func checksum<S: Sequence>(_ bytes: S) -> UInt16 where S.Element == UInt8 {
        var crc: UInt16 = 0x0000
        for byte in bytes {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 {
                if (crc & 0x8000) != 0 {
                    crc = (crc << 1) ^ polynomial
                } else {
                    crc <<= 1
                }
            }
        }
        return crc
    }
}
