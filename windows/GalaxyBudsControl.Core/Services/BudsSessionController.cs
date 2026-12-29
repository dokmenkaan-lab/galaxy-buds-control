using System.Text.Json;
using GalaxyBudsControl.Core.Models;
using GalaxyBudsControl.Core.Protocol;

namespace GalaxyBudsControl.Core.Services;

public interface IBluetoothBudsTransport : IDisposable
{
    event Action<ConnectionStatusKind, string?>? ConnectionStateChanged;
    event Action<DiscoveredBudsDevice>? DeviceDiscovered;
    event Action<BudsBatteryState>? BatteryUpdated;
    event Action<BudsDeviceInfo>? DeviceInfoUpdated;
    event Action<int>? RssiUpdated;
    event Action<InboundBudsEvent>? InboundProtocolEvent;
    event Action<DeviceLogEntry>? LogEmitted;

    bool IncludeAllNearbyDevices { get; set; }
    Task StartDiscoveryAsync();
    Task StopDiscoveryAsync();
    Task ConnectAsync(string deviceId);
    Task DisconnectAsync();
    Task RefreshTelemetryAsync();
    Task SendFrameAsync(byte[] frame, string description);
}

public interface ISettingsStore
{
    AppSettings Load();
    void Save(AppSettings settings);
}

public sealed class JsonSettingsStore : ISettingsStore
{
    private readonly string _path;
    private static readonly JsonSerializerOptions JsonOptions = new() { WriteIndented = true };

    public JsonSettingsStore(string? customPath = null)
    {
        if (!string.IsNullOrWhiteSpace(customPath))
        {
            _path = customPath;
        }
        else
        {
            var appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
            var dir = Path.Combine(appData, "GalaxyBudsControl");
            Directory.CreateDirectory(dir);
            _path = Path.Combine(dir, "settings.json");
        }
    }

    public AppSettings Load()
    {
        try
        {
            if (File.Exists(_path))
            {
                var json = File.ReadAllText(_path);
                return JsonSerializer.Deserialize<AppSettings>(json) ?? new AppSettings();
            }
        }
        catch { }
        return new AppSettings();
    }

    public void Save(AppSettings settings)
    {
        try
        {
            var dir = Path.GetDirectoryName(_path);
            if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
            File.WriteAllText(_path, JsonSerializer.Serialize(settings, JsonOptions));
        }
        catch { }
    }
}

public interface IDesktopNotificationService
{
    void Notify(string title, string message);
}

/// <summary>Platform-independent MVVM session controller managing Bluetooth state, controls, and notifications.</summary>
public sealed class BudsSessionController : IDisposable
{
    private readonly IBluetoothBudsTransport _transport;
    private readonly ISettingsStore _settingsStore;
    private readonly IDesktopNotificationService? _notifier;
    private readonly HashSet<string> _notifiedLowBattery = [];
    private bool _wasConnected;

    public AppSettings Settings { get; }
    public ConnectionStatusKind ConnectionStatus { get; private set; } = ConnectionStatusKind.Idle;
    public string? LastErrorMessage { get; private set; }
    public BudsBatteryState Battery { get; private set; } = new();
    public BudsControlState Controls { get; } = new();
    public BudsDeviceInfo DeviceInfo { get; private set; } = new();
    public int? CurrentRssi { get; private set; }
    public List<DiscoveredBudsDevice> DiscoveredDevices { get; } = [];
    public List<DeviceLogEntry> Logs { get; } = [];
    public string? SelectedDeviceId { get; set; }
    public bool ShowAllNearbyDevices { get; private set; }

    public bool IsConnected => ConnectionStatus == ConnectionStatusKind.Connected;
    public bool CanSendCommands => IsConnected && DeviceInfo.HasControlPipe;

    public GalaxyBudsModel ActiveModel =>
        IsConnected ? DeviceInfo.Model
        : ActiveCandidate is { IsConfirmedSamsung: true } c ? c.Model
        : Settings.LastConnectedModel;

    public BudsModelCapabilities Capabilities => ActiveModel.GetCapabilities();

    public string DisplayDeviceName =>
        IsConnected ? DeviceInfo.Name
        : ActiveCandidate?.Name ?? Settings.LastConnectedDeviceName ?? ActiveModel.GetDisplayName();

