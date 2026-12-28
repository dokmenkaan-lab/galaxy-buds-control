//
//  BudsControlState.swift
//  GalaxyBudsControl
//
//  Models all controllable Samsung Galaxy Buds Pro, Buds2, Buds2 Pro, Buds FE,
//  Buds3, Buds3 Pro, Buds3 FE, Buds4, and Buds4 Pro audio, noise, equalizer,
//  blade lights, touch/pinch gestures, and Find My Earbuds features.
//

import Foundation

/// Active noise control listening modes (`0x78`).
/// `.adaptive` (`0x03`) is supported on Galaxy Buds3 Pro and Galaxy Buds4 Pro.
public enum ListeningMode: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case off = 0x00
    case anc = 0x01
    case ambient = 0x02
    case adaptive = 0x03

    public var id: UInt8 { rawValue }

    public var title: String {
        switch self {
        case .off: return "Off"
        case .anc: return "Noise Cancellation"
        case .ambient: return "Ambient Sound"
        case .adaptive: return "Adaptive"
        }
    }

    /// Compact label for segmented selectors and the connection sheet.
    public var shortTitle: String {
        switch self {
        case .off: return "Off"
        case .anc: return "ANC"
        case .ambient: return "Ambient"
        case .adaptive: return "Adaptive"
        }
    }

    public var subtitle: String {
        switch self {
        case .off: return "Passive acoustic isolation"
        case .anc: return "Actively reduces external noise"
        case .ambient: return "Lets outside sound pass through"
        case .adaptive: return "Dynamically balances ANC and Ambient"
        }
    }

    public var symbolName: String {
        switch self {
        case .off: return "circle.slash"
        case .anc: return "waveform"
        case .ambient: return "ear"
        case .adaptive: return "sparkles"
        }
    }
}

/// Ambient sound amplification steps (`0x84`).
/// Buds2 / Buds2 Pro / Buds FE / Buds3 / Buds4 use steps `0...2`; Buds Pro uses `0...3`; Buds3 Pro / Buds4 Pro use `0...4`.
public enum AmbientVolumeLevel: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case low = 0x00
    case medium = 0x01
    case high = 0x02
    case extra = 0x03
    case maximum = 0x04

    public var id: UInt8 { rawValue }

    public var title: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Med"
        case .high: return "High"
        case .extra: return "4"
        case .maximum: return "Max"
        }
    }

    public var fullTitle: String {
        switch self {
        case .low: return "Level 1 (Low)"
        case .medium: return "Level 2 (Medium)"
        case .high: return "Level 3 (High)"
        case .extra: return "Level 4 (Extra)"
        case .maximum: return "Level 5 (Max)"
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
        case .fiveSeconds: return "5s"
        case .tenSeconds: return "10s"
        case .fifteenSeconds: return "15s"
        }
    }

    public var accessibleTitle: String {
        switch self {
        case .fiveSeconds: return "5 seconds"
        case .tenSeconds: return "10 seconds"
        case .fifteenSeconds: return "15 seconds"
        }
    }
}

