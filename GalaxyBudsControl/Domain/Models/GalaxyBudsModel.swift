//
//  GalaxyBudsModel.swift
//  GalaxyBudsControl
//
//  Complete model catalog, hardware/color ID table, form-factor metadata, and
//  capability matrix for Samsung Galaxy Buds Pro, Buds2, Buds2 Pro, Buds FE,
//  Buds3, Buds3 Pro, Buds3 FE, Buds4, and Buds4 Pro.
//

import Foundation

/// Physical industrial design form factor for procedural artwork rendering.
public enum BudsFormFactor: String, Codable, Sendable, Equatable {
    /// Compact stemless ergonomic pebble & square clamshell case (Buds Pro, Buds2, Buds2 Pro, Buds FE).
    case pebble
    /// Angular blade-stem design & tall vertical charging case (Buds3, Buds3 Pro, Buds3 FE, Buds4, Buds4 Pro).
    case bladeStem
}

/// All supported Samsung Galaxy Buds 2, 3, 4, FE, and Pro series models.
public enum GalaxyBudsModel: String, CaseIterable, Codable, Sendable, Identifiable {
    case budsPro = "SM-R190"
    case buds2 = "SM-R177"
    case buds2Pro = "SM-R510"
    case budsFE = "SM-R400N"
    case budsCore = "SM-R410"
    case buds3 = "SM-R530"
    case buds3Pro = "SM-R630"
    case buds3FE = "SM-R420"
    case buds4 = "SM-R540"
    case buds4Pro = "SM-R640"

    public var id: String { rawValue }

    /// Official Samsung model code (e.g. `"SM-R510"`, `"SM-R630"`, `"SM-R640"`).
    public var modelNumber: String { rawValue }

    /// Marketing product name.
    public var displayName: String {
        switch self {
        case .budsPro: return "Galaxy Buds Pro"
        case .buds2: return "Galaxy Buds2"
        case .buds2Pro: return "Galaxy Buds2 Pro"
        case .budsFE: return "Galaxy Buds FE"
        case .budsCore: return "Galaxy Buds Core"
        case .buds3: return "Galaxy Buds3"
        case .buds3Pro: return "Galaxy Buds3 Pro"
        case .buds3FE: return "Galaxy Buds3 FE"
        case .buds4: return "Galaxy Buds4"
        case .buds4Pro: return "Galaxy Buds4 Pro"
        }
    }

    /// Short compact name for selectors and badges.
    public var shortName: String {
        switch self {
        case .budsPro: return "Buds Pro"
        case .buds2: return "Buds2"
        case .buds2Pro: return "Buds2 Pro"
        case .budsFE: return "Buds FE"
        case .budsCore: return "Buds Core"
        case .buds3: return "Buds3"
        case .buds3Pro: return "Buds3 Pro"
        case .buds3FE: return "Buds3 FE"
        case .buds4: return "Buds4"
        case .buds4Pro: return "Buds4 Pro"
        }
    }

    public var formFactor: BudsFormFactor {
        switch self {
        case .budsPro, .buds2, .buds2Pro, .budsFE, .budsCore:
            return .pebble
        case .buds3, .buds3Pro, .buds3FE, .buds4, .buds4Pro:
            return .bladeStem
        }
    }

