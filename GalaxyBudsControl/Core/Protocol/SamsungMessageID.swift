//
//  SamsungMessageID.swift
//  GalaxyBudsControl
//
//  Wire message identifiers for the Samsung Galaxy Buds2 Pro (SM-R510) binary protocol.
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

    // MARK: - Active Noise Cancellation & Ambient Sound
    case setANCWithOneEarbud = 0x6F           // 111
    case noiseControlsUpdate = 0x77           // 119
    case noiseControls = 0x78                 // 120
    case setTouchHoldNoiseControls = 0x79     // 121
    case setVoiceDetect = 0x7A                // 122
    case setVoiceDetectDuration = 0x7B        // 123
    case ambientVolume = 0x84                 // 132
    case setAmbientDuringCalls = 0x8B         // 139
    case setExtraHighAmbient = 0x96           // 150

    // MARK: - Equalizer
    case equalizer = 0x86                     // 134

    // MARK: - Touch Controls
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