    public IReadOnlyList<DiscoveredBudsDevice> VisibleDevices
    {
        get
        {
            var samsung = DiscoveredDevices.Where(d => d.IsConfirmedSamsung).ToList();
            bool hasConnectableSamsung = samsung.Any(d => d.IsConnectable);
            return (ShowAllNearbyDevices || !hasConnectableSamsung) ? DiscoveredDevices : samsung;
        }
    }

    public DiscoveredBudsDevice? ActiveCandidate
    {
        get
        {
            var pool = VisibleDevices;
            if (!string.IsNullOrEmpty(SelectedDeviceId))
            {
                var selected = pool.FirstOrDefault(d => d.Id == SelectedDeviceId);
                if (selected is not null) return selected;
            }
            return pool.FirstOrDefault();
        }
    }

    public event Action? StateChanged;
    public event Action? BudsDiscoveredPromptRequested;

    public BudsSessionController(
        IBluetoothBudsTransport transport,
        ISettingsStore settingsStore,
        IDesktopNotificationService? notifier = null)
    {
        _transport = transport;
        _settingsStore = settingsStore;
        _notifier = notifier;
        Settings = settingsStore.Load();

        DeviceInfo.Model = Settings.LastConnectedModel;
        DeviceInfo.ModelNumber = Settings.LastConnectedModel.GetModelNumber();
        DeviceInfo.Name = Settings.LastConnectedDeviceName ?? Settings.LastConnectedModel.GetDisplayName();

        _transport.ConnectionStateChanged += OnConnectionStateChanged;
        _transport.DeviceDiscovered += OnDeviceDiscovered;
        _transport.BatteryUpdated += OnBatteryUpdated;
        _transport.DeviceInfoUpdated += OnDeviceInfoUpdated;
        _transport.RssiUpdated += OnRssiUpdated;
        _transport.InboundProtocolEvent += OnInboundProtocolEvent;
        _transport.LogEmitted += OnLogEmitted;
    }

    public async Task StartAsync()
    {
        await _transport.StartDiscoveryAsync();
        if (Settings.AutoReconnect && !string.IsNullOrWhiteSpace(Settings.LastConnectedDeviceId))
        {
            var remembered = DiscoveredDevices.FirstOrDefault(d => d.Id == Settings.LastConnectedDeviceId && d.IsConnectable);
            if (remembered is not null)
            {
                await ConnectAsync(remembered.Id);
            }
        }
    }

    public Task StartScanningAsync()
    {
        LastErrorMessage = null;
        StateChanged?.Invoke();
        return _transport.StartDiscoveryAsync();
    }

    public Task ConnectAsync(string deviceId)
    {
        SelectedDeviceId = deviceId;
        LastErrorMessage = null;
        StateChanged?.Invoke();
        return _transport.ConnectAsync(deviceId);
    }

    public Task ConnectCandidateAsync()
    {
        if (ActiveCandidate is { IsConnectable: true } c) return ConnectAsync(c.Id);
        if (!string.IsNullOrWhiteSpace(Settings.LastConnectedDeviceId)) return ConnectAsync(Settings.LastConnectedDeviceId);
        return StartScanningAsync();
    }

    public async Task DisconnectAsync()
    {
        if (Controls.FindIsSearching) await StopFindMyEarbudsAsync();
        await _transport.DisconnectAsync();
    }

    public Task RefreshTelemetryAsync() => _transport.RefreshTelemetryAsync();

    public void SetShowAllNearbyDevices(bool enabled)
    {
        ShowAllNearbyDevices = enabled;
        _transport.IncludeAllNearbyDevices = true;
        StateChanged?.Invoke();
    }

    public void SelectModelOverride(GalaxyBudsModel model)
    {
        DeviceInfo.Model = model;
        DeviceInfo.ModelNumber = model.GetModelNumber();
        if (!IsConnected) DeviceInfo.Name = model.GetDisplayName();
        Settings.LastConnectedModel = model;
        _settingsStore.Save(Settings);
        ClampControlsForActiveModel();
        AddLog(LogCategory.System, $"Selected model profile: {model.GetDisplayName()} ({model.GetModelNumber()})");
        StateChanged?.Invoke();
    }

    public void SetAppearance(AppearanceMode mode)
    {
        Settings.Appearance = mode;
        _settingsStore.Save(Settings);
        StateChanged?.Invoke();
    }

    public void SaveSettings()
    {
        _settingsStore.Save(Settings);
        StateChanged?.Invoke();
    }

