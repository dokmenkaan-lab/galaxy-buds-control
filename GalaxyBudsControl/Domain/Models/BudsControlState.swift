//
//  BudsControlState.swift
//  GalaxyBudsControl
//
//  Models all controllable Samsung Galaxy Buds2 Pro (SM-R510) audio, noise,
//  equalizer, touch, and Find My Earbuds features.
//

import Foundation

/// Active noise control listening modes supported by Galaxy Buds2 Pro (SM-R510).
/// Raw byte values map directly to Samsung message `0x78` (NOISE_CONTROLS).
public enum ListeningMode: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case off = 0x00
    case anc = 0x01
    case ambient = 0x02

    public var id: UInt8 { rawValue }

    public var title: String {
        switch self {
        case .off:
            return "Off"
        case .anc:
            return "Noise Cancellation"
        case .ambient:
            return "Ambient Sound"
        }
    }

    /// Compact label for segmented selectors and the connection sheet.
    public var shortTitle: String {
        switch self {
        case .off:
            return "Off"
        case .anc:
            return "ANC"
        case .ambient:
            return "Ambient"
        }
    }

    public var subtitle: String {
        switch self {
        case .off:
            return "Passive acoustic isolation"
        case .anc:
            return "Actively reduces external noise"
        case .ambient:
            return "Lets outside sound pass through"
        }
    }

    public var symbolName: String {
        switch self {
        case .off:
            return "circle.slash"
        case .anc:
            return "waveform"
        case .ambient:
            return "ear"
        }
    }
}

/// Ambient sound amplification steps supported on Galaxy Buds2 Pro (`0x84`).
public enum AmbientVolumeLevel: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case low = 0x00
    case medium = 0x01
    case high = 0x02

    public var id: UInt8 { rawValue }

    public var title: String {
        switch self {
        case .low:
            return "Low"
        case .medium:
            return "Medium"
        case .high:
            return "High"
        }
    }
}

/// Duration before Voice Detect returns from Ambient Sound back to ANC (`0x7B`).
public enum VoiceDetectDuration: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case fiveSeconds = 0x00
    case tenSeconds = 0x01
    case fifteenSeconds = 0x02

    public var id: UInt8 { rawValue }

    public var title: String {
        switch self {
        case .fiveSeconds:
            return "5s"
        case .tenSeconds:
            return "10s"
        case .fifteenSeconds:
            return "15s"
        }
    }

    public var accessibleTitle: String {
        switch self {
        case .fiveSeconds:
            return "5 seconds"
        case .tenSeconds:
            return "10 seconds"
        case .fifteenSeconds:
            return "15 seconds"
        }
    }
}

/// Six hardware DSP equalizer presets built into Galaxy Buds2 Pro (`0x86`).
public enum EqualizerPreset: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case normal = 0x00
    case bassBoost = 0x01
    case soft = 0x02
    case dynamic = 0x03
    case clear = 0x04
    case trebleBoost = 0x05

    public var id: UInt8 { rawValue }

    public var title: String {
        switch self {
        case .normal:
            return "Normal"
        case .bassBoost:
            return "Bass Boost"
        case .soft:
            return "Soft"
        case .dynamic:
            return "Dynamic"
        case .clear:
            return "Clear"
        case .trebleBoost:
            return "Treble Boost"
        }
    }

    public var summary: String {
        switch self {
        case .normal:
            return "Balanced reference response"
        case .bassBoost:
            return "Enhanced sub-bass and low warmth"
        case .soft:
            return "Relaxed highs for long listening"
        case .dynamic:
            return "Elevated bass and crisp presence"
        case .clear:
            return "Vocal clarity and midrange focus"
        case .trebleBoost:
            return "Airy detail in upper frequencies"
        }
    }

    /// Relative 6-band visual contour points (`0.0...1.0`) for minimalist monochrome curve preview.
    /// Reflects each preset's sonic profile qualitatively (Samsung does not publish raw dB coefficients).
    public var contourProfile: [Double] {
        switch self {
        case .normal:
            return [0.50, 0.50, 0.50, 0.50, 0.50, 0.50]
        case .bassBoost:
            return [0.88, 0.78, 0.56, 0.46, 0.48, 0.50]
        case .soft:
            return [0.54, 0.56, 0.52, 0.44, 0.34, 0.26]
        case .dynamic:
            return [0.80, 0.68, 0.44, 0.50, 0.70, 0.80]
        case .clear:
            return [0.38, 0.46, 0.66, 0.78, 0.68, 0.56]
        case .trebleBoost:
            return [0.46, 0.48, 0.52, 0.64, 0.80, 0.90]
        }
    }
}

/// Touch-and-hold actions supported by Galaxy Buds2 Pro (`0x92`).
public enum TouchHoldAction: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case voiceAssistant = 0x01
    case switchNoiseControls = 0x02
    case volume = 0x03
    case spotify = 0x04

    public var id: UInt8 { rawValue }

    public func title(for side: EarbudSide) -> String {
        switch self {
        case .voiceAssistant:
            return "Voice Assistant"
        case .switchNoiseControls:
            return "Switch Noise Controls"
        case .volume:
            return side == .left ? "Volume Down" : "Volume Up"
        case .spotify:
            return "Spotify"
        }
    }
}