    /// Capability matrix governing protocol payloads and dynamic UI disclosure.
    public var capabilities: BudsModelCapabilities {
        switch self {
        case .budsPro:
            return BudsModelCapabilities(
                supportsAdaptiveMode: false,
                supportsANCStrength: true,
                ancStrengthSteps: 2,
                maxAmbientStep: 3,
                supportsExtraHighAmbient: false,
                supportsVoiceDetect: true,
                supportsSirenDetect: false,
                supportsAdaptiveVolume: false,
                supportsCustomEqualizer: false,
                supportsBladeLights: false,
                supportsSwipeVolume: false,
                supportsEdgeDoubleTapVolume: true,
                supportsPauseMediaWhenRemoved: false,
                usesPinchGestures: false,
                usesThreeByteOneEarbudANC: false,
                usesBitmaskNoiseCycle: false,
                usesSingleByteTouchLock: true
            )
        case .buds2:
            return BudsModelCapabilities(
                supportsAdaptiveMode: false,
                supportsANCStrength: false,
                ancStrengthSteps: 1,
                maxAmbientStep: 2,
                supportsExtraHighAmbient: false,
                supportsVoiceDetect: false,
                supportsSirenDetect: false,
                supportsAdaptiveVolume: false,
                supportsCustomEqualizer: false,
                supportsBladeLights: false,
                supportsSwipeVolume: false,
                supportsEdgeDoubleTapVolume: true,
                supportsPauseMediaWhenRemoved: false,
                usesPinchGestures: false,
                usesThreeByteOneEarbudANC: false,
                usesBitmaskNoiseCycle: false,
                usesSingleByteTouchLock: false
            )
        case .buds2Pro:
            return BudsModelCapabilities(
                supportsAdaptiveMode: false,
                supportsANCStrength: false,
                ancStrengthSteps: 1,
                maxAmbientStep: 2,
                supportsExtraHighAmbient: true,
                supportsVoiceDetect: true,
                supportsSirenDetect: false,
                supportsAdaptiveVolume: false,
                supportsCustomEqualizer: false,
                supportsBladeLights: false,
                supportsSwipeVolume: false,
                supportsEdgeDoubleTapVolume: true,
                supportsPauseMediaWhenRemoved: false,
                usesPinchGestures: false,
                usesThreeByteOneEarbudANC: false,
                usesBitmaskNoiseCycle: false,
                usesSingleByteTouchLock: false
            )
        case .budsFE, .budsCore:
            return BudsModelCapabilities(
                supportsAdaptiveMode: false,
                supportsANCStrength: false,
                ancStrengthSteps: 1,
                maxAmbientStep: 2,
                supportsExtraHighAmbient: false,
                supportsVoiceDetect: false,
                supportsSirenDetect: false,
                supportsAdaptiveVolume: false,
                supportsCustomEqualizer: false,
                supportsBladeLights: false,
                supportsSwipeVolume: false,
                supportsEdgeDoubleTapVolume: true,
                supportsPauseMediaWhenRemoved: false,
                usesPinchGestures: false,
                usesThreeByteOneEarbudANC: false,
                usesBitmaskNoiseCycle: false,
                usesSingleByteTouchLock: false
            )
        case .buds3:
            return BudsModelCapabilities(
                supportsAdaptiveMode: false,
                supportsANCStrength: true,
                ancStrengthSteps: 5,
                maxAmbientStep: 2,
                supportsExtraHighAmbient: false,
                supportsVoiceDetect: false,
                supportsSirenDetect: false,
                supportsAdaptiveVolume: false,
                supportsCustomEqualizer: true,
                supportsBladeLights: false,
                supportsSwipeVolume: true,
                supportsEdgeDoubleTapVolume: false,
                supportsPauseMediaWhenRemoved: true,
                usesPinchGestures: true,
                usesThreeByteOneEarbudANC: true,
                usesBitmaskNoiseCycle: true,
                usesSingleByteTouchLock: false
            )
        case .buds3Pro:
            return BudsModelCapabilities(
                supportsAdaptiveMode: true,
                supportsANCStrength: true,
                ancStrengthSteps: 5,
                maxAmbientStep: 4,
                supportsExtraHighAmbient: true,
                supportsVoiceDetect: true,
                supportsSirenDetect: true,
                supportsAdaptiveVolume: true,
                supportsCustomEqualizer: true,
                supportsBladeLights: true,
                supportsSwipeVolume: true,
                supportsEdgeDoubleTapVolume: false,
                supportsPauseMediaWhenRemoved: true,
                usesPinchGestures: true,
                usesThreeByteOneEarbudANC: true,
                usesBitmaskNoiseCycle: true,
                usesSingleByteTouchLock: false
            )
        case .buds3FE:
            return BudsModelCapabilities(
                supportsAdaptiveMode: false,
                supportsANCStrength: true,
                ancStrengthSteps: 5,
                maxAmbientStep: 2,
                supportsExtraHighAmbient: false,
                supportsVoiceDetect: false,
                supportsSirenDetect: false,
                supportsAdaptiveVolume: false,
                supportsCustomEqualizer: true,
                supportsBladeLights: false,
                supportsSwipeVolume: true,
                supportsEdgeDoubleTapVolume: false,
                supportsPauseMediaWhenRemoved: true,
                usesPinchGestures: true,
                usesThreeByteOneEarbudANC: true,
                usesBitmaskNoiseCycle: true,
                usesSingleByteTouchLock: false
            )
        case .buds4:
            return BudsModelCapabilities(
                supportsAdaptiveMode: false,
                supportsANCStrength: true,
                ancStrengthSteps: 5,
                maxAmbientStep: 2,
                supportsExtraHighAmbient: false,
                supportsVoiceDetect: false,
                supportsSirenDetect: false,
                supportsAdaptiveVolume: true,
                supportsCustomEqualizer: true,
                supportsBladeLights: false,
                supportsSwipeVolume: true,
                supportsEdgeDoubleTapVolume: false,
                supportsPauseMediaWhenRemoved: true,
                usesPinchGestures: true,
                usesThreeByteOneEarbudANC: true,
                usesBitmaskNoiseCycle: true,
                usesSingleByteTouchLock: false
            )
        case .buds4Pro:
            return BudsModelCapabilities(
                supportsAdaptiveMode: true,
                supportsANCStrength: true,
                ancStrengthSteps: 5,
                maxAmbientStep: 4,
                supportsExtraHighAmbient: true,
                supportsVoiceDetect: true,
                supportsSirenDetect: true,
                supportsAdaptiveVolume: true,
                supportsCustomEqualizer: true,
                supportsBladeLights: false,
                supportsSwipeVolume: true,
                supportsEdgeDoubleTapVolume: false,
                supportsPauseMediaWhenRemoved: true,
                usesPinchGestures: true,
                usesThreeByteOneEarbudANC: true,
                usesBitmaskNoiseCycle: true,
                usesSingleByteTouchLock: false
            )
        }
    }