    public void ClearLogs()
    {
        Logs.Clear();
        StateChanged?.Invoke();
    }

    public string BuildDiagnosticReport()
    {
        var lines = new List<string>
        {
            "Galaxy Buds Control (Windows) — Diagnostic Log",
            $"Device: {DisplayDeviceName} ({DeviceInfo.ModelNumber})",
            $"State: {ConnectionStatus} | Transport: {DeviceInfo.Transport} | Firmware: {DeviceInfo.FirmwareVersion ?? "Unavailable"}",
            $"Battery: L={Battery.Left.FormattedPercentage} R={Battery.Right.FormattedPercentage} Case={Battery.ChargingCase.FormattedPercentage}",
            $"Services: {string.Join(", ", DeviceInfo.DiscoveredServices)}",
            "----------------------------------------"
        };
        foreach (var entry in Logs.Take(200))
        {
            var hex = string.IsNullOrEmpty(entry.HexPayload) ? "" : $" [{entry.HexPayload}]";
            lines.Add($"[{entry.ShortTime}] [{entry.Category}] {entry.Message}{hex}");
        }
        return string.Join(Environment.NewLine, lines);
    }

    // MARK: - Hardware Controls

    public async Task SetListeningModeAsync(ListeningMode mode)
    {
        var effective = (mode == ListeningMode.Adaptive && !Capabilities.SupportsAdaptiveMode) ? ListeningMode.Anc : mode;
        Controls.ListeningMode = effective;
        await SendAsync(BudsCommandBuilder.SetListeningMode(effective), $"Listening Mode -> {effective}");
    }

    public async Task SetAncStrengthAsync(int level)
    {
        if (!Capabilities.SupportsAncStrength) return;
        int clamped = Math.Clamp(level, 0, Math.Max(Capabilities.AncStrengthSteps - 1, 1));
        Controls.AncStrength = clamped;
        await SendAsync(BudsCommandBuilder.SetAncStrength(clamped, ActiveModel), $"ANC Strength -> {clamped + 1}");
    }

    public async Task SetAmbientVolumeAsync(AmbientVolumeLevel level)
    {
        var clamped = (AmbientVolumeLevel)Math.Min((int)level, Capabilities.MaxAmbientStep);
        Controls.AmbientVolume = clamped;
        await SendAsync(BudsCommandBuilder.SetAmbientVolume(clamped, ActiveModel), $"Ambient Volume -> {clamped}");
    }

    public async Task SetExtraHighAmbientAsync(bool enabled)
    {
        Controls.ExtraHighAmbient = enabled;
        await SendAsync(BudsCommandBuilder.SetExtraHighAmbient(enabled), $"Extra High Ambient -> {(enabled ? "On" : "Off")}");
    }

    public async Task SetAmbientDuringCallsAsync(bool enabled)
    {
        Controls.AmbientDuringCalls = enabled;
        await SendAsync(BudsCommandBuilder.SetAmbientDuringCalls(enabled), $"Ambient During Calls -> {(enabled ? "On" : "Off")}");
    }

    public async Task SetAncWithOneEarbudAsync(bool enabled)
    {
        Controls.AncWithOneEarbud = enabled;
        await SendAsync(BudsCommandBuilder.SetAncWithOneEarbud(enabled, ActiveModel), $"ANC With One Earbud -> {(enabled ? "On" : "Off")}");
    }

    public async Task SetVoiceDetectAsync(bool enabled)
    {
        Controls.VoiceDetectEnabled = enabled;
        await SendAsync(BudsCommandBuilder.SetVoiceDetect(enabled), $"Voice Detect -> {(enabled ? "On" : "Off")}");
    }

    public async Task SetVoiceDetectDurationAsync(VoiceDetectDuration duration)
    {
        Controls.VoiceDetectDuration = duration;
        await SendAsync(BudsCommandBuilder.SetVoiceDetectDuration(duration), $"Voice Detect Duration -> {duration}");
    }

    public async Task SetSirenDetectAsync(bool enabled)
    {
        if (!Capabilities.SupportsSirenDetect) return;
        Controls.SirenDetectEnabled = enabled;
        await SendAsync(BudsCommandBuilder.SetSirenDetect(enabled), $"Siren Detect -> {(enabled ? "On" : "Off")}");
    }

