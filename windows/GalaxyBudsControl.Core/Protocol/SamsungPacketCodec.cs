namespace GalaxyBudsControl.Core.Protocol;

/// <summary>Hardware-verified Bluetooth Classic RFCOMM SPP and BLE GATT UUIDs for Samsung Galaxy Buds.</summary>
public static class SamsungUuids
{
    // Bluetooth Classic RFCOMM / SPP Service UUIDs (Full bidirectional 0x60/0x61 + controls on all 10 models)
    public static readonly Guid RfcommSppNew = new("2E73A4AD-332D-41FC-90E2-16BEF06523F2");
    public static readonly Guid RfcommSppStandard = new("00001101-0000-1000-8000-00805F9B34FB");
    public static readonly Guid RfcommSmepSpp = new("F8620674-A1ED-41AB-A8B9-DE9AD655729D");
    public static readonly Guid RfcommSppLegacy = new("00001102-0000-1000-8000-00805F9B34FD");

    public static readonly Guid[] OrderedRfcommUuids =
    [
        RfcommSppNew,
        RfcommSppStandard,
        RfcommSmepSpp,
        RfcommSppLegacy
    ];

    // BLE GATT Samsung Control Pipe
    public static readonly Guid BleControlService = new("A7A473E9-19C6-491B-AEA6-7EA92B8F043A");
    public static readonly Guid BleWriteCharacteristic = new("A7A48311-19C6-491B-AEA6-7EA92B8F043A");
    public static readonly Guid BleNotifyCharacteristic = new("A7A48322-19C6-491B-AEA6-7EA92B8F043A");

    // Standard Bluetooth SIG GATT Services & Characteristics
    public static readonly Guid BatteryService = new("0000180F-0000-1000-8000-00805F9B34FB");
    public static readonly Guid BatteryLevelCharacteristic = new("00002A19-0000-1000-8000-00805F9B34FB");
    public static readonly Guid BatteryStatusCharacteristic = new("00002BED-0000-1000-8000-00805F9B34FB");
    public static readonly Guid PresentationFormatDescriptor = new("00002904-0000-1000-8000-00805F9B34FB");

    public static readonly Guid DeviceInfoService = new("0000180A-0000-1000-8000-00805F9B34FB");
    public static readonly Guid ModelNumberCharacteristic = new("00002A24-0000-1000-8000-00805F9B34FB");
    public static readonly Guid FirmwareRevisionCharacteristic = new("00002A26-0000-1000-8000-00805F9B34FB");
    public static readonly Guid HardwareRevisionCharacteristic = new("00002A27-0000-1000-8000-00805F9B34FB");

    public const ushort SamsungCompanyId = 0x0075;
    public const ushort MicrosoftCompanyId = 0x0006;
}

/// <summary>CRC-16/XMODEM (poly 0x1021, init 0x0000) matching Samsung Galaxy Buds wire framing.</summary>
public static class Crc16Ccitt
{
    public static ushort Compute(ReadOnlySpan<byte> data)
    {
        ushort crc = 0x0000;
        foreach (byte b in data)
        {
            crc ^= (ushort)(b << 8);
            for (int bit = 0; bit < 8; bit++)
            {
                crc = (crc & 0x8000) != 0
                    ? (ushort)((crc << 1) ^ 0x1021)
                    : (ushort)(crc << 1);
            }
        }
        return crc;
    }
}

public enum SamsungMessageId : byte
{
    UniversalAck = 0x2F,
    Reset = 0x50,
    StatusUpdated = 0x60,
    ExtendedStatusUpdated = 0x61,
    VersionInfo = 0x63,
    SetPauseMediaWhenRemoved = 0x6C,
    SetAncWithOneEarbud = 0x6F,
    NoiseControlsUpdate = 0x77,
    NoiseControls = 0x78,
    SetTouchHoldNoiseControls = 0x79,
    SetVoiceDetect = 0x7A,
    SetVoiceDetectDuration = 0x7B,
    SetAncStrength = 0x83,
    AmbientVolume = 0x84,
    Equalizer = 0x86,
    ManagerInfo = 0x88,
    CustomEqualizerSend = 0x89,
    SetAmbientDuringCalls = 0x8B,
    LockTouchpad = 0x90,
    TouchUpdated = 0x91,
    SetTouchpadOption = 0x92,
    SetOutsideDoubleTapVolume = 0x95,
    SetExtraHighAmbient = 0x96,
    FindMyEarbudsStart = 0xA0,
    FindMyEarbudsStop = 0xA1,
    MuteEarbud = 0xA2,
    MuteEarbudStatusUpdated = 0xA3,
    SetAdaptiveVolume = 0xD9,
    SetSirenDetect = 0xDE
}