    /// Whether this model's firmware natively exposes the Samsung BLE GATT control service (`A7A473E9`) on iOS.
    /// Older Classic-only models (Buds Pro, Buds2, Buds FE, Buds3 FE) only emit passive `0x0075` battery
    /// broadcasts over BLE on iPhone and require Bluetooth Classic RFCOMM (macOS / Windows) for ANC & EQ.
    public var supportsIOSBLEControl: Bool {
        switch self {
        case .buds2Pro, .budsCore, .buds3, .buds3Pro, .buds4, .buds4Pro:
            return true
        case .budsPro, .buds2, .budsFE, .buds3FE:
            return false
        }
    }

    // MARK: - Hardware Model / Color ID Registry

    /// Resolves a Samsung Easy Setup model/color ID (e.g. `0x0146` -> Buds2 Pro Graphite,
    /// `0x0154` -> Buds3 Pro Silver, `0x0167` -> Buds4 Pro Black).
    public static func identify(modelColorID: UInt16) -> (model: GalaxyBudsModel, colorName: String)? {
        switch modelColorID {
        // Galaxy Buds Pro (SM-R190)
        case 298: return (.budsPro, "Phantom Black")
        case 299: return (.budsPro, "Phantom Silver")
        case 300: return (.budsPro, "Phantom Violet")
        case 301: return (.budsPro, "Phantom White")
        // Galaxy Buds2 (SM-R177)
        case 313: return (.buds2, "White")
        case 314: return (.buds2, "Graphite")
        case 315: return (.buds2, "Yellow")
        case 316: return (.buds2, "Olive")
        case 317: return (.buds2, "Lavender")
        case 318: return (.buds2, "Thom Browne")
        case 319: return (.buds2, "Maison Kitsuné")
        case 320: return (.buds2, "Onyx")
        case 321: return (.buds2, "Grey")
        case 14337: return (.buds2, "Standard")
        // Galaxy Buds Core (SM-R410)
        case 322: return (.budsCore, "Graphite")
        case 323: return (.budsCore, "White")
        // Galaxy Buds2 Pro (SM-R510)
        case 325: return (.buds2Pro, "Standard")
        case 326: return (.buds2Pro, "Graphite")
        case 327: return (.buds2Pro, "White")
        case 328: return (.buds2Pro, "Bora Purple")
        // Galaxy Buds FE (SM-R400N)
        case 330: return (.budsFE, "Graphite")
        case 331: return (.budsFE, "White")
        // Galaxy Buds3 (SM-R530)
        case 333: return (.buds3, "Silver")
        case 334: return (.buds3, "White")
        // Galaxy Buds3 Pro (SM-R630)
        case 340: return (.buds3Pro, "Silver")
        case 341: return (.buds3Pro, "White")
        // Galaxy Buds3 FE (SM-R420)
        case 347: return (.buds3FE, "Silver")
        case 348: return (.buds3FE, "White")
        // Galaxy Buds4 (SM-R540)
        case 355: return (.buds4, "Black")
        case 356: return (.buds4, "White")
        // Galaxy Buds4 Pro (SM-R640)
        case 359: return (.buds4Pro, "Black")
        case 360: return (.buds4Pro, "White")
        case 361: return (.buds4Pro, "Apricot")
        default:
            return nil
        }
    }