    public async Task SetAdaptiveVolumeAsync(bool enabled)
    {
        if (!Capabilities.SupportsAdaptiveVolume) return;
        Controls.AdaptiveVolumeEnabled = enabled;
        await SendAsync(BudsCommandBuilder.SetAdaptiveVolume(enabled), $"Adaptive Volume -> {(enabled ? "On" : "Off")}");
    }

    public async Task SetPauseMediaWhenRemovedAsync(bool enabled)
    {
        if (!Capabilities.SupportsPauseMediaWhenRemoved) return;
        Controls.PauseMediaWhenRemoved = enabled;
        await SendAsync(BudsCommandBuilder.SetPauseMediaWhenRemoved(enabled), $"Pause When Removed -> {(enabled ? "On" : "Off")}");
    }

    public async Task SetEqualizerAsync(EqualizerPreset preset)
    {
        Controls.EqualizerPreset = preset;
        await SendAsync(BudsCommandBuilder.SetEqualizer(preset), $"Equalizer -> {preset}");
        if (preset == EqualizerPreset.Custom && Capabilities.SupportsCustomEqualizer)
        {
            await SendAsync(BudsCommandBuilder.SetCustomEqualizer(Controls.CustomEqualizerBands), "Send 9-Band Custom EQ");
        }
    }

    public async Task SetCustomEqualizerBandAsync(int bandIndex, int value)
    {
        if (bandIndex < 0 || bandIndex >= 9 || !Capabilities.SupportsCustomEqualizer) return;
        Controls.CustomEqualizerBands[bandIndex] = Math.Clamp(value, -10, 10);
        Controls.EqualizerPreset = EqualizerPreset.Custom;
        await SendAsync(BudsCommandBuilder.SetEqualizer(EqualizerPreset.Custom), "Equalizer -> Custom");
        await SendAsync(BudsCommandBuilder.SetCustomEqualizer(Controls.CustomEqualizerBands), $"Custom EQ Band {bandIndex + 1} -> {Controls.CustomEqualizerBands[bandIndex]} dB");
    }

    public async Task ApplyTouchControlsAsync()
    {
        await SendAsync(BudsCommandBuilder.SetTouchControls(Controls.TouchControls, ActiveModel), "Update Touch Controls");
    }

    public async Task SetTouchHoldActionsAsync(TouchHoldAction left, TouchHoldAction right)
    {
        Controls.TouchControls.LeftHoldAction = left;
        Controls.TouchControls.RightHoldAction = right;
        await SendAsync(BudsCommandBuilder.SetTouchHoldActions(left, right), $"Hold Actions -> L:{left}, R:{right}");
    }

    public async Task SetDoubleTapEdgeVolumeAsync(bool enabled)
    {
        Controls.TouchControls.DoubleTapEdgeVolume = enabled;
        await SendAsync(BudsCommandBuilder.SetDoubleTapEdgeVolume(enabled), $"Double-Tap Edge Volume -> {(enabled ? "On" : "Off")}");
    }

    public async Task StartFindMyEarbudsAsync()
    {
        Controls.FindIsSearching = true;
        Controls.FindLeftMuted = false;
        Controls.FindRightMuted = false;
        await SendAsync(BudsCommandBuilder.StartFindMyEarbuds(), "Find My Earbuds -> Start");
    }

    public async Task StopFindMyEarbudsAsync()
    {
        Controls.FindIsSearching = false;
        Controls.FindLeftMuted = false;
        Controls.FindRightMuted = false;
        await SendAsync(BudsCommandBuilder.StopFindMyEarbuds(), "Find My Earbuds -> Stop");
    }

    public async Task ToggleFindMuteAsync(bool left)
    {
        if (left) Controls.FindLeftMuted = !Controls.FindLeftMuted;
        else Controls.FindRightMuted = !Controls.FindRightMuted;
        await SendAsync(
            BudsCommandBuilder.SetFindMyEarbudsMute(Controls.FindLeftMuted, Controls.FindRightMuted),
            $"Find Mute -> L:{Controls.FindLeftMuted}, R:{Controls.FindRightMuted}");
    }

    public async Task PerformFactoryResetAsync()
    {
        await SendAsync(BudsCommandBuilder.FactoryReset(), "Factory Reset (0x50)");
    }

    private async Task SendAsync(byte[] frame, string description)
    {
        StateChanged?.Invoke();
        if (!CanSendCommands) return;
        try
        {
            await _transport.SendFrameAsync(frame, description);
        }
        catch (Exception ex)
        {
            LastErrorMessage = ex.Message;
            AddLog(LogCategory.Error, $"Command failed: {ex.Message}");
            StateChanged?.Invoke();
        }
    }

