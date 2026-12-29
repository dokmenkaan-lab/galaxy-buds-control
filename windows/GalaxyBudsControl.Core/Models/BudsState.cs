namespace GalaxyBudsControl.Core.Models;

/// <summary>Strict monochrome appearance mode — ONLY Pure White or Pure Black.</summary>
public enum AppearanceMode
{
    White,
    Black
}

public enum ConnectionStatusKind
{
    Idle,
    BluetoothOff,
    Scanning,
    Discovered,
    Connecting,
    DiscoveringServices,
    Connected,
    Reconnecting,
    Disconnecting,
    Failed
}

public enum BluetoothTransportKind
{
    None,
    RfcommClassic,
    BleGatt
}

public enum ListeningMode : byte
{
    Off = 0x00,
    Anc = 0x01,
    Ambient = 0x02,
    Adaptive = 0x03
}

public enum EqualizerPreset : byte
{
    Normal = 0x00,
    BassBoost = 0x01,
    Soft = 0x02,
    Dynamic = 0x03,
    Clear = 0x04,
    TrebleBoost = 0x05,
    Custom = 0x06
}

public enum AmbientVolumeLevel : byte
{
    Low = 0x00,
    Medium = 0x01,
    High = 0x02,
    ExtraHigh = 0x03,
    Maximum = 0x04
}

public enum VoiceDetectDuration : byte
{
    FiveSeconds = 0x00,
    TenSeconds = 0x01,
    FifteenSeconds = 0x02
}

public enum TouchHoldAction : byte
{
    VoiceAssistant = 0x01,
    SwitchNoiseControls = 0x02,
    Volume = 0x03,
    Spotify = 0x04
}

public enum BladeLightStyle : byte
{
    Off = 0x00,
    Steady = 0x01,
    Blinking = 0x02,
    Breathing = 0x03
}

public enum ChargingState
{
    Unknown,
    Discharging,
    Charging,
    FullyCharged
}

public enum EarbudPlacement : byte
{
    Disconnected = 0,
    InEar = 1,
    Outside = 2,
    InOpenCase = 3,
    InClosedCase = 4
}

public enum BatterySource
{
    None,
    Advertisement,
    GattBatteryService,
    SamsungProtocol
}

public enum LogCategory
{
    System,
    Bluetooth,
    Tx,
    Rx,
    Battery,
    Error
}

public sealed record BatteryComponent(
    int? Percentage = null,
    ChargingState ChargingState = ChargingState.Unknown,
    EarbudPlacement Placement = EarbudPlacement.Disconnected,
    DateTimeOffset? LastUpdated = null)
{
    public string FormattedPercentage => Percentage.HasValue ? $"{Percentage.Value}%" : "—";
    public double NormalizedLevel => Percentage.HasValue ? Math.Clamp(Percentage.Value / 100.0, 0.0, 1.0) : 0.0;
}

public sealed class BudsBatteryState
{
    public BatteryComponent Left { get; set; } = new();
    public BatteryComponent Right { get; set; } = new();
    public BatteryComponent ChargingCase { get; set; } = new();
    public BatterySource Source { get; set; } = BatterySource.None;
    public bool HasAnyReading => Left.Percentage.HasValue || Right.Percentage.HasValue || ChargingCase.Percentage.HasValue;
}

public sealed class TouchHoldNoiseCycle
{
    public bool Anc { get; set; } = true;
    public bool Ambient { get; set; } = true;
    public bool Adaptive { get; set; }
    public bool Off { get; set; }
}

public sealed class TouchControlsState
{
    public bool TouchEnabled { get; set; } = true;
    public bool SingleTap { get; set; } = true;
    public bool DoubleTap { get; set; } = true;
    public bool TripleTap { get; set; } = true;
    public bool TouchAndHold { get; set; } = true;
    public bool DoubleTapInCalls { get; set; } = true;
    public bool TouchAndHoldInCalls { get; set; } = true;
    public TouchHoldAction LeftHoldAction { get; set; } = TouchHoldAction.SwitchNoiseControls;
    public TouchHoldAction RightHoldAction { get; set; } = TouchHoldAction.SwitchNoiseControls;
    public TouchHoldNoiseCycle LeftNoiseCycle { get; set; } = new();
    public TouchHoldNoiseCycle RightNoiseCycle { get; set; } = new();
    public bool DoubleTapEdgeVolume { get; set; }
    public bool SwipeVolume { get; set; } = true;
    public BladeLightStyle BladeLightStyle { get; set; } = BladeLightStyle.Off;
}

