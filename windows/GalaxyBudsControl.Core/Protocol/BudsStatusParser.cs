using System.Text;
using GalaxyBudsControl.Core.Models;

namespace GalaxyBudsControl.Core.Protocol;

public abstract record InboundBudsEvent;

public sealed record ShortStatusEvent(
    int? LeftBattery,
    int? RightBattery,
    int? CaseBattery,
    EarbudPlacement LeftPlacement,
    EarbudPlacement RightPlacement,
    ChargingState? LeftCharging,
    ChargingState? RightCharging,
    ChargingState? CaseCharging) : InboundBudsEvent;

public sealed record ExtendedStatusEvent(
    int Revision,
    int? LeftBattery,
    int? RightBattery,
    int? CaseBattery,
    EarbudPlacement LeftPlacement,
    EarbudPlacement RightPlacement,
    ListeningMode? ListeningMode,
    EqualizerPreset? EqualizerPreset,
    AmbientVolumeLevel? AmbientVolume,
    bool? ExtraHighAmbient,
    bool? AmbientDuringCalls,
    bool? AncWithOneEarbud,
    bool? VoiceDetectEnabled,
    VoiceDetectDuration? VoiceDetectDuration,
    TouchControlsState? TouchControls,
    ChargingState? LeftCharging,
    ChargingState? RightCharging,
    ChargingState? CaseCharging,
    GalaxyBudsModel? DetectedModel,
    string? ColorName) : InboundBudsEvent;

public sealed record VersionInfoEvent(string LeftFirmware, string RightFirmware) : InboundBudsEvent;
public sealed record NoiseControlChangedEvent(ListeningMode Mode) : InboundBudsEvent;
public sealed record AmbientVolumeChangedEvent(AmbientVolumeLevel Level) : InboundBudsEvent;
public sealed record TouchLockChangedEvent(bool IsLocked) : InboundBudsEvent;
public sealed record FindMuteChangedEvent(bool LeftMuted, bool RightMuted) : InboundBudsEvent;
public sealed record AcknowledgementEvent(byte AckedMessageId) : InboundBudsEvent;

/// <summary>Parses inbound RFCOMM / BLE Samsung frames (0x60, 0x61, 0x63, 0x77, 0x84, 0x91, 0xA3).</summary>
public static class BudsStatusParser
{
    private static readonly string[] KnownFirmwarePrefixes =
        ["R190", "R177", "R510", "R400", "R410", "R530", "R630", "R420", "R540", "R640"];

    public static InboundBudsEvent? Parse(SamsungFrame frame)
    {
        if (frame.KnownMessageId is not { } id) return null;
        var bytes = frame.Payload;

        return id switch
        {
            SamsungMessageId.StatusUpdated => ParseShortStatus(bytes),
            SamsungMessageId.ExtendedStatusUpdated => ParseExtendedStatus(bytes),
            SamsungMessageId.VersionInfo => ParseVersionInfo(bytes),
            SamsungMessageId.NoiseControlsUpdate when bytes.Length >= 1 && Enum.IsDefined(typeof(ListeningMode), bytes[0])
                => new NoiseControlChangedEvent((ListeningMode)bytes[0]),
            SamsungMessageId.AmbientVolume when bytes.Length >= 1 && Enum.IsDefined(typeof(AmbientVolumeLevel), bytes[0])
                => new AmbientVolumeChangedEvent((AmbientVolumeLevel)bytes[0]),
            SamsungMessageId.TouchUpdated when bytes.Length >= 1
                => new TouchLockChangedEvent(bytes[0] == 0x01),
            SamsungMessageId.MuteEarbudStatusUpdated when bytes.Length >= 2
                => new FindMuteChangedEvent(bytes[0] != 0, bytes[1] != 0),
            SamsungMessageId.UniversalAck when bytes.Length >= 1
                => new AcknowledgementEvent(bytes[0]),
            _ => null
        };
    }