    // MARK: - Transport Event Handlers

    private void OnConnectionStateChanged(ConnectionStatusKind newState, string? error)
    {
        var previous = ConnectionStatus;
        ConnectionStatus = newState;
        if (newState == ConnectionStatusKind.Failed && !string.IsNullOrWhiteSpace(error))
        {
            LastErrorMessage = error;
        }
        else if (newState == ConnectionStatusKind.Connected)
        {
            LastErrorMessage = null;
        }

        if (newState == ConnectionStatusKind.Connected && previous != ConnectionStatusKind.Connected)
        {
            _wasConnected = true;
            Settings.LastConnectedModel = DeviceInfo.Model;
            if (!string.IsNullOrWhiteSpace(DeviceInfo.DeviceId))
            {
                Settings.LastConnectedDeviceId = DeviceInfo.DeviceId;
                Settings.LastConnectedDeviceName = DeviceInfo.Name;
            }
            _settingsStore.Save(Settings);
            NotifyIfEnabled(Settings.Notifications.OnConnected, DeviceInfo.Name, "Connected to Galaxy Buds Control.");
        }
        else if (previous == ConnectionStatusKind.Connected && newState != ConnectionStatusKind.Connected)
        {
            Controls.FindIsSearching = false;
            CurrentRssi = null;
            _notifiedLowBattery.Clear();
            NotifyIfEnabled(Settings.Notifications.OnDisconnected, DeviceInfo.Name, "Earbuds disconnected.");
        }

        StateChanged?.Invoke();
    }

    private void OnDeviceDiscovered(DiscoveredBudsDevice device)
    {
        if (device.IsConnectable && device.IsConfirmedSamsung)
        {
            DiscoveredDevices.RemoveAll(d => !d.IsConnectable);
        }

        int existingIdx = DiscoveredDevices.FindIndex(d => d.Id == device.Id);
        bool isNewSamsung = existingIdx < 0 && device.IsConfirmedSamsung;
        if (existingIdx >= 0) DiscoveredDevices[existingIdx] = device;
        else DiscoveredDevices.Add(device);

        DiscoveredDevices.Sort((a, b) =>
        {
            int cmp = b.IsConfirmedSamsung.CompareTo(a.IsConfirmedSamsung);
            if (cmp != 0) return cmp;
            cmp = (b.Transport == BluetoothTransportKind.RfcommClassic).CompareTo(a.Transport == BluetoothTransportKind.RfcommClassic);
            if (cmp != 0) return cmp;
            cmp = b.IsConnectable.CompareTo(a.IsConnectable);
            if (cmp != 0) return cmp;
            cmp = b.IsSystemConnected.CompareTo(a.IsSystemConnected);
            if (cmp != 0) return cmp;
            return b.Rssi.CompareTo(a.Rssi);
        });

        var pool = VisibleDevices;
        var current = pool.FirstOrDefault(d => d.Id == SelectedDeviceId);
        if (current is null || (!current.IsConnectable && pool.FirstOrDefault()?.IsConnectable == true))
        {
            SelectedDeviceId = pool.FirstOrDefault()?.Id;
        }

        if (!IsConnected && device.AdvertisedBattery is { HasAnyReading: true } advBat && device.Id == ActiveCandidate?.Id)
        {
            OnBatteryUpdated(advBat);
        }

        if (!IsConnected && isNewSamsung && !_wasConnected)
        {
            BudsDiscoveredPromptRequested?.Invoke();
        }

        StateChanged?.Invoke();
    }

    private void OnBatteryUpdated(BudsBatteryState newBattery)
    {
        var old = Battery;
        Battery = newBattery;

        EvaluateBatteryNotifications("Left Earbud", old.Left, newBattery.Left);
        EvaluateBatteryNotifications("Right Earbud", old.Right, newBattery.Right);
        EvaluateBatteryNotifications("Charging Case", old.ChargingCase, newBattery.ChargingCase);

        StateChanged?.Invoke();
    }