    /// Resolves a model from Device Information Service `0x2A24` model string (e.g. `"SM-R630"`).
    public static func identify(modelNumber: String) -> GalaxyBudsModel? {
        let normalized = modelNumber.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        for model in allCases {
            if normalized.contains(model.rawValue) {
                return model
            }
        }
        return nil
    }

    /// Resolves a model from an advertised Bluetooth name using longest-match precedence
    /// so `"Buds4 Pro"` wins over `"Buds4"`, `"Buds3 Pro"` over `"Buds3"`, etc.
    public static func identify(advertisedName: String) -> GalaxyBudsModel? {
        let lower = advertisedName.lowercased()
        if lower.contains("buds4 pro") || lower.contains("buds 4 pro") || lower.contains("sm-r640") {
            return .buds4Pro
        }
        if lower.contains("buds4") || lower.contains("buds 4") || lower.contains("sm-r540") {
            return .buds4
        }
        if lower.contains("buds3 pro") || lower.contains("buds 3 pro") || lower.contains("sm-r630") {
            return .buds3Pro
        }
        if lower.contains("buds3 fe") || lower.contains("buds 3 fe") || lower.contains("sm-r420") {
            return .buds3FE
        }
        if lower.contains("buds3") || lower.contains("buds 3") || lower.contains("sm-r530") {
            return .buds3
        }
        if lower.contains("buds2 pro") || lower.contains("buds 2 pro") || lower.contains("sm-r510") {
            return .buds2Pro
        }
        if lower.contains("buds2") || lower.contains("buds 2") || lower.contains("sm-r177") {
            return .buds2
        }
        if lower.contains("buds fe") || lower.contains("sm-r400") {
            return .budsFE
        }
        if lower.contains("buds core") || lower.contains("sm-r410") {
            return .budsCore
        }
        if lower.contains("buds pro") || lower.contains("sm-r190") {
            return .budsPro
        }
        return nil
    }

    /// Broad heuristic identifying Galaxy Buds names even when localized or abbreviated.
    public static func looksLikeBuds(_ name: String?) -> Bool {
        guard let name, !name.isEmpty else { return false }
        if identify(advertisedName: name) != nil { return true }
        let lower = name.lowercased()
        return lower.contains("galaxy buds") || lower.contains("buds") || lower.contains("sm-r")
    }
}

/// Hardware feature availability matrix per Galaxy Buds generation.
public struct BudsModelCapabilities: Sendable, Equatable {
    public let supportsAdaptiveMode: Bool
    public let supportsANCStrength: Bool
    public let ancStrengthSteps: Int
    public let maxAmbientStep: Int
    public let supportsExtraHighAmbient: Bool
    public let supportsVoiceDetect: Bool
    public let supportsSirenDetect: Bool
    public let supportsAdaptiveVolume: Bool
    public let supportsCustomEqualizer: Bool
    public let supportsBladeLights: Bool
    public let supportsSwipeVolume: Bool
    public let supportsEdgeDoubleTapVolume: Bool
    public let supportsPauseMediaWhenRemoved: Bool
    public let usesPinchGestures: Bool
    public let usesThreeByteOneEarbudANC: Bool
    public let usesBitmaskNoiseCycle: Bool
    public let usesSingleByteTouchLock: Bool

    public var supportedListeningModes: [ListeningMode] {
        supportsAdaptiveMode ? [.off, .anc, .ambient, .adaptive] : [.off, .anc, .ambient]
    }

    public var supportedAmbientLevels: [AmbientVolumeLevel] {
        AmbientVolumeLevel.allCases.filter { Int($0.rawValue) <= maxAmbientStep }
    }

    public var supportedEqualizerPresets: [EqualizerPreset] {
        supportsCustomEqualizer ? EqualizerPreset.allCases : EqualizerPreset.allCases.filter { $0 != .custom }
    }
}