/// Hardware DSP equalizer presets (`0x86`). `.custom` (`0x06`) pairs with 9-band curve (`0x89`) on Buds3 / Buds4 families.
public enum EqualizerPreset: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case normal = 0x00
    case bassBoost = 0x01
    case soft = 0x02
    case dynamic = 0x03
    case clear = 0x04
    case trebleBoost = 0x05
    case custom = 0x06

    public var id: UInt8 { rawValue }

    public var title: String {
        switch self {
        case .normal: return "Normal"
        case .bassBoost: return "Bass Boost"
        case .soft: return "Soft"
        case .dynamic: return "Dynamic"
        case .clear: return "Clear"
        case .trebleBoost: return "Treble Boost"
        case .custom: return "Custom"
        }
    }

    public var summary: String {
        switch self {
        case .normal: return "Balanced reference response"
        case .bassBoost: return "Enhanced sub-bass and low warmth"
        case .soft: return "Relaxed highs for long listening"
        case .dynamic: return "Elevated bass and crisp presence"
        case .clear: return "Vocal clarity and midrange focus"
        case .trebleBoost: return "Airy detail in upper frequencies"
        case .custom: return "9-band user curve (63 Hz – 16 kHz)"
        }
    }

    /// Relative visual contour points (`0.0...1.0`) for minimalist monochrome curve preview.
    public var contourProfile: [Double] {
        switch self {
        case .normal: return [0.50, 0.50, 0.50, 0.50, 0.50, 0.50]
        case .bassBoost: return [0.88, 0.78, 0.56, 0.46, 0.48, 0.50]
        case .soft: return [0.54, 0.56, 0.52, 0.44, 0.34, 0.26]
        case .dynamic: return [0.80, 0.68, 0.44, 0.50, 0.70, 0.80]
        case .clear: return [0.38, 0.46, 0.66, 0.78, 0.68, 0.56]
        case .trebleBoost: return [0.46, 0.48, 0.52, 0.64, 0.80, 0.90]
        case .custom: return [0.50, 0.50, 0.50, 0.50, 0.50, 0.50]
        }
    }

    /// Standard 9-band center frequency labels for Buds3 / Buds4 Custom EQ (`0x89`).
    public static let customBandLabels: [String] = [
        "63", "125", "250", "500", "1K", "2K", "4K", "8K", "16K"
    ]
}

/// Touch-and-hold / Pinch-and-hold actions (`0x92`).
public enum TouchHoldAction: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case voiceAssistant = 0x01
    case switchNoiseControls = 0x02
    case volume = 0x03
    case spotify = 0x04

    public var id: UInt8 { rawValue }

    public func title(for side: EarbudSide) -> String {
        switch self {
        case .voiceAssistant: return "Voice Assistant"
        case .switchNoiseControls: return "Switch Noise Controls"
        case .volume: return side == .left ? "Volume Down" : "Volume Up"
        case .spotify: return "Spotify"
        }
    }
}

/// Blade Light animation style for Galaxy Buds3 Pro (`0x90` byte 8).
public enum BladeLightStyle: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case blinking = 0x01
    case solid = 0x02
    case breathing = 0x03

    public var id: UInt8 { rawValue }

    public var title: String {
        switch self {
        case .blinking: return "Blinking"
        case .solid: return "Steady"
        case .breathing: return "Fade In & Out"
        }
    }
}

/// Left or right earbud selector.
public enum EarbudSide: String, Codable, Sendable {
    case left
    case right

    public var title: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        }
    }
}

/// Noise modes cycled by touch-and-hold / pinch-and-hold on a single earbud (`0x79`).
public struct TouchHoldNoiseCycle: Codable, Sendable, Equatable {
    public var anc: Bool
    public var ambient: Bool
    public var adaptive: Bool
    public var off: Bool

    public init(anc: Bool = true, ambient: Bool = true, adaptive: Bool = false, off: Bool = false) {
        self.anc = anc
        self.ambient = ambient
        self.adaptive = adaptive
        self.off = off
    }

    public func enabledCount(includeAdaptive: Bool) -> Int {
        var list = [anc, ambient, off]
        if includeAdaptive { list.append(adaptive) }
        return list.filter { $0 }.count
    }

    public var enabledCount: Int {
        enabledCount(includeAdaptive: false)
    }
}

