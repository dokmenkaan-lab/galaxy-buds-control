//
//  Buds2ProCommandBuilder.swift
//  GalaxyBudsControl
//
//  Model-aware command encoder producing exact Samsung Galaxy Buds Pro, Buds2,
//  Buds2 Pro, Buds FE, Buds3, Buds3 Pro, Buds3 FE, Buds4, and Buds4 Pro wire frames.
//

import Foundation

/// Encodes every supported Galaxy Buds control command into a CRC-16/XMODEM framed BLE packet,
/// adapting payload layouts per hardware generation (`BudsPro` through `Buds4Pro`).
public enum Buds2ProCommandBuilder {
    /// Identifies this client session on connection (`0x88`: type=1, non-Samsung host=2, API level=34).
    public static func managerInfo() -> Data {
        SamsungPacketCodec.encode(messageID: .managerInfo, payload: [0x01, 0x02, 0x22])
    }

    /// Requests hardware and software version strings (`0x63`).
    public static func requestVersionInfo() -> Data {
        SamsungPacketCodec.encode(messageID: .versionInfo)
    }

    /// Switches between Off (`0x00`), ANC (`0x01`), Ambient (`0x02`), and Adaptive (`0x03`, Buds3 Pro / Buds4 Pro).
    public static func setListeningMode(_ mode: ListeningMode) -> Data {
        SamsungPacketCodec.encode(messageID: .noiseControls, payload: [mode.rawValue])
    }

    /// Sets ANC strength (`0x83`: `0...4` on Buds3/Buds4 series, `0...1` on Buds Pro).
    public static func setANCStrength(_ level: Int, model: GalaxyBudsModel = .buds3Pro) -> Data {
        let maxLevel = max(model.capabilities.ancStrengthSteps - 1, 1)
        let clamped = UInt8(min(max(level, 0), maxLevel))
        return SamsungPacketCodec.encode(messageID: .setANCStrength, payload: [clamped])
    }

    /// Enables or disables Active Noise Cancellation while wearing a single earbud (`0x6F`).
    /// Buds3 / Buds4 families expect a 3-byte `[0x00, 0x00, on]` payload; earlier models expect 1 byte `[on]`.
    public static func setANCWithOneEarbud(_ enabled: Bool, model: GalaxyBudsModel = .buds2Pro) -> Data {
        let flag: UInt8 = enabled ? 0x01 : 0x00
        let payload: [UInt8] = model.capabilities.usesThreeByteOneEarbudANC ? [0x00, 0x00, flag] : [flag]
        return SamsungPacketCodec.encode(messageID: .setANCWithOneEarbud, payload: payload)
    }

    /// Sets Ambient Sound amplification step (`0x84`). Clamped automatically to the model's supported step count.
    public static func setAmbientVolume(_ level: AmbientVolumeLevel, model: GalaxyBudsModel = .buds2Pro) -> Data {
        let clamped = UInt8(min(Int(level.rawValue), model.capabilities.maxAmbientStep))
        return SamsungPacketCodec.encode(messageID: .ambientVolume, payload: [clamped])
    }

    /// Enables or disables Extra High Ambient Volume (`0x96`).
    public static func setExtraHighAmbient(_ enabled: Bool) -> Data {
        SamsungPacketCodec.encode(messageID: .setExtraHighAmbient, payload: [enabled ? 0x01 : 0x00])
    }

    /// Enables or disables Ambient Sound during voice calls (`0x8B`).
    public static func setAmbientDuringCalls(_ enabled: Bool) -> Data {
        SamsungPacketCodec.encode(messageID: .setAmbientDuringCalls, payload: [enabled ? 0x01 : 0x00])
    }

    /// Enables or disables Voice Detect / conversation detection (`0x7A`).
    public static func setVoiceDetect(_ enabled: Bool) -> Data {
        SamsungPacketCodec.encode(messageID: .setVoiceDetect, payload: [enabled ? 0x01 : 0x00])
    }

    /// Sets how long Voice Detect waits after speech ends (`0x7B`: 0 = 5s, 1 = 10s, 2 = 15s).
    public static func setVoiceDetectDuration(_ duration: VoiceDetectDuration) -> Data {
        SamsungPacketCodec.encode(messageID: .setVoiceDetectDuration, payload: [duration.rawValue])
    }

