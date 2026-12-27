//
//  Buds2ProCommandBuilder.swift
//  GalaxyBudsControl
//
//  Type-safe command encoder producing exact Samsung Galaxy Buds2 Pro (SM-R510) wire frames.
//

import Foundation

/// Encodes every supported Galaxy Buds2 Pro (SM-R510) control command into a framed BLE packet.
public enum Buds2ProCommandBuilder {
    /// Identifies this client session on connection (`0x88`: type=1, non-Samsung host=2, API level=34).
    public static func managerInfo() -> Data {
        SamsungPacketCodec.encode(messageID: .managerInfo, payload: [0x01, 0x02, 0x22])
    }

    /// Requests hardware and software version strings (`0x63`).
    public static func requestVersionInfo() -> Data {
        SamsungPacketCodec.encode(messageID: .versionInfo)
    }

    /// Switches between Off (`0x00`), Active Noise Cancellation (`0x01`), and Ambient Sound (`0x02`).
    public static func setListeningMode(_ mode: ListeningMode) -> Data {
        SamsungPacketCodec.encode(messageID: .noiseControls, payload: [mode.rawValue])
    }

    /// Enables or disables Active Noise Cancellation while wearing a single earbud (`0x6F`).
    public static func setANCWithOneEarbud(_ enabled: Bool) -> Data {
        SamsungPacketCodec.encode(messageID: .setANCWithOneEarbud, payload: [enabled ? 0x01 : 0x00])
    }

    /// Sets Ambient Sound amplification step (`0x84`: 0 = Low, 1 = Medium, 2 = High).
    public static func setAmbientVolume(_ level: AmbientVolumeLevel) -> Data {
        SamsungPacketCodec.encode(messageID: .ambientVolume, payload: [level.rawValue])
    }

    /// Enables or disables Extra High Ambient Volume (`0x96`, supported on Buds2 Pro revision 13+).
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

    /// Selects one of the six Galaxy Buds2 Pro hardware equalizer presets (`0x86`).
    public static func setEqualizer(_ preset: EqualizerPreset) -> Data {
        SamsungPacketCodec.encode(messageID: .equalizer, payload: [preset.rawValue])
    }

    /// Configures master touch lock and all six individual gesture flags on Buds2 Pro (`0x90`).
    /// Wire layout (7 bytes): `[touchEnabled, singleTap, doubleTap, tripleTap, touchAndHold, doubleTapInCalls, touchAndHoldInCalls]`.
    public static func setTouchControls(_ state: TouchControlsState) -> Data {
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

    /// Sets the Left and Right touch-and-hold action (`0x92`).
    public static func setTouchHoldActions(left: TouchHoldAction, right: TouchHoldAction) -> Data {
        SamsungPacketCodec.encode(messageID: .setTouchpadOption, payload: [left.rawValue, right.rawValue])
    }

    /// Configures which listening modes Touch & Hold cycles through on each earbud (`0x79`).
    /// Buds2 Pro dual-side layout (6 bytes): `[leftANC, leftAmbient, leftOff, rightANC, rightAmbient, rightOff]`.
    public static func setTouchHoldNoiseCycle(
        left: TouchHoldNoiseCycle,
        right: TouchHoldNoiseCycle
    ) -> Data {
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

    /// Enables or disables double-tapping the outer earbud edge to adjust volume (`0x95`).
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