/// Left or right earbud selector.
public enum EarbudSide: String, Codable, Sendable {
    case left
    case right

    public var title: String {
        switch self {
        case .left:
            return "Left"
        case .right:
            return "Right"
        }
    }
}

/// Noise modes cycled by touch-and-hold on a single earbud (`0x79`).
public struct TouchHoldNoiseCycle: Codable, Sendable, Equatable {
    public var anc: Bool
    public var ambient: Bool
    public var off: Bool

    public init(anc: Bool = true, ambient: Bool = true, off: Bool = false) {
        self.anc = anc
        self.ambient = ambient
        self.off = off
    }

    /// Ensures at least two modes remain active so cycling stays meaningful.
    public var enabledCount: Int {
        [anc, ambient, off].filter { $0 }.count
    }
}

/// Complete touch gesture configuration for Galaxy Buds2 Pro (`0x90`, `0x92`, `0x79`, `0x95`).
public struct TouchControlsState: Codable, Sendable, Equatable {
    public var touchEnabled: Bool
    public var singleTap: Bool
    public var doubleTap: Bool
    public var tripleTap: Bool
    public var touchAndHold: Bool
    public var doubleTapInCalls: Bool
    public var touchAndHoldInCalls: Bool
    public var leftHoldAction: TouchHoldAction
    public var rightHoldAction: TouchHoldAction
    public var leftNoiseCycle: TouchHoldNoiseCycle
    public var rightNoiseCycle: TouchHoldNoiseCycle
    public var doubleTapEdgeVolume: Bool

    public init(
        touchEnabled: Bool = true,
        singleTap: Bool = true,
        doubleTap: Bool = true,
        tripleTap: Bool = true,
        touchAndHold: Bool = true,
        doubleTapInCalls: Bool = true,
        touchAndHoldInCalls: Bool = true,
        leftHoldAction: TouchHoldAction = .switchNoiseControls,
        rightHoldAction: TouchHoldAction = .switchNoiseControls,
        leftNoiseCycle: TouchHoldNoiseCycle = TouchHoldNoiseCycle(anc: true, ambient: true, off: false),
        rightNoiseCycle: TouchHoldNoiseCycle = TouchHoldNoiseCycle(anc: true, ambient: true, off: false),
        doubleTapEdgeVolume: Bool = false
    ) {
        self.touchEnabled = touchEnabled
        self.singleTap = singleTap
        self.doubleTap = doubleTap
        self.tripleTap = tripleTap
        self.touchAndHold = touchAndHold
        self.doubleTapInCalls = doubleTapInCalls
        self.touchAndHoldInCalls = touchAndHoldInCalls
        self.leftHoldAction = leftHoldAction
        self.rightHoldAction = rightHoldAction
        self.leftNoiseCycle = leftNoiseCycle
        self.rightNoiseCycle = rightNoiseCycle
        self.doubleTapEdgeVolume = doubleTapEdgeVolume
    }
}

/// Live state of the Find My Earbuds acoustic chirp feature (`0xA0`, `0xA1`, `0xA2`).
public struct FindMyEarbudsState: Codable, Sendable, Equatable {
    public var isSearching: Bool
    public var leftMuted: Bool
    public var rightMuted: Bool

    public init(
        isSearching: Bool = false,
        leftMuted: Bool = false,
        rightMuted: Bool = false
    ) {
        self.isSearching = isSearching
        self.leftMuted = leftMuted
        self.rightMuted = rightMuted
    }
}

/// Aggregate controllable settings snapshot for Galaxy Buds2 Pro.
public struct BudsControlState: Codable, Sendable, Equatable {
    public var listeningMode: ListeningMode
    public var ancWithOneEarbud: Bool
    public var ambientVolume: AmbientVolumeLevel
    public var extraHighAmbient: Bool
    public var ambientDuringCalls: Bool
    public var voiceDetectEnabled: Bool
    public var voiceDetectDuration: VoiceDetectDuration
    public var equalizerPreset: EqualizerPreset
    public var touchControls: TouchControlsState
    public var findMyEarbuds: FindMyEarbudsState
    public var isSyncedFromHardware: Bool

    public init(
        listeningMode: ListeningMode = .anc,
        ancWithOneEarbud: Bool = false,
        ambientVolume: AmbientVolumeLevel = .medium,
        extraHighAmbient: Bool = false,
        ambientDuringCalls: Bool = false,
        voiceDetectEnabled: Bool = false,
        voiceDetectDuration: VoiceDetectDuration = .tenSeconds,
        equalizerPreset: EqualizerPreset = .normal,
        touchControls: TouchControlsState = TouchControlsState(),
        findMyEarbuds: FindMyEarbudsState = FindMyEarbudsState(),
        isSyncedFromHardware: Bool = false
    ) {
        self.listeningMode = listeningMode
        self.ancWithOneEarbud = ancWithOneEarbud
        self.ambientVolume = ambientVolume
        self.extraHighAmbient = extraHighAmbient
        self.ambientDuringCalls = ambientDuringCalls
        self.voiceDetectEnabled = voiceDetectEnabled
        self.voiceDetectDuration = voiceDetectDuration
        self.equalizerPreset = equalizerPreset
        self.touchControls = touchControls
        self.findMyEarbuds = findMyEarbuds
        self.isSyncedFromHardware = isSyncedFromHardware
    }
}