    /// Enables or disables Siren Detection on Buds3 Pro and Buds4 Pro (`0xDE`).
    public static func setSirenDetect(_ enabled: Bool) -> Data {
        SamsungPacketCodec.encode(messageID: .setSirenDetect, payload: [enabled ? 0x01 : 0x00])
    }

    /// Enables or disables Adaptive Volume on Buds3 Pro, Buds4, and Buds4 Pro (`0xD9`).
    public static func setAdaptiveVolume(_ enabled: Bool) -> Data {
        SamsungPacketCodec.encode(messageID: .setAdaptiveVolume, payload: [enabled ? 0x01 : 0x00])
    }

    /// Enables or disables automatic media pause when removing an earbud (`0x6C`, Buds3 / Buds4 series).
    public static func setPauseMediaWhenRemoved(_ enabled: Bool) -> Data {
        SamsungPacketCodec.encode(messageID: .setPauseMediaWhenRemoved, payload: [enabled ? 0x01 : 0x00])
    }

    /// Selects a hardware equalizer preset (`0x86`: `0...5`, or `6` for custom 9-band curve on Buds3 / Buds4).
    public static func setEqualizer(_ preset: EqualizerPreset) -> Data {
        SamsungPacketCodec.encode(messageID: .equalizer, payload: [preset.rawValue])
    }

    /// Sends the 9-band Custom Equalizer curve (`0x89`: `[9, b0...b8]` signed Int8 gains in `-10...10`)
    /// supported on Galaxy Buds3, Buds3 Pro, Buds3 FE, Buds4, and Buds4 Pro.
    public static func setCustomEqualizer(bands: [Int]) -> Data {
        var payload: [UInt8] = [0x09]
        for index in 0..<9 {
            let value = index < bands.count ? bands[index] : 0
            let clamped = Int8(min(max(value, -10), 10))
            payload.append(UInt8(bitPattern: clamped))
        }
        return SamsungPacketCodec.encode(messageID: .customEqualizerSend, payload: payload)
    }

    /// Configures touch/pinch gesture locks and Blade Lights (`0x90`) according to hardware generation.
    public static func setTouchControls(
        _ state: TouchControlsState,
        model: GalaxyBudsModel = .buds2Pro
    ) -> Data {
        let caps = model.capabilities

        if caps.usesSingleByteTouchLock {
            // Galaxy Buds Pro: 1 byte (1 = locked, 0 = unlocked).
            return SamsungPacketCodec.encode(messageID: .lockTouchpad, payload: [state.touchEnabled ? 0x00 : 0x01])
        }

        if model == .buds3Pro {
            // Buds3 Pro over BLE requires leading 0x01; disabling touches clears pinch & swipe bits.
            let active = state.touchEnabled
            let payload: [UInt8] = [
                0x01,
                (active && state.singleTap) ? 0x01 : 0x00,
                (active && state.doubleTap) ? 0x01 : 0x00,
                (active && state.tripleTap) ? 0x01 : 0x00,
                state.touchAndHold ? 0x01 : 0x00,
                (active && state.doubleTapInCalls) ? 0x01 : 0x00,
                (active && state.touchAndHoldInCalls) ? 0x01 : 0x00,
                (active && state.swipeVolume) ? 0x01 : 0x00,
                state.bladeLightStyle.rawValue,
                0x01
            ]
            return SamsungPacketCodec.encode(messageID: .lockTouchpad, payload: payload)
        }

        if model == .buds4 || model == .buds4Pro {
            // Buds4 family 10-byte payload.
            let payload: [UInt8] = [
                state.touchEnabled ? 0x01 : 0x00,
                state.singleTap ? 0x01 : 0x00,
                state.doubleTap ? 0x01 : 0x00,
                state.tripleTap ? 0x01 : 0x00,
                state.touchAndHold ? 0x01 : 0x00,
                state.doubleTapInCalls ? 0x01 : 0x00,
                state.touchAndHoldInCalls ? 0x01 : 0x00,
                state.swipeVolume ? 0x01 : 0x00,
                0x01,
                0x01
            ]
            return SamsungPacketCodec.encode(messageID: .lockTouchpad, payload: payload)
        }

        // Buds2, Buds2 Pro, Buds FE, Buds3, Buds3 FE: 7-byte payload.
        let payload: [UInt8] = [
            state.touchEnabled ? 0x01 : 0x00,
            state.singleTap ? 0x01 : 0x00,
            state.doubleTap ? 0x01 : 0x00,
            state.tripleTap ? 0x01 : 0x00,
            state.touchAndHold ? 0x01 : 0x00,
            state.doubleTapInCalls ? 0x01 : 0x00,
            state.touchAndHoldInCalls ? 0x01 : 0x00
        ]
        return SamsungPacketCodec.encode(messageID: .lockTouchpad, payload: payload)
    }

