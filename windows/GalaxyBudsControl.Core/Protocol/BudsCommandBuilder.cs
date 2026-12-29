using GalaxyBudsControl.Core.Models;

namespace GalaxyBudsControl.Core.Protocol;

/// <summary>Model-aware command encoder for all 10 Samsung Galaxy Buds models.</summary>
public static class BudsCommandBuilder
{
    public static byte[] ManagerInfo() =>
        SamsungPacketCodec.Encode(SamsungMessageId.ManagerInfo, [0x01, 0x02, 0x22]);

    public static byte[] RequestVersionInfo() =>
        SamsungPacketCodec.Encode(SamsungMessageId.VersionInfo);

    public static byte[] SetListeningMode(ListeningMode mode) =>
        SamsungPacketCodec.Encode(SamsungMessageId.NoiseControls, [(byte)mode]);

    public static byte[] SetAncStrength(int level, GalaxyBudsModel model = GalaxyBudsModel.Buds3Pro)
    {
        int maxLevel = Math.Max(model.GetCapabilities().AncStrengthSteps - 1, 1);
        byte clamped = (byte)Math.Clamp(level, 0, maxLevel);
        return SamsungPacketCodec.Encode(SamsungMessageId.SetAncStrength, [clamped]);
    }

    public static byte[] SetAncWithOneEarbud(bool enabled, GalaxyBudsModel model = GalaxyBudsModel.Buds2Pro)
    {
        byte flag = enabled ? (byte)0x01 : (byte)0x00;
        byte[] payload = model.GetCapabilities().UsesThreeByteOneEarbudAnc ? [0x00, 0x00, flag] : [flag];
        return SamsungPacketCodec.Encode(SamsungMessageId.SetAncWithOneEarbud, payload);
    }

    public static byte[] SetAmbientVolume(AmbientVolumeLevel level, GalaxyBudsModel model = GalaxyBudsModel.Buds2Pro)
    {
        byte clamped = (byte)Math.Min((int)level, model.GetCapabilities().MaxAmbientStep);
        return SamsungPacketCodec.Encode(SamsungMessageId.AmbientVolume, [clamped]);
    }

    public static byte[] SetExtraHighAmbient(bool enabled) =>
        SamsungPacketCodec.Encode(SamsungMessageId.SetExtraHighAmbient, [enabled ? (byte)0x01 : (byte)0x00]);

    public static byte[] SetAmbientDuringCalls(bool enabled) =>
        SamsungPacketCodec.Encode(SamsungMessageId.SetAmbientDuringCalls, [enabled ? (byte)0x01 : (byte)0x00]);

    public static byte[] SetVoiceDetect(bool enabled) =>
        SamsungPacketCodec.Encode(SamsungMessageId.SetVoiceDetect, [enabled ? (byte)0x01 : (byte)0x00]);

    public static byte[] SetVoiceDetectDuration(VoiceDetectDuration duration) =>
        SamsungPacketCodec.Encode(SamsungMessageId.SetVoiceDetectDuration, [(byte)duration]);

    public static byte[] SetSirenDetect(bool enabled) =>
        SamsungPacketCodec.Encode(SamsungMessageId.SetSirenDetect, [enabled ? (byte)0x01 : (byte)0x00]);

    public static byte[] SetAdaptiveVolume(bool enabled) =>
        SamsungPacketCodec.Encode(SamsungMessageId.SetAdaptiveVolume, [enabled ? (byte)0x01 : (byte)0x00]);

    public static byte[] SetPauseMediaWhenRemoved(bool enabled) =>
        SamsungPacketCodec.Encode(SamsungMessageId.SetPauseMediaWhenRemoved, [enabled ? (byte)0x01 : (byte)0x00]);

    public static byte[] SetEqualizer(EqualizerPreset preset) =>
        SamsungPacketCodec.Encode(SamsungMessageId.Equalizer, [(byte)preset]);

    public static byte[] SetCustomEqualizer(IReadOnlyList<int> bands)
    {
        var payload = new byte[10];
        payload[0] = 0x09;
        for (int i = 0; i < 9; i++)
        {
            int val = i < bands.Count ? bands[i] : 0;
            payload[i + 1] = unchecked((byte)(sbyte)Math.Clamp(val, -10, 10));
        }
        return SamsungPacketCodec.Encode(SamsungMessageId.CustomEqualizerSend, payload);
    }