public sealed class BudsControlState
{
    public ListeningMode ListeningMode { get; set; } = ListeningMode.Off;
    public int AncStrength { get; set; } = 3;
    public AmbientVolumeLevel AmbientVolume { get; set; } = AmbientVolumeLevel.Medium;
    public bool ExtraHighAmbient { get; set; }
    public bool AmbientDuringCalls { get; set; }
    public bool AncWithOneEarbud { get; set; }
    public bool VoiceDetectEnabled { get; set; }
    public VoiceDetectDuration VoiceDetectDuration { get; set; } = VoiceDetectDuration.TenSeconds;
    public bool SirenDetectEnabled { get; set; }
    public bool AdaptiveVolumeEnabled { get; set; }
    public bool PauseMediaWhenRemoved { get; set; }
    public EqualizerPreset EqualizerPreset { get; set; } = EqualizerPreset.Normal;
    public int[] CustomEqualizerBands { get; set; } = [0, 0, 0, 0, 0, 0, 0, 0, 0];
    public TouchControlsState TouchControls { get; set; } = new();
    public bool FindIsSearching { get; set; }
    public bool FindLeftMuted { get; set; }
    public bool FindRightMuted { get; set; }
    public bool IsSyncedFromHardware { get; set; }
}

public sealed class BudsDeviceInfo
{
    public string DeviceId { get; set; } = "";
    public string BluetoothAddress { get; set; } = "—";
    public GalaxyBudsModel Model { get; set; } = GalaxyBudsModel.Buds2Pro;
    public string Name { get; set; } = "Galaxy Buds2 Pro";
    public string ModelNumber { get; set; } = "SM-R510";
    public string? FirmwareVersion { get; set; }
    public string? HardwareRevision { get; set; }
    public string? ColorName { get; set; }
    public BluetoothTransportKind Transport { get; set; } = BluetoothTransportKind.None;
    public bool HasControlPipe { get; set; }
    public bool HasReceivedInboundFrame { get; set; }
    public int MaxWriteLength { get; set; } = 512;
    public List<string> DiscoveredServices { get; set; } = [];
}

public sealed record DiscoveredBudsDevice(
    string Id,
    string Name,
    string BluetoothAddress,
    GalaxyBudsModel Model,
    int Rssi,
    BluetoothTransportKind Transport,
    bool IsPaired,
    bool IsSystemConnected,
    bool IsConnectable,
    bool IsConfirmedSamsung,
    string? ColorName = null,
    BudsBatteryState? AdvertisedBattery = null,
    bool IsCaseLidOpen = false)
{
    public string ReadinessLabel => Transport switch
    {
        BluetoothTransportKind.RfcommClassic when IsSystemConnected => "Connected · RFCOMM Ready",
        BluetoothTransportKind.RfcommClassic => "Paired · RFCOMM Ready",
        BluetoothTransportKind.BleGatt when IsConnectable && IsSystemConnected => "Paired · BLE Ready",
        BluetoothTransportKind.BleGatt when IsConnectable => "BLE Ready",
        _ => "Battery Broadcast Only"
    };
}

public sealed record DeviceLogEntry(
    DateTimeOffset Timestamp,
    LogCategory Category,
    string Message,
    string? HexPayload = null)
{
    public string ShortTime => Timestamp.ToLocalTime().ToString("HH:mm:ss");
}

public sealed class NotificationPreferences
{
    public bool Enabled { get; set; } = true;
    public bool OnConnected { get; set; } = true;
    public bool OnDisconnected { get; set; } = true;
    public bool OnLowBattery { get; set; } = true;
    public int LowBatteryThreshold { get; set; } = 15;
    public bool OnChargingStarted { get; set; } = true;
    public bool OnChargingCompleted { get; set; } = true;
}

public sealed class AppSettings
{
    public AppearanceMode Appearance { get; set; } = AppearanceMode.White;
    public bool AutoReconnect { get; set; } = true;
    public NotificationPreferences Notifications { get; set; } = new();
    public string? LastConnectedDeviceId { get; set; }
    public string? LastConnectedDeviceName { get; set; }
    public GalaxyBudsModel LastConnectedModel { get; set; } = GalaxyBudsModel.Buds2Pro;
}