    /// Sets the Left and Right touch-and-hold / pinch-and-hold action (`0x92`).
    public static func setTouchHoldActions(left: TouchHoldAction, right: TouchHoldAction) -> Data {
        SamsungPacketCodec.encode(messageID: .setTouchpadOption, payload: [left.rawValue, right.rawValue])
    }

    /// Configures which listening modes Touch/Pinch & Hold cycles through on each earbud (`0x79`).
    /// - Buds2 / Buds2 Pro / Buds FE: 6 bytes `[leftANC, leftAmbient, leftOff, rightANC, rightAmbient, rightOff]`
    /// - Buds3 / Buds4 series: 2 bytes `[leftBitmask, rightBitmask]` where bits are `0x08` ANC, `0x04` Off, `0x02` Adaptive, `0x01` Ambient.
    public static func setTouchHoldNoiseCycle(
        left: TouchHoldNoiseCycle,
        right: TouchHoldNoiseCycle,
        model: GalaxyBudsModel = .buds2Pro
    ) -> Data {
        if model.capabilities.usesBitmaskNoiseCycle {
            func bitmask(_ cycle: TouchHoldNoiseCycle) -> UInt8 {
                var mask: UInt8 = 0
                if cycle.anc { mask |= 0x08 }
                if cycle.off { mask |= 0x04 }
                if cycle.adaptive && model.capabilities.supportsAdaptiveMode { mask |= 0x02 }
                if cycle.ambient { mask |= 0x01 }
                return mask
            }
            return SamsungPacketCodec.encode(
                messageID: .setTouchHoldNoiseControls,
                payload: [bitmask(left), bitmask(right)]
            )
        }

        let payload: [UInt8] = [
            left.anc ? 0x01 : 0x00,
            left.ambient ? 0x01 : 0x00,
            left.off ? 0x01 : 0x00,
            right.anc ? 0x01 : 0x00,
            right.ambient ? 0x01 : 0x00,
            right.off ? 0x01 : 0x00
        ]
        return SamsungPacketCodec.encode(messageID: .setTouchHoldNoiseControls, payload: payload)
    }

    /// Enables or disables double-tapping the outer earbud edge to adjust volume (`0x95`, Pebble series).
    public static func setDoubleTapEdgeVolume(_ enabled: Bool) -> Data {
        SamsungPacketCodec.encode(messageID: .setOutsideDoubleTapVolume, payload: [enabled ? 0x01 : 0x00])
    }

    /// Starts the Find My Earbuds audible chirping beacon (`0xA0`).
    public static func startFindMyEarbuds() -> Data {
        SamsungPacketCodec.encode(messageID: .findMyEarbudsStart)
    }

    /// Stops the Find My Earbuds audible chirping beacon (`0xA1`).
    public static func stopFindMyEarbuds() -> Data {
        SamsungPacketCodec.encode(messageID: .findMyEarbudsStop)
    }

    /// Mutes or unmutes individual earbuds while Find My Earbuds is ringing (`0xA2`).
    public static func setFindMyEarbudsMute(leftMuted: Bool, rightMuted: Bool) -> Data {
        SamsungPacketCodec.encode(
            messageID: .muteEarbud,
            payload: [leftMuted ? 0x01 : 0x00, rightMuted ? 0x01 : 0x00]
        )
    }

    /// Sends the factory reset command (`0x50`). Always require explicit user confirmation before invoking.
    public static func factoryReset() -> Data {
        SamsungPacketCodec.encode(messageID: .reset)
    }
}