public sealed record SamsungFrame(byte MessageId, byte[] Payload)
{
    public SamsungMessageId? KnownMessageId => Enum.IsDefined(typeof(SamsungMessageId), MessageId)
        ? (SamsungMessageId)MessageId
        : null;
}

/// <summary>Encodes and decodes Samsung Galaxy Buds FD…DD frames with CRC-16/XMODEM.</summary>
public static class SamsungPacketCodec
{
    public const byte StartOfMessage = 0xFD;
    public const byte EndOfMessage = 0xDD;

    public static byte[] Encode(SamsungMessageId messageId, ReadOnlySpan<byte> payload = default)
        => Encode((byte)messageId, payload);

    public static byte[] Encode(byte messageId, ReadOnlySpan<byte> payload = default)
    {
        int sizeField = 1 + payload.Length + 2; // msgID + payload + CRC16
        int totalLength = 1 + 2 + sizeField + 1;
        var frame = new byte[totalLength];
        frame[0] = StartOfMessage;
        frame[1] = (byte)(sizeField & 0xFF);
        frame[2] = (byte)((sizeField >> 8) & 0xFF);
        frame[3] = messageId;
        if (!payload.IsEmpty)
        {
            payload.CopyTo(frame.AsSpan(4));
        }

        ushort crc = Crc16Ccitt.Compute(frame.AsSpan(3, 1 + payload.Length));
        int crcIndex = 4 + payload.Length;
        frame[crcIndex] = (byte)(crc & 0xFF);
        frame[crcIndex + 1] = (byte)((crc >> 8) & 0xFF);
        frame[crcIndex + 2] = EndOfMessage;
        return frame;
    }

    public static SamsungFrame? DecodeSingleFrame(ReadOnlySpan<byte> data)
    {
        if (data.Length < 7 || data[0] != StartOfMessage) return null;
        int sizeField = (data[1] | (data[2] << 8)) & 0x03FF;
        if (sizeField < 3) return null;
        int totalLength = 3 + sizeField + 1;
        if (data.Length < totalLength || data[totalLength - 1] != EndOfMessage) return null;

        int payloadLength = sizeField - 3;
        ushort expectedCrc = (ushort)(data[4 + payloadLength] | (data[5 + payloadLength] << 8));
        ushort actualCrc = Crc16Ccitt.Compute(data.Slice(3, 1 + payloadLength));
        if (expectedCrc != actualCrc) return null;

        return new SamsungFrame(data[3], data.Slice(4, payloadLength).ToArray());
    }

    public static string ToHex(ReadOnlySpan<byte> bytes) => Convert.ToHexString(bytes);
}

/// <summary>Stateful reassembler for chunked RFCOMM / BLE notification streams.</summary>
public sealed class SamsungFrameStreamAssembler
{
    private readonly List<byte> _buffer = new(512);

    public void Reset() => _buffer.Clear();

    public List<SamsungFrame> Append(ReadOnlySpan<byte> chunk)
    {
        var results = new List<SamsungFrame>();
        foreach (byte b in chunk) _buffer.Add(b);

        while (_buffer.Count >= 7)
        {
            int startIndex = _buffer.IndexOf(SamsungPacketCodec.StartOfMessage);
            if (startIndex < 0)
            {
                _buffer.Clear();
                break;
            }
            if (startIndex > 0)
            {
                _buffer.RemoveRange(0, startIndex);
            }
            if (_buffer.Count < 7) break;

            int sizeField = (_buffer[1] | (_buffer[2] << 8)) & 0x03FF;
            if (sizeField < 3 || sizeField > 512)
            {
                _buffer.RemoveAt(0);
                continue;
            }

            int totalLength = 3 + sizeField + 1;
            if (_buffer.Count < totalLength) break;

            var candidate = _buffer.GetRange(0, totalLength).ToArray();
            var frame = SamsungPacketCodec.DecodeSingleFrame(candidate);
            if (frame is not null)
            {
                results.Add(frame);
                _buffer.RemoveRange(0, totalLength);
            }
            else
            {
                _buffer.RemoveAt(0);
            }
        }

        if (_buffer.Count > 4096) _buffer.Clear();
        return results;
    }
}