    public static byte[] SetTouchControls(TouchControlsState state, GalaxyBudsModel model = GalaxyBudsModel.Buds2Pro)
    {
        var caps = model.GetCapabilities();
        if (caps.UsesSingleByteTouchLock)
        {
            return SamsungPacketCodec.Encode(SamsungMessageId.LockTouchpad, [state.TouchEnabled ? (byte)0x00 : (byte)0x01]);
        }

        if (model == GalaxyBudsModel.Buds3Pro)
        {
            bool active = state.TouchEnabled;
            byte[] payload =
            [
                0x01,
                (active && state.SingleTap) ? (byte)0x01 : (byte)0x00,
                (active && state.DoubleTap) ? (byte)0x01 : (byte)0x00,
                (active && state.TripleTap) ? (byte)0x01 : (byte)0x00,
                state.TouchAndHold ? (byte)0x01 : (byte)0x00,
                (active && state.DoubleTapInCalls) ? (byte)0x01 : (byte)0x00,
                (active && state.TouchAndHoldInCalls) ? (byte)0x01 : (byte)0x00,
                (active && state.SwipeVolume) ? (byte)0x01 : (byte)0x00,
                (byte)state.BladeLightStyle,
                0x01
            ];
            return SamsungPacketCodec.Encode(SamsungMessageId.LockTouchpad, payload);
        }

        if (model is GalaxyBudsModel.Buds4 or GalaxyBudsModel.Buds4Pro)
        {
            byte[] payload =
            [
                state.TouchEnabled ? (byte)0x01 : (byte)0x00,
                state.SingleTap ? (byte)0x01 : (byte)0x00,
                state.DoubleTap ? (byte)0x01 : (byte)0x00,
                state.TripleTap ? (byte)0x01 : (byte)0x00,
                state.TouchAndHold ? (byte)0x01 : (byte)0x00,
                state.DoubleTapInCalls ? (byte)0x01 : (byte)0x00,
                state.TouchAndHoldInCalls ? (byte)0x01 : (byte)0x00,
                state.SwipeVolume ? (byte)0x01 : (byte)0x00,
                0x01,
                0x01
            ];
            return SamsungPacketCodec.Encode(SamsungMessageId.LockTouchpad, payload);
        }

        byte[] legacy =
        [
            state.TouchEnabled ? (byte)0x01 : (byte)0x00,
            state.SingleTap ? (byte)0x01 : (byte)0x00,
            state.DoubleTap ? (byte)0x01 : (byte)0x00,
            state.TripleTap ? (byte)0x01 : (byte)0x00,
            state.TouchAndHold ? (byte)0x01 : (byte)0x00,
            state.DoubleTapInCalls ? (byte)0x01 : (byte)0x00,
            state.TouchAndHoldInCalls ? (byte)0x01 : (byte)0x00
        ];
        return SamsungPacketCodec.Encode(SamsungMessageId.LockTouchpad, legacy);
    }

    public static byte[] SetTouchHoldActions(TouchHoldAction left, TouchHoldAction right) =>
        SamsungPacketCodec.Encode(SamsungMessageId.SetTouchpadOption, [(byte)left, (byte)right]);

    public static byte[] SetTouchHoldNoiseCycle(
        TouchHoldNoiseCycle left,
        TouchHoldNoiseCycle right,
        GalaxyBudsModel model = GalaxyBudsModel.Buds2Pro)
    {
        var caps = model.GetCapabilities();
        if (caps.UsesBitmaskNoiseCycle)
        {
            byte Mask(TouchHoldNoiseCycle c)
            {
                byte m = 0;
                if (c.Anc) m |= 0x08;
                if (c.Off) m |= 0x04;
                if (c.Adaptive && caps.SupportsAdaptiveMode) m |= 0x02;
                if (c.Ambient) m |= 0x01;
                return m;
            }
            return SamsungPacketCodec.Encode(SamsungMessageId.SetTouchHoldNoiseControls, [Mask(left), Mask(right)]);
        }

        return SamsungPacketCodec.Encode(SamsungMessageId.SetTouchHoldNoiseControls,
        [
            left.Anc ? (byte)0x01 : (byte)0x00,
            left.Ambient ? (byte)0x01 : (byte)0x00,
            left.Off ? (byte)0x01 : (byte)0x00,
            right.Anc ? (byte)0x01 : (byte)0x00,
            right.Ambient ? (byte)0x01 : (byte)0x00,
            right.Off ? (byte)0x01 : (byte)0x00
        ]);
    }

    public static byte[] SetDoubleTapEdgeVolume(bool enabled) =>
        SamsungPacketCodec.Encode(SamsungMessageId.SetOutsideDoubleTapVolume, [enabled ? (byte)0x01 : (byte)0x00]);

    public static byte[] StartFindMyEarbuds() =>
        SamsungPacketCodec.Encode(SamsungMessageId.FindMyEarbudsStart);

    public static byte[] StopFindMyEarbuds() =>
        SamsungPacketCodec.Encode(SamsungMessageId.FindMyEarbudsStop);

    public static byte[] SetFindMyEarbudsMute(bool leftMuted, bool rightMuted) =>
        SamsungPacketCodec.Encode(SamsungMessageId.MuteEarbud, [leftMuted ? (byte)0x01 : (byte)0x00, rightMuted ? (byte)0x01 : (byte)0x00]);

    public static byte[] FactoryReset() =>
        SamsungPacketCodec.Encode(SamsungMessageId.Reset);
}