    private static ShortStatusEvent? ParseShortStatus(byte[] bytes)
    {
        if (bytes.Length < 7) return null;
        var (leftPlace, rightPlace) = DecodePlacements(bytes[5]);
        int? leftBat = leftPlace == EarbudPlacement.Disconnected ? null : ValidPercent(bytes[2]);
        int? rightBat = rightPlace == EarbudPlacement.Disconnected ? null : ValidPercent(bytes[3]);
        bool hasBudInCase = leftPlace is EarbudPlacement.InOpenCase or EarbudPlacement.InClosedCase
            || rightPlace is EarbudPlacement.InOpenCase or EarbudPlacement.InClosedCase;
        int? caseBat = hasBudInCase ? ValidPercent(bytes[6]) : null;
        var (lChg, rChg, cChg) = bytes.Length >= 8
            ? DecodeChargingBits(bytes[7], leftBat, rightBat, caseBat)
            : (null, null, null);

        return new ShortStatusEvent(leftBat, rightBat, caseBat, leftPlace, rightPlace, lChg, rChg, cChg);
    }

    private static ExtendedStatusEvent? ParseExtendedStatus(byte[] bytes)
    {
        if (bytes.Length < 13) return null;
        int revision = bytes[0];
        var (leftPlace, rightPlace) = DecodePlacements(bytes[6]);
        int? leftBat = leftPlace == EarbudPlacement.Disconnected ? null : ValidPercent(bytes[2]);
        int? rightBat = rightPlace == EarbudPlacement.Disconnected ? null : ValidPercent(bytes[3]);
        bool hasBudInCase = leftPlace is EarbudPlacement.InOpenCase or EarbudPlacement.InClosedCase
            || rightPlace is EarbudPlacement.InOpenCase or EarbudPlacement.InClosedCase;
        int? caseBat = hasBudInCase ? ValidPercent(bytes[7]) : null;

        EqualizerPreset? eq = Enum.IsDefined(typeof(EqualizerPreset), bytes[9]) ? (EqualizerPreset)bytes[9] : null;
        ListeningMode? mode = Enum.IsDefined(typeof(ListeningMode), bytes[12]) ? (ListeningMode)bytes[12] : null;

        GalaxyBudsModel? detectedModel = null;
        string? colorName = null;
        if (bytes.Length >= 16)
        {
            ushort colorCode = (ushort)(bytes[14] | (bytes[15] << 8));
            if (GalaxyBudsModelCatalog.IdentifyByModelColorId(colorCode) is { } match)
            {
                detectedModel = match.Model;
                colorName = match.ColorName;
            }
        }

        AmbientVolumeLevel? ambientVol = bytes.Length > 23 && Enum.IsDefined(typeof(AmbientVolumeLevel), bytes[23])
            ? (AmbientVolumeLevel)bytes[23] : null;
        bool? voiceDetect = bytes.Length > 26 ? bytes[26] != 0 : null;
        VoiceDetectDuration? voiceDuration = bytes.Length > 27 && Enum.IsDefined(typeof(VoiceDetectDuration), bytes[27])
            ? (VoiceDetectDuration)bytes[27] : null;
        bool? ancOne = bytes.Length > 28 ? bytes[28] != 0 : null;
        bool edgeDoubleTap = bytes.Length > 32 && bytes[32] != 0;
        bool? ambientCalls = bytes.Length > 33 ? bytes[33] != 0 : null;
        bool? extraHigh = (revision >= 13 && bytes.Length > 45) ? bytes[45] != 0 : null;

        byte touchBits = bytes[10];
        byte holdByte = bytes[11];
        byte leftHoldRaw = (byte)((holdByte >> 4) & 0x0F);
        byte rightHoldRaw = (byte)(holdByte & 0x0F);
        var leftHold = Enum.IsDefined(typeof(TouchHoldAction), leftHoldRaw) ? (TouchHoldAction)leftHoldRaw : TouchHoldAction.SwitchNoiseControls;
        var rightHold = Enum.IsDefined(typeof(TouchHoldAction), rightHoldRaw) ? (TouchHoldAction)rightHoldRaw : TouchHoldAction.SwitchNoiseControls;

        var leftCycle = new TouchHoldNoiseCycle();
        var rightCycle = new TouchHoldNoiseCycle();
        if (bytes.Length > 21)
        {
            byte cb = bytes[21];
            leftCycle = new TouchHoldNoiseCycle { Anc = (cb & 0x01) != 0, Ambient = (cb & 0x02) != 0, Off = (cb & 0x04) != 0 };
            rightCycle = new TouchHoldNoiseCycle { Anc = (cb & 0x10) != 0, Ambient = (cb & 0x20) != 0, Off = (cb & 0x40) != 0 };
        }

        var touch = new TouchControlsState
        {
            TouchEnabled = (touchBits & 0x80) != 0,
            SingleTap = (touchBits & 0x08) != 0,
            DoubleTap = (touchBits & 0x04) != 0,
            TripleTap = (touchBits & 0x02) != 0,
            TouchAndHold = (touchBits & 0x01) != 0,
            DoubleTapInCalls = (touchBits & 0x10) != 0,
            TouchAndHoldInCalls = (touchBits & 0x20) != 0,
            LeftHoldAction = leftHold,
            RightHoldAction = rightHold,
            LeftNoiseCycle = leftCycle,
            RightNoiseCycle = rightCycle,
            DoubleTapEdgeVolume = edgeDoubleTap
        };

        var (lChg, rChg, cChg) = (revision >= 11 && bytes.Length > 43)
            ? DecodeChargingBits(bytes[43], leftBat, rightBat, caseBat)
            : (null, null, null);

        return new ExtendedStatusEvent(
            revision, leftBat, rightBat, caseBat, leftPlace, rightPlace,
            mode, eq, ambientVol, extraHigh, ambientCalls, ancOne,
            voiceDetect, voiceDuration, touch, lChg, rChg, cChg,
            detectedModel, colorName);
    }

