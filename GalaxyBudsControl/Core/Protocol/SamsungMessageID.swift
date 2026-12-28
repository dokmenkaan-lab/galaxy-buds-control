//
//  SamsungMessageID.swift
//  GalaxyBudsControl
//
//  Wire message identifiers for the Samsung Galaxy Buds Pro, Buds2, Buds2 Pro,
//  Buds FE, Buds3, Buds3 Pro, Buds3 FE, Buds4, and Buds4 Pro binary protocol.
//

import Foundation

/// Message identifiers carried in byte 3 of standard `FD ... DD` Samsung frames.
public enum SamsungMessageID: UInt8, Sendable, Equatable {
    // MARK: - Acknowledgements & Lifecycle
    case universalAck = 0x42                  // 66
    case response = 0x51                      // 81
    case reset = 0x50                         // 80 (Factory reset)
    case managerInfo = 0x88                   // 136

    // MARK: - Status & Version Telemetry
    case statusUpdated = 0x60                 // 96
    case extendedStatusUpdated = 0x61         // 97
    case versionInfo = 0x63                   // 99

    // MARK: - Active Noise Cancellation, Ambient & Smart Audio
    case setPauseMediaWhenRemoved = 0x6C      // 108 (Buds3 / Buds4 series)
    case setANCWithOneEarbud = 0x6F           // 111
    case noiseControlsUpdate = 0x77           // 119
    case noiseControls = 0x78                 // 120
    case setTouchHoldNoiseControls = 0x79     // 121
    case setVoiceDetect = 0x7A                // 122
    case setVoiceDetectDuration = 0x7B        // 123
    case setANCStrength = 0x83                // 131 (Buds Pro, Buds3/4 series)
    case ambientVolume = 0x84                 // 132
    case setAmbientDuringCalls = 0x8B         // 139
    case setExtraHighAmbient = 0x96           // 150
    case setAdaptiveVolume = 0xD9             // 217 (Buds3 Pro / Buds4 series)
    case setSirenDetect = 0xDE                // 222 (Buds3 Pro / Buds4 Pro)

    // MARK: - Equalizer
    case equalizer = 0x86                     // 134
    case customEqualizerSend = 0x89           // 137 (9-band Custom EQ on Buds3 / Buds4)

    // MARK: - Touch / Pinch Controls & Blade Lights
    case lockTouchpad = 0x90                  // 144
    case touchUpdated = 0x91                  // 145
    case setTouchpadOption = 0x92             // 146
    case setOutsideDoubleTapVolume = 0x95     // 149

    // MARK: - Find My Earbuds
    case findMyEarbudsStart = 0xA0            // 160
    case findMyEarbudsStop = 0xA1             // 161
    case muteEarbud = 0xA2                    // 162
    case muteEarbudStatusUpdated = 0xA3       // 163
}