/// Complete touch / pinch gesture and Blade Lights configuration (`0x90`, `0x92`, `0x79`, `0x95`).
public struct TouchControlsState: Codable, Sendable, Equatable {
    public var touchEnabled: Bool
    public var singleTap: Bool
    public var doubleTap: Bool
    public var tripleTap: Bool
    public var touchAndHold: Bool
    public var doubleTapInCalls: Bool
    public var touchAndHoldInCalls: Bool
    public var swipeVolume: Bool
    public var bladeLightStyle: BladeLightStyle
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
        swipeVolume: Bool = true,
        bladeLightStyle: BladeLightStyle = .solid,
        leftHoldAction: TouchHoldAction = .switchNoiseControls,
        rightHoldAction: TouchHoldAction = .switchNoiseControls,
        leftNoiseCycle: TouchHoldNoiseCycle = TouchHoldNoiseCycle(anc: true, ambient: true, adaptive: false, off: false),
        rightNoiseCycle: TouchHoldNoiseCycle = TouchHoldNoiseCycle(anc: true, ambient: true, adaptive: false, off: false),
        doubleTapEdgeVolume: Bool = false
    ) {
        self.touchEnabled = touchEnabled
        self.singleTap = singleTap
        self.doubleTap = doubleTap
        self.tripleTap = tripleTap
        self.touchAndHold = touchAndHold
        self.doubleTapInCalls = doubleTapInCalls
        self.touchAndHoldInCalls = touchAndHoldInCalls
        self.swipeVolume = swipeVolume
        self.bladeLightStyle = bladeLightStyle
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

/// Aggregate controllable settings snapshot across all Galaxy Buds 2, 3, 4, FE, and Pro models.
public struct BudsControlState: Codable, Sendable, Equatable {
    public var listeningMode: ListeningMode
    /// ANC strength (`0...4` on Buds3/4 families, `0...1` on Buds Pro).
    public var ancStrength: Int
    public var ancWithOneEarbud: Bool
    public var ambientVolume: AmbientVolumeLevel
    public var extraHighAmbient: Bool
    public var ambientDuringCalls: Bool
    public var voiceDetectEnabled: Bool
    public var voiceDetectDuration: VoiceDetectDuration
    public var sirenDetectEnabled: Bool
    public var adaptiveVolumeEnabled: Bool
    public var pauseMediaWhenRemoved: Bool
    public var equalizerPreset: EqualizerPreset
    /// 9-band custom equalizer gains in `-10...10` (Buds3 / Buds4 families).
    public var customEqualizerBands: [Int]
    public var touchControls: TouchControlsState
    public var findMyEarbuds: FindMyEarbudsState
    public var isSyncedFromHardware: Bool

    public init(
        listeningMode: ListeningMode = .anc,
        ancStrength: Int = 4,
        ancWithOneEarbud: Bool = false,
        ambientVolume: AmbientVolumeLevel = .medium,
        extraHighAmbient: Bool = false,
        ambientDuringCalls: Bool = false,
        voiceDetectEnabled: Bool = false,
        voiceDetectDuration: VoiceDetectDuration = .tenSeconds,
        sirenDetectEnabled: Bool = false,
        adaptiveVolumeEnabled: Bool = false,
        pauseMediaWhenRemoved: Bool = true,
        equalizerPreset: EqualizerPreset = .normal,
        customEqualizerBands: [Int] = Array(repeating: 0, count: 9),
        touchControls: TouchControlsState = TouchControlsState(),
        findMyEarbuds: FindMyEarbudsState = FindMyEarbudsState(),
        isSyncedFromHardware: Bool = false
    ) {
        self.listeningMode = listeningMode
        self.ancStrength = ancStrength
        self.ancWithOneEarbud = ancWithOneEarbud
        self.ambientVolume = ambientVolume
        self.extraHighAmbient = extraHighAmbient
        self.ambientDuringCalls = ambientDuringCalls
        self.voiceDetectEnabled = voiceDetectEnabled
        self.voiceDetectDuration = voiceDetectDuration
        self.sirenDetectEnabled = sirenDetectEnabled
        self.adaptiveVolumeEnabled = adaptiveVolumeEnabled
        self.pauseMediaWhenRemoved = pauseMediaWhenRemoved
        self.equalizerPreset = equalizerPreset
        self.customEqualizerBands = customEqualizerBands.count == 9 ? customEqualizerBands : Array(repeating: 0, count: 9)
        self.touchControls = touchControls
        self.findMyEarbuds = findMyEarbuds
        self.isSyncedFromHardware = isSyncedFromHardware
    }
}