    private void EvaluateBatteryNotifications(string label, BatteryComponent oldComp, BatteryComponent newComp)
    {
        var prefs = Settings.Notifications;
        if (newComp.Percentage is { } pct)
        {
            if (pct <= prefs.LowBatteryThreshold && newComp.ChargingState != ChargingState.Charging)
            {
                if (_notifiedLowBattery.Add(label))
                {
                    NotifyIfEnabled(prefs.OnLowBattery, $"Low Battery ({label})", $"{label} is at {pct}%.");
                }
            }
            else if (pct > prefs.LowBatteryThreshold + 5 || newComp.ChargingState == ChargingState.Charging)
            {
                _notifiedLowBattery.Remove(label);
            }
        }

        if (oldComp.ChargingState != ChargingState.Charging && newComp.ChargingState == ChargingState.Charging)
        {
            NotifyIfEnabled(prefs.OnChargingStarted, $"{label} Charging", $"{label} started charging ({newComp.FormattedPercentage}).");
        }
        if (oldComp.ChargingState == ChargingState.Charging && (newComp.ChargingState == ChargingState.FullyCharged || newComp.Percentage == 100))
        {
            NotifyIfEnabled(prefs.OnChargingCompleted, $"{label} Charged", $"{label} reached 100%.");
        }
    }

    private void OnDeviceInfoUpdated(BudsDeviceInfo info)
    {
        DeviceInfo = info;
        ClampControlsForActiveModel();
        StateChanged?.Invoke();
    }

    private void OnRssiUpdated(int rssi)
    {
        CurrentRssi = rssi;
        StateChanged?.Invoke();
    }

    private void OnInboundProtocolEvent(InboundBudsEvent evt)
    {
        switch (evt)
        {
            case ExtendedStatusEvent ext:
                if (ext.ListeningMode is { } mode) Controls.ListeningMode = mode;
                if (ext.EqualizerPreset is { } eq) Controls.EqualizerPreset = eq;
                if (ext.AmbientVolume is { } av) Controls.AmbientVolume = av;
                if (ext.ExtraHighAmbient is { } eh) Controls.ExtraHighAmbient = eh;
                if (ext.AmbientDuringCalls is { } ac) Controls.AmbientDuringCalls = ac;
                if (ext.AncWithOneEarbud is { } ao) Controls.AncWithOneEarbud = ao;
                if (ext.VoiceDetectEnabled is { } vd) Controls.VoiceDetectEnabled = vd;
                if (ext.VoiceDetectDuration is { } vdd) Controls.VoiceDetectDuration = vdd;
                if (ext.TouchControls is { } tc) Controls.TouchControls = tc;
                Controls.IsSyncedFromHardware = true;
                break;
            case NoiseControlChangedEvent nc:
                Controls.ListeningMode = nc.Mode;
                Controls.IsSyncedFromHardware = true;
                break;
            case AmbientVolumeChangedEvent avc:
                Controls.AmbientVolume = avc.Level;
                Controls.IsSyncedFromHardware = true;
                break;
            case TouchLockChangedEvent tl:
                Controls.TouchControls.TouchEnabled = !tl.IsLocked;
                Controls.IsSyncedFromHardware = true;
                break;
            case FindMuteChangedEvent fm:
                Controls.FindLeftMuted = fm.LeftMuted;
                Controls.FindRightMuted = fm.RightMuted;
                break;
        }
        StateChanged?.Invoke();
    }

    private void OnLogEmitted(DeviceLogEntry entry)
    {
        Logs.Insert(0, entry);
        if (Logs.Count > 400) Logs.RemoveRange(400, Logs.Count - 400);
        StateChanged?.Invoke();
    }

    private void AddLog(LogCategory category, string message) =>
        OnLogEmitted(new DeviceLogEntry(DateTimeOffset.Now, category, message));

    private void ClampControlsForActiveModel()
    {
        if (Controls.ListeningMode == ListeningMode.Adaptive && !Capabilities.SupportsAdaptiveMode)
            Controls.ListeningMode = ListeningMode.Anc;
        if ((int)Controls.AmbientVolume > Capabilities.MaxAmbientStep)
            Controls.AmbientVolume = (AmbientVolumeLevel)Capabilities.MaxAmbientStep;
        if (Controls.EqualizerPreset == EqualizerPreset.Custom && !Capabilities.SupportsCustomEqualizer)
            Controls.EqualizerPreset = EqualizerPreset.Normal;
    }

    private void NotifyIfEnabled(bool flag, string title, string message)
    {
        if (Settings.Notifications.Enabled && flag)
        {
            _notifier?.Notify(title, message);
        }
    }

    public void Dispose() => _transport.Dispose();
}