    private static VersionInfoEvent? ParseVersionInfo(byte[] bytes)
    {
        if (bytes.Length >= 8)
        {
            var ascii = Encoding.UTF8.GetString(bytes).Trim('\0', ' ', '\r', '\n', '\t');
            if (KnownFirmwarePrefixes.Any(p => ascii.Contains(p, StringComparison.OrdinalIgnoreCase)))
            {
                return new VersionInfoEvent(ascii, ascii);
            }
        }
        if (bytes.Length < 10) return null;
        string leftSw = DecodeBuildCode("R510XXU", bytes[2], bytes[3], bytes[4]);
        string rightSw = DecodeBuildCode("R510XXU", bytes[5], bytes[6], bytes[7]);
        return new VersionInfoEvent(leftSw, rightSw);
    }

    private static int? ValidPercent(byte b) => b <= 100 ? b : null;

    private static (EarbudPlacement Left, EarbudPlacement Right) DecodePlacements(byte b)
    {
        byte l = (byte)((b >> 4) & 0x0F);
        byte r = (byte)(b & 0x0F);
        return (
            Enum.IsDefined(typeof(EarbudPlacement), l) ? (EarbudPlacement)l : EarbudPlacement.Disconnected,
            Enum.IsDefined(typeof(EarbudPlacement), r) ? (EarbudPlacement)r : EarbudPlacement.Disconnected
        );
    }

    private static (ChargingState? Left, ChargingState? Right, ChargingState? Case) DecodeChargingBits(
        byte bitmask, int? leftBat, int? rightBat, int? caseBat)
    {
        ChargingState Map(bool chg, int? level) =>
            chg ? (level == 100 ? ChargingState.FullyCharged : ChargingState.Charging) : ChargingState.Discharging;
        return (
            Map((bitmask & 0x10) != 0, leftBat),
            Map((bitmask & 0x04) != 0, rightBat),
            Map((bitmask & 0x01) != 0, caseBat)
        );
    }

    private static string DecodeBuildCode(string prefix, byte b0, byte b1, byte b2)
    {
        const string years = "OPQRSTUVWXYZABCDEFGHIJKLMN";
        const string months = "ABCDEFGHIJKL";
        int rev = b0 & 0x0F;
        char y = years[(b1 >> 4) % years.Length];
        char m = months[(b1 & 0x0F) % months.Length];
        return $"{prefix}{rev}A{y}{m}{b2 & 0x0F:X}";
    }
}

public sealed record ParsedBudsAdvertisement(
    bool IsSamsungBuds,
    bool HasSwiftPairHint,
    GalaxyBudsModel? DetectedModel,
    ushort? ModelColorId,
    string? ColorName,
    bool IsLidOpenPopupInvited,
    int? CaseBattery,
    int? LeftBattery,
    int? RightBattery)
{
    public bool HasBatteryReadings => CaseBattery.HasValue || LeftBattery.HasValue || RightBattery.HasValue;
}

/// <summary>Parses Samsung BLE 0x0075 Easy Setup payloads (without company ID prefix, as delivered by WinRT).</summary>
public static class SamsungAdvertisementParser
{
    public static ParsedBudsAdvertisement? ParseWinRtManufacturerPayload(
        ushort companyId,
        ReadOnlySpan<byte> payload,
        string? advertisedName = null)
    {
        bool isSamsung = false;
        bool swiftPair = false;
        GalaxyBudsModel? model = null;
        ushort? colorId = null;
        string? colorName = null;
        bool lidOpen = false;
        int? caseBat = null, leftBat = null, rightBat = null;

        if (companyId == SamsungUuids.MicrosoftCompanyId && payload.Length >= 1 && payload[0] == 0x03)
        {
            swiftPair = true;
        }
        else if (companyId == SamsungUuids.SamsungCompanyId && payload.Length >= 2)
        {
            if (payload[0] == 0x42 && payload[1] == 0x09)
            {
                isSamsung = true;
                // Without the 2-byte company ID prefix, offsets shift by -2 (14..15 -> 12..13, 17 -> 15)
                if (payload.Length >= 14)
                {
                    ushort id = (ushort)((payload[12] << 8) | payload[13]);
                    if (GalaxyBudsModelCatalog.IdentifyByModelColorId(id) is { } match)
                    {
                        colorId = id;
                        model = match.Model;
                        colorName = match.ColorName;
                    }
                    else if (id > 0)
                    {
                        colorId = id;
                    }
                }
                if (payload.Length >= 16 && (payload[15] & 0x80) == 0)
                {
                    lidOpen = true;
                }
                if (payload.Length >= 34)
                {
                    lidOpen = true;
                    int blockStart = payload.Length >= 37 ? payload.Length - 13 : 24;
                    if (blockStart + 10 <= payload.Length)
                    {
                        caseBat = payload[blockStart + 7] <= 100 ? payload[blockStart + 7] : null;
                        leftBat = payload[blockStart + 8] <= 100 ? payload[blockStart + 8] : null;
                        rightBat = payload[blockStart + 9] <= 100 ? payload[blockStart + 9] : null;
                    }
                }
            }
            else if (GalaxyBudsModelCatalog.LooksLikeBuds(advertisedName))
            {
                isSamsung = true;
            }
        }

        if (!string.IsNullOrWhiteSpace(advertisedName))
        {
            if (GalaxyBudsModelCatalog.IdentifyByName(advertisedName) is { } byName)
            {
                model ??= byName;
                isSamsung = true;
            }
            else if (GalaxyBudsModelCatalog.LooksLikeBuds(advertisedName))
            {
                isSamsung = true;
            }
        }

        if (!isSamsung && model is null && !swiftPair) return null;
        return new ParsedBudsAdvertisement(isSamsung, swiftPair, model, colorId, colorName, lidOpen, caseBat, leftBat, rightBat);
    }
}
