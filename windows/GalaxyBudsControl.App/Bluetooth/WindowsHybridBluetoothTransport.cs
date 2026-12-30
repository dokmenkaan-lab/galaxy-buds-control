using System.IO;
using System.Text;
using GalaxyBudsControl.Core.Models;
using GalaxyBudsControl.Core.Protocol;
using GalaxyBudsControl.Core.Services;
using Windows.Devices.Bluetooth;
using Windows.Devices.Bluetooth.Advertisement;
using Windows.Devices.Bluetooth.GenericAttributeProfile;
using Windows.Devices.Bluetooth.Rfcomm;
using Windows.Devices.Enumeration;
using Windows.Networking.Sockets;
using Windows.Storage.Streams;

namespace GalaxyBudsControl.App.Bluetooth;

/// <summary>
/// Native Windows 10/11 WinRT dual-transport Bluetooth engine:
/// 1. Primary: Bluetooth Classic RFCOMM/SPP (2E73A4AD / 00001101) — full bidirectional
///    live telemetry &amp; controls for all 10 Samsung Galaxy Buds models.
/// 2. Fallback: Bluetooth LE GATT (A7A473E9 + 180F Battery + 180A DIS) plus continuous
///    0x0075 Easy Setup advertisement watcher for instant battery &amp; lid-open detection.
/// </summary>
public sealed class WindowsHybridBluetoothTransport : IBluetoothBudsTransport
{
    public event Action<ConnectionStatusKind, string?>? ConnectionStateChanged;
    public event Action<DiscoveredBudsDevice>? DeviceDiscovered;
    public event Action<BudsBatteryState>? BatteryUpdated;
    public event Action<BudsDeviceInfo>? DeviceInfoUpdated;
    public event Action<int>? RssiUpdated;
    public event Action<InboundBudsEvent>? InboundProtocolEvent;
    public event Action<DeviceLogEntry>? LogEmitted;

    public bool IncludeAllNearbyDevices { get; set; } = true;

    private readonly Dictionary<string, DiscoveredBudsDevice> _knownDevices = new(StringComparer.OrdinalIgnoreCase);
    private readonly SemaphoreSlim _writeLock = new(1, 1);
    private readonly SamsungFrameStreamAssembler _assembler = new();

    private BluetoothLEAdvertisementWatcher? _bleWatcher;
    private BluetoothDevice? _classicDevice;
    private RfcommDeviceService? _rfcommService;
    private StreamSocket? _rfcommSocket;
    private DataWriter? _rfcommWriter;
    private CancellationTokenSource? _rfcommReadCts;

    private BluetoothLEDevice? _bleDevice;
    private GattDeviceService? _bleControlService;
    private GattCharacteristic? _bleWriteChar;
    private bool _bleFallbackNoRsp;
    private readonly List<GattDeviceService> _ownedGattServices = [];
    private readonly List<(GattCharacteristic Char, int Slot)> _gattBatteryChars = [];

    private BudsBatteryState _battery = new();
    private BudsDeviceInfo _deviceInfo = new();
    private BudsBatteryState? _latestBroadcastBattery;
    private GalaxyBudsModel? _latestBroadcastModel;
    private string? _latestBroadcastColor;
    private ConnectionStatusKind _status = ConnectionStatusKind.Idle;
    private bool _disposed;

    public async Task StartDiscoveryAsync()
    {
        EmitLog(LogCategory.Bluetooth, "Scanning paired Windows Bluetooth Classic (RFCOMM) & BLE devices…");
        SetStatus(ConnectionStatusKind.Scanning);

        try
        {
            var adapter = await BluetoothAdapter.GetDefaultAsync();
            if (adapter is null)
            {
                SetStatus(ConnectionStatusKind.BluetoothOff, "No Bluetooth adapter detected on this PC.");
                EmitLog(LogCategory.Error, "No Bluetooth adapter available.");
                return;
            }
        }
        catch (Exception ex)
        {
            EmitLog(LogCategory.Error, $"Bluetooth adapter query error: {ex.Message}");
        }

        await EnumeratePairedClassicDevicesAsync();
        await EnumeratePairedBleDevicesAsync();
        StartBleAdvertisementWatcher();

        if (_status == ConnectionStatusKind.Scanning && _knownDevices.Count > 0)
        {
            SetStatus(ConnectionStatusKind.Discovered);
        }
    }

    public Task StopDiscoveryAsync()
    {
        StopBleAdvertisementWatcher();
        if (_status == ConnectionStatusKind.Scanning)
        {
            SetStatus(_knownDevices.Count > 0 ? ConnectionStatusKind.Discovered : ConnectionStatusKind.Idle);
        }
        return Task.CompletedTask;
    }

    public async Task ConnectAsync(string deviceId)
    {
        await DisconnectInternalAsync(notifyIdle: false);

        if (!_knownDevices.TryGetValue(deviceId, out var entry))
        {
            await EnumeratePairedClassicDevicesAsync();
            await EnumeratePairedBleDevicesAsync();
            _knownDevices.TryGetValue(deviceId, out entry);
        }

        if (entry is null)
        {
            SetStatus(ConnectionStatusKind.Failed, "Selected earbuds could not be found in Windows Bluetooth devices.");
            return;
        }

        if (!entry.IsConnectable)
        {
            var fallback = _knownDevices.Values
                .Where(d => d.IsConnectable && d.IsConfirmedSamsung)
                .OrderByDescending(d => d.Transport == BluetoothTransportKind.RfcommClassic)
                .ThenByDescending(d => d.IsSystemConnected)
                .FirstOrDefault();

            if (fallback is not null)
            {
                EmitLog(LogCategory.Bluetooth, $"Redirecting broadcast preview to paired device {fallback.Name}");
                entry = fallback;
            }
            else
            {
                SetStatus(ConnectionStatusKind.Failed, "Battery broadcast detected. Pair your Galaxy Buds in Windows Settings → Bluetooth & devices first.");
                return;
            }
        }

        _assembler.Reset();
        _battery = entry.AdvertisedBattery ?? _latestBroadcastBattery ?? new BudsBatteryState();
        _deviceInfo = new BudsDeviceInfo
        {
            DeviceId = entry.Id,
            BluetoothAddress = entry.BluetoothAddress,
            Model = entry.Model,
            ModelNumber = entry.Model.GetModelNumber(),
            Name = entry.Name,
            ColorName = entry.ColorName ?? _latestBroadcastColor,
            Transport = entry.Transport
        };
        DeviceInfoUpdated?.Invoke(_deviceInfo);
        if (_battery.HasAnyReading) BatteryUpdated?.Invoke(_battery);

        if (entry.Transport == BluetoothTransportKind.RfcommClassic)
        {
            await ConnectRfcommAsync(entry);
        }
        else
        {
            await ConnectBleGattAsync(entry);
        }
    }

    public Task DisconnectAsync() => DisconnectInternalAsync(notifyIdle: true);

    public async Task RefreshTelemetryAsync()
    {
        if (_status != ConnectionStatusKind.Connected) return;

        if (_rfcommSocket is not null)
        {
            try
            {
                await SendFrameAsync(BudsCommandBuilder.RequestVersionInfo(), "Request Firmware Version (0x63)");
            }
            catch { }
        }
        else if (_bleDevice is not null)
        {
            foreach (var (ch, slot) in _gattBatteryChars)
            {
                try
                {
                    var res = await ch.ReadValueAsync(BluetoothCacheMode.Uncached);
                    if (res.Status == GattCommunicationStatus.Success)
                    {
                        var bytes = ReadBuffer(res.Value);
                        if (bytes.Length > 0 && bytes[0] <= 100) ApplyGattBattery(slot, bytes[0]);
                    }
                }
                catch { }
            }
        }
    }

    public async Task SendFrameAsync(byte[] frame, string description)
    {
        if (_status != ConnectionStatusKind.Connected)
            throw new InvalidOperationException("Earbuds are not connected.");

        await _writeLock.WaitAsync();
        try
        {
            if (_rfcommWriter is not null && _rfcommSocket is not null)
            {
                // Persistent DataWriter + StoreAsync() only (never FlushAsync on WinRT Bluetooth StreamSocket!).
                _rfcommWriter.WriteBytes(frame);
                await _rfcommWriter.StoreAsync();
                EmitLog(LogCategory.Tx, $"{description} (RFCOMM)", SamsungPacketCodec.ToHex(frame));
                return;
            }

            if (_bleWriteChar is not null)
            {
                bool canWithRsp = _bleWriteChar.CharacteristicProperties.HasFlag(GattCharacteristicProperties.Write);
                bool canNoRsp = _bleWriteChar.CharacteristicProperties.HasFlag(GattCharacteristicProperties.WriteWithoutResponse);
                var option = (!_bleFallbackNoRsp && canWithRsp)
                    ? GattWriteOption.WriteWithResponse
                    : (canNoRsp ? GattWriteOption.WriteWithoutResponse : GattWriteOption.WriteWithResponse);

                var result = await _bleWriteChar.WriteValueAsync(ToBuffer(frame), option);
                if (result != GattCommunicationStatus.Success && option == GattWriteOption.WriteWithResponse && canNoRsp)
                {
                    EmitLog(LogCategory.Bluetooth, $"BLE WriteWithResponse returned {result}; switching to WriteWithoutResponse…");
                    _bleFallbackNoRsp = true;
                    result = await _bleWriteChar.WriteValueAsync(ToBuffer(frame), GattWriteOption.WriteWithoutResponse);
                    option = GattWriteOption.WriteWithoutResponse;
                }
                if (result != GattCommunicationStatus.Success)
                {
                    throw new IOException($"BLE GATT write failed ({result}).");
                }
                EmitLog(LogCategory.Tx, $"{description} (BLE {(option == GattWriteOption.WriteWithoutResponse ? "noRsp" : "withRsp")})", SamsungPacketCodec.ToHex(frame));
                return;
            }

            throw new InvalidOperationException("Samsung control pipe is unavailable on this connection.");
        }
        finally
        {
            _writeLock.Release();
        }
    }

    // MARK: - Paired Classic & BLE Enumeration

    private async Task EnumeratePairedClassicDevicesAsync()
    {
        try
        {
            var selector = BluetoothDevice.GetDeviceSelectorFromPairingState(true);
            var infos = await DeviceInformation.FindAllAsync(selector);
            foreach (var info in infos)
            {
                try
                {
                    using var bt = await BluetoothDevice.FromIdAsync(info.Id);
                    if (bt is null) continue;
                    string name = bt.Name?.Trim() ?? info.Name?.Trim() ?? "";
                    bool looksLikeBuds = GalaxyBudsModelCatalog.LooksLikeBuds(name);
                    if (!looksLikeBuds && (!IncludeAllNearbyDevices || string.IsNullOrEmpty(name))) continue;

                    var model = GalaxyBudsModelCatalog.IdentifyByName(name) ?? _latestBroadcastModel ?? GalaxyBudsModel.Buds2Pro;
                    bool isSysConnected = bt.ConnectionStatus == BluetoothConnectionStatus.Connected;
                    string mac = FormatBluetoothAddress(bt.BluetoothAddress);

                    var entry = new DiscoveredBudsDevice(
                        Id: info.Id,
                        Name: string.IsNullOrEmpty(name) ? model.GetDisplayName() : name,
                        BluetoothAddress: mac,
                        Model: model,
                        Rssi: isSysConnected ? -45 : -68,
                        Transport: BluetoothTransportKind.RfcommClassic,
                        IsPaired: true,
                        IsSystemConnected: isSysConnected,
                        IsConnectable: true,
                        IsConfirmedSamsung: looksLikeBuds,
                        ColorName: looksLikeBuds ? _latestBroadcastColor : null,
                        AdvertisedBattery: looksLikeBuds ? _latestBroadcastBattery : null,
                        IsCaseLidOpen: isSysConnected);

                    _knownDevices[entry.Id] = entry;
                    DeviceDiscovered?.Invoke(entry);
                }
                catch { }
            }
        }
        catch (Exception ex)
        {
            EmitLog(LogCategory.Error, $"Classic Bluetooth enumeration error: {ex.Message}");
        }
    }

    private async Task EnumeratePairedBleDevicesAsync()
    {
        try
        {
            var selector = BluetoothLEDevice.GetDeviceSelectorFromPairingState(true);
            var infos = await DeviceInformation.FindAllAsync(selector);
            foreach (var info in infos)
            {
                try
                {
                    using var ble = await BluetoothLEDevice.FromIdAsync(info.Id);
                    if (ble is null) continue;
                    string name = ble.Name?.Trim() ?? info.Name?.Trim() ?? "";
                    bool looksLikeBuds = GalaxyBudsModelCatalog.LooksLikeBuds(name);
                    if (!looksLikeBuds) continue;

                    string mac = FormatBluetoothAddress(ble.BluetoothAddress);
                    // Avoid duplicating a paired Classic RFCOMM entry for the exact same MAC address.
                    if (_knownDevices.Values.Any(d => d.Transport == BluetoothTransportKind.RfcommClassic &&
                        string.Equals(d.BluetoothAddress, mac, StringComparison.OrdinalIgnoreCase)))
                    {
                        continue;
                    }

                    var model = GalaxyBudsModelCatalog.IdentifyByName(name) ?? _latestBroadcastModel ?? GalaxyBudsModel.Buds2Pro;
                    bool isSysConnected = ble.ConnectionStatus == BluetoothConnectionStatus.Connected;
                    var entry = new DiscoveredBudsDevice(
                        Id: info.Id,
                        Name: string.IsNullOrEmpty(name) ? model.GetDisplayName() : name,
                        BluetoothAddress: mac,
                        Model: model,
                        Rssi: isSysConnected ? -48 : -70,
                        Transport: BluetoothTransportKind.BleGatt,
                        IsPaired: true,
                        IsSystemConnected: isSysConnected,
                        IsConnectable: true,
                        IsConfirmedSamsung: true,
                        ColorName: _latestBroadcastColor,
                        AdvertisedBattery: _latestBroadcastBattery,
                        IsCaseLidOpen: isSysConnected);

                    _knownDevices[entry.Id] = entry;
                    DeviceDiscovered?.Invoke(entry);
                }
                catch { }
            }
        }
        catch (Exception ex)
        {
            EmitLog(LogCategory.Error, $"BLE paired enumeration error: {ex.Message}");
        }
    }

    // MARK: - Bluetooth Classic RFCOMM Connection (Primary)

    private async Task ConnectRfcommAsync(DiscoveredBudsDevice entry)
    {
        SetStatus(ConnectionStatusKind.Connecting);
        EmitLog(LogCategory.Bluetooth, $"Opening Windows RFCOMM/SPP link to {entry.Name} ({entry.BluetoothAddress})…");

        try
        {
            _classicDevice = await BluetoothDevice.FromIdAsync(entry.Id);
            if (_classicDevice is null)
            {
                SetStatus(ConnectionStatusKind.Failed, $"Could not open Windows Bluetooth device handle for {entry.Name}.");
                return;
            }

            SetStatus(ConnectionStatusKind.DiscoveringServices);

            var preferredUuids = entry.Model == GalaxyBudsModel.BudsPro
                ? new[] { SamsungUuids.RfcommSppStandard, SamsungUuids.RfcommSppNew, SamsungUuids.RfcommSmepSpp, SamsungUuids.RfcommSppLegacy }
                : SamsungUuids.OrderedRfcommUuids;

            RfcommDeviceService? matched = null;
            var discoveredIds = new List<string>();

            // Query each Samsung RFCOMM UUID explicitly (uncached, with short retries for Windows 11 LE Audio buds).
            for (int attempt = 1; attempt <= 3 && matched is null; attempt++)
            {
                foreach (var targetUuid in preferredUuids)
                {
                    var targeted = await _classicDevice.GetRfcommServicesForIdAsync(
                        RfcommServiceId.FromUuid(targetUuid),
                        BluetoothCacheMode.Uncached);
                    if (targeted.Services.Count > 0)
                    {
                        matched = targeted.Services[0];
                        discoveredIds.Add(matched.ServiceId.Uuid.ToString("D").ToUpperInvariant());
                        break;
                    }
                }

                if (matched is null && attempt < 3)
                {
                    EmitLog(LogCategory.Bluetooth, $"RFCOMM service not ready yet (attempt {attempt}/3); retrying…");
                    await Task.Delay(750);
                }
            }

            // Fallback: enumerate all cached/uncached RFCOMM records so diagnostics show everything exposed.
            if (matched is null)
            {
                var allResult = await _classicDevice.GetRfcommServicesAsync(BluetoothCacheMode.Cached);
                discoveredIds = allResult.Services.Select(s => s.ServiceId.Uuid.ToString("D").ToUpperInvariant()).ToList();
                foreach (var targetUuid in preferredUuids)
                {
                    matched = allResult.Services.FirstOrDefault(s => s.ServiceId.Uuid == targetUuid);
                    if (matched is not null) break;
                }
            }

            _deviceInfo.DiscoveredServices = discoveredIds;
            DeviceInfoUpdated?.Invoke(_deviceInfo);
            EmitLog(LogCategory.Bluetooth, $"RFCOMM services found ({discoveredIds.Count}): {string.Join(", ", discoveredIds)}");

            if (matched is null)
            {
                SetStatus(ConnectionStatusKind.Failed,
                    $"No Samsung RFCOMM/SPP service found on {entry.Name}. Ensure the earbuds are connected in Windows Settings → Bluetooth & devices and awake.");
                return;
            }

            _rfcommService = matched;
            _rfcommSocket = new StreamSocket();
            try
            {
                await _rfcommSocket.ConnectAsync(matched.ConnectionHostName, matched.ConnectionServiceName);
            }
            catch
            {
                _rfcommSocket.Dispose();
                _rfcommSocket = new StreamSocket();
                await _rfcommSocket.ConnectAsync(
                    matched.ConnectionHostName,
                    matched.ConnectionServiceName,
                    SocketProtectionLevel.BluetoothEncryptionAllowNullAuthentication);
            }

            _rfcommWriter = new DataWriter(_rfcommSocket.OutputStream);

            _deviceInfo.Transport = BluetoothTransportKind.RfcommClassic;
            _deviceInfo.HasControlPipe = true;
            _deviceInfo.MaxWriteLength = 512;
            DeviceInfoUpdated?.Invoke(_deviceInfo);

            SetStatus(ConnectionStatusKind.Connected);
            EmitLog(LogCategory.Bluetooth, $"Connected via RFCOMM SPP ({matched.ServiceId.Uuid:D}) — live bidirectional sync ready");

            _rfcommReadCts = new CancellationTokenSource();
            _ = Task.Run(() => RfcommReadLoopAsync(_rfcommSocket, _rfcommReadCts.Token));

            await SendFrameAsync(BudsCommandBuilder.ManagerInfo(), "Send Manager Info Handshake (0x88)");
            await Task.Delay(350);
            if (_status == ConnectionStatusKind.Connected)
            {
                await SendFrameAsync(BudsCommandBuilder.RequestVersionInfo(), "Request Firmware Version (0x63)");
            }
        }
        catch (Exception ex)
        {
            var hint = ((uint)ex.HResult) switch
            {
                0x80072740 => "Another app (such as Samsung Galaxy Buds) is already using the RFCOMM channel. Close it and retry.",
                0x80070490 => "SPP server unavailable. Place both earbuds in the charging case, close it for 5 seconds, then reopen and retry.",
                _ => ex.Message
            };
            EmitLog(LogCategory.Error, $"RFCOMM connection failed: {hint}");
            await DisconnectInternalAsync(notifyIdle: false);
            SetStatus(ConnectionStatusKind.Failed, $"RFCOMM connection failed: {hint}");
        }
    }

    private async Task RfcommReadLoopAsync(StreamSocket socket, CancellationToken ct)
    {
        try
        {
            using var reader = new DataReader(socket.InputStream)
            {
                InputStreamOptions = InputStreamOptions.Partial
            };

            while (!ct.IsCancellationRequested)
            {
                uint count = await reader.LoadAsync(512).AsTask(ct);
                if (count == 0)
                {
                    EmitLog(LogCategory.Bluetooth, "RFCOMM stream closed by remote earbuds.");
                    break;
                }

                var chunk = new byte[count];
                reader.ReadBytes(chunk);
                EmitLog(LogCategory.Rx, $"Received {chunk.Length} bytes over RFCOMM", SamsungPacketCodec.ToHex(chunk));

                foreach (var frame in _assembler.Append(chunk))
                {
                    if (!_deviceInfo.HasReceivedInboundFrame)
                    {
                        _deviceInfo.HasReceivedInboundFrame = true;
                        DeviceInfoUpdated?.Invoke(_deviceInfo);
                    }

                    var parsed = BudsStatusParser.Parse(frame);
                    if (parsed is not null)
                    {
                        ApplyInboundEvent(parsed);
                        InboundProtocolEvent?.Invoke(parsed);
                    }
                    else
                    {
                        EmitLog(LogCategory.Rx, $"Unhandled Samsung frame msgID=0x{frame.MessageId:X2}");
                    }
                }
            }
        }
        catch (OperationCanceledException)
        {
        }
        catch (Exception ex)
        {
            if (!ct.IsCancellationRequested)
            {
                EmitLog(LogCategory.Error, $"RFCOMM read error: {ex.Message}");
            }
        }
        finally
        {
            if (!ct.IsCancellationRequested && _status == ConnectionStatusKind.Connected)
            {
                await DisconnectInternalAsync(notifyIdle: true);
            }
        }
    }

    // MARK: - BLE GATT Fallback Connection

    private async Task ConnectBleGattAsync(DiscoveredBudsDevice entry)
    {
        SetStatus(ConnectionStatusKind.Connecting);
        EmitLog(LogCategory.Bluetooth, $"Opening Windows BLE GATT link to {entry.Name}…");

        try
        {
            _bleDevice = await BluetoothLEDevice.FromIdAsync(entry.Id);
            if (_bleDevice is null)
            {
                SetStatus(ConnectionStatusKind.Failed, $"Could not open BLE device handle for {entry.Name}.");
                return;
            }

            SetStatus(ConnectionStatusKind.DiscoveringServices);
            var servicesRes = await _bleDevice.GetGattServicesAsync(BluetoothCacheMode.Uncached);
            if (servicesRes.Status != GattCommunicationStatus.Success)
            {
                SetStatus(ConnectionStatusKind.Failed, $"BLE GATT discovery failed ({servicesRes.Status}).");
                return;
            }

            _deviceInfo.DiscoveredServices = servicesRes.Services.Select(s => s.Uuid.ToString("D").ToUpperInvariant()).ToList();
            int batteryIndex = 0;

            foreach (var svc in servicesRes.Services)
            {
                _ownedGattServices.Add(svc);
                if (svc.Uuid == SamsungUuids.BleControlService)
                {
                    _bleControlService = svc;
                    var chars = await svc.GetCharacteristicsAsync(BluetoothCacheMode.Uncached);
                    if (chars.Status == GattCommunicationStatus.Success)
                    {
                        _bleWriteChar = chars.Characteristics.FirstOrDefault(c => c.Uuid == SamsungUuids.BleWriteCharacteristic)
                            ?? chars.Characteristics.FirstOrDefault(c =>
                                c.CharacteristicProperties.HasFlag(GattCharacteristicProperties.Write) ||
                                c.CharacteristicProperties.HasFlag(GattCharacteristicProperties.WriteWithoutResponse));
                        if (_bleWriteChar is not null) _deviceInfo.HasControlPipe = true;
                    }
                }
                else if (svc.Uuid == SamsungUuids.BatteryService)
                {
                    int slot = Math.Min(batteryIndex++, 2);
                    var chars = await svc.GetCharacteristicsForUuidAsync(SamsungUuids.BatteryLevelCharacteristic, BluetoothCacheMode.Uncached);
                    if (chars.Status == GattCommunicationStatus.Success && chars.Characteristics.Count > 0)
                    {
                        var ch = chars.Characteristics[0];
                        _gattBatteryChars.Add((ch, slot));
                        var read = await ch.ReadValueAsync(BluetoothCacheMode.Uncached);
                        if (read.Status == GattCommunicationStatus.Success)
                        {
                            var bytes = ReadBuffer(read.Value);
                            if (bytes.Length > 0 && bytes[0] <= 100) ApplyGattBattery(slot, bytes[0]);
                        }
                    }
                }
                else if (svc.Uuid == SamsungUuids.DeviceInfoService)
                {
                    var chars = await svc.GetCharacteristicsAsync(BluetoothCacheMode.Uncached);
                    if (chars.Status == GattCommunicationStatus.Success)
                    {
                        foreach (var ch in chars.Characteristics)
                        {
                            if (ch.Uuid == SamsungUuids.ModelNumberCharacteristic || ch.Uuid == SamsungUuids.FirmwareRevisionCharacteristic)
                            {
                                var read = await ch.ReadValueAsync(BluetoothCacheMode.Uncached);
                                if (read.Status == GattCommunicationStatus.Success)
                                {
                                    var text = Encoding.UTF8.GetString(ReadBuffer(read.Value)).Trim('\0', ' ', '\r', '\n');
                                    if (ch.Uuid == SamsungUuids.ModelNumberCharacteristic && !string.IsNullOrEmpty(text))
                                    {
                                        _deviceInfo.ModelNumber = text;
                                        if (GalaxyBudsModelCatalog.IdentifyByModelNumber(text) is { } detected) _deviceInfo.Model = detected;
                                    }
                                    else if (ch.Uuid == SamsungUuids.FirmwareRevisionCharacteristic && !string.IsNullOrEmpty(text))
                                    {
                                        _deviceInfo.FirmwareVersion = text;
                                    }
                                }
                            }
                        }
                    }
                }
            }

            _deviceInfo.Transport = BluetoothTransportKind.BleGatt;
            DeviceInfoUpdated?.Invoke(_deviceInfo);
            SetStatus(ConnectionStatusKind.Connected);
            EmitLog(LogCategory.Bluetooth, $"BLE GATT connected (Control Pipe: {_deviceInfo.HasControlPipe})");
        }
        catch (Exception ex)
        {
            EmitLog(LogCategory.Error, $"BLE GATT error: {ex.Message}");
            await DisconnectInternalAsync(notifyIdle: false);
            SetStatus(ConnectionStatusKind.Failed, $"BLE GATT connection failed: {ex.Message}");
        }
    }

    // MARK: - BLE 0x0075 Passive Advertisement Watcher (Live Battery & Lid Open)

    private void StartBleAdvertisementWatcher()
    {
        if (_bleWatcher is not null) return;
        try
        {
            _bleWatcher = new BluetoothLEAdvertisementWatcher
            {
                ScanningMode = BluetoothLEScanningMode.Active
            };
            _bleWatcher.Received += OnBleAdvertisementReceived;
            _bleWatcher.Start();
        }
        catch (Exception ex)
        {
            EmitLog(LogCategory.Error, $"BLE watcher could not start: {ex.Message}");
        }
    }

    private void StopBleAdvertisementWatcher()
    {
        if (_bleWatcher is null) return;
        try
        {
            _bleWatcher.Received -= OnBleAdvertisementReceived;
            _bleWatcher.Stop();
        }
        catch { }
        _bleWatcher = null;
    }

    private void OnBleAdvertisementReceived(BluetoothLEAdvertisementWatcher sender, BluetoothLEAdvertisementReceivedEventArgs args)
    {
        try
        {
            string? localName = string.IsNullOrWhiteSpace(args.Advertisement.LocalName) ? null : args.Advertisement.LocalName.Trim();
            ParsedBudsAdvertisement? parsed = null;

            foreach (var mfg in args.Advertisement.ManufacturerData)
            {
                if (mfg.CompanyId is SamsungUuids.SamsungCompanyId or SamsungUuids.MicrosoftCompanyId)
                {
                    var bytes = ReadBuffer(mfg.Data);
                    parsed = SamsungAdvertisementParser.ParseWinRtManufacturerPayload(mfg.CompanyId, bytes, localName);
                    if (parsed is not null) break;
                }
            }

            if (parsed is null && localName is not null && GalaxyBudsModelCatalog.LooksLikeBuds(localName))
            {
                parsed = SamsungAdvertisementParser.ParseWinRtManufacturerPayload(0, ReadOnlySpan<byte>.Empty, localName);
            }

            if (parsed is null || !parsed.IsSamsungBuds) return;

            if (parsed.DetectedModel is { } m) _latestBroadcastModel = m;
            if (parsed.ColorName is { } c) _latestBroadcastColor = c;

            if (parsed.HasBatteryReadings)
            {
                var updated = _latestBroadcastBattery ?? new BudsBatteryState();
                var now = DateTimeOffset.Now;
                if (parsed.LeftBattery is { } lb) updated.Left = new BatteryComponent(lb, updated.Left.ChargingState, updated.Left.Placement, now);
                if (parsed.RightBattery is { } rb) updated.Right = new BatteryComponent(rb, updated.Right.ChargingState, updated.Right.Placement, now);
                if (parsed.CaseBattery is { } cb) updated.ChargingCase = new BatteryComponent(cb, updated.ChargingCase.ChargingState, EarbudPlacement.InOpenCase, now);
                updated.Source = BatterySource.Advertisement;
                _latestBroadcastBattery = updated;

                if (_status != ConnectionStatusKind.Connected || _battery.Source != BatterySource.SamsungProtocol)
                {
                    _battery = updated;
                    BatteryUpdated?.Invoke(_battery);
                }
            }

            if (_status == ConnectionStatusKind.Connected && args.RawSignalStrengthInDBm < 0 && args.RawSignalStrengthInDBm > -127)
            {
                RssiUpdated?.Invoke(args.RawSignalStrengthInDBm);
            }

            if (!_knownDevices.Values.Any(d => d.IsConnectable && d.IsConfirmedSamsung))
            {
                string mac = FormatBluetoothAddress(args.BluetoothAddress);
                string key = $"adv:{mac}";
                var model = parsed.DetectedModel ?? _latestBroadcastModel ?? GalaxyBudsModel.Buds2Pro;
                var preview = new DiscoveredBudsDevice(
                    Id: key,
                    Name: localName ?? model.GetDisplayName(),
                    BluetoothAddress: mac,
                    Model: model,
                    Rssi: args.RawSignalStrengthInDBm,
                    Transport: BluetoothTransportKind.BleGatt,
                    IsPaired: false,
                    IsSystemConnected: false,
                    IsConnectable: false,
                    IsConfirmedSamsung: true,
                    ColorName: parsed.ColorName ?? _latestBroadcastColor,
                    AdvertisedBattery: _latestBroadcastBattery,
                    IsCaseLidOpen: parsed.IsLidOpenPopupInvited);

                _knownDevices[key] = preview;
                DeviceDiscovered?.Invoke(preview);
            }
        }
        catch { }
    }

    // MARK: - Inbound Event Side Effects

    private void ApplyInboundEvent(InboundBudsEvent evt)
    {
        var now = DateTimeOffset.Now;
        switch (evt)
        {
            case ShortStatusEvent s:
                MergeProtocolBattery(s.LeftBattery, s.RightBattery, s.CaseBattery, s.LeftPlacement, s.RightPlacement, s.LeftCharging, s.RightCharging, s.CaseCharging, now);
                break;
            case ExtendedStatusEvent e:
                if (e.DetectedModel is { } m)
                {
                    _deviceInfo.Model = m;
                    _deviceInfo.ModelNumber = m.GetModelNumber();
                }
                if (e.ColorName is { } c) _deviceInfo.ColorName = c;
                DeviceInfoUpdated?.Invoke(_deviceInfo);
                MergeProtocolBattery(e.LeftBattery, e.RightBattery, e.CaseBattery, e.LeftPlacement, e.RightPlacement, e.LeftCharging, e.RightCharging, e.CaseCharging, now);
                break;
            case VersionInfoEvent v:
                _deviceInfo.FirmwareVersion = v.LeftFirmware;
                DeviceInfoUpdated?.Invoke(_deviceInfo);
                break;
        }
    }

    private void MergeProtocolBattery(
        int? l, int? r, int? c,
        EarbudPlacement lp, EarbudPlacement rp,
        ChargingState? lc, ChargingState? rc, ChargingState? cc,
        DateTimeOffset now)
    {
        if (l.HasValue) _battery.Left = new BatteryComponent(l, lc ?? _battery.Left.ChargingState, lp, now);
        if (r.HasValue) _battery.Right = new BatteryComponent(r, rc ?? _battery.Right.ChargingState, rp, now);
        if (c.HasValue) _battery.ChargingCase = new BatteryComponent(c, cc ?? _battery.ChargingCase.ChargingState, EarbudPlacement.InOpenCase, now);
        _battery.Source = BatterySource.SamsungProtocol;
        BatteryUpdated?.Invoke(_battery);
    }

    private void ApplyGattBattery(int slot, int level)
    {
        var now = DateTimeOffset.Now;
        if (slot == 0) _battery.Left = new BatteryComponent(level, _battery.Left.ChargingState, _battery.Left.Placement, now);
        else if (slot == 1) _battery.Right = new BatteryComponent(level, _battery.Right.ChargingState, _battery.Right.Placement, now);
        else _battery.ChargingCase = new BatteryComponent(level, _battery.ChargingCase.ChargingState, _battery.ChargingCase.Placement, now);
        _battery.Source = BatterySource.GattBatteryService;
        BatteryUpdated?.Invoke(_battery);
    }

    private async Task DisconnectInternalAsync(bool notifyIdle)
    {
        try { _rfcommReadCts?.Cancel(); } catch { }
        _rfcommReadCts?.Dispose();
        _rfcommReadCts = null;

        if (_rfcommWriter is not null)
        {
            try { _rfcommWriter.DetachStream(); } catch { }
            try { _rfcommWriter.Dispose(); } catch { }
            _rfcommWriter = null;
        }
        try { _rfcommSocket?.Dispose(); } catch { }
        _rfcommSocket = null;
        try { _rfcommService?.Dispose(); } catch { }
        _rfcommService = null;
        try { _classicDevice?.Dispose(); } catch { }
        _classicDevice = null;

        _bleWriteChar = null;
        _bleFallbackNoRsp = false;
        _bleControlService = null;
        _gattBatteryChars.Clear();
        foreach (var svc in _ownedGattServices)
        {
            try { svc.Dispose(); } catch { }
        }
        _ownedGattServices.Clear();
        try { _bleDevice?.Dispose(); } catch { }
        _bleDevice = null;

        _assembler.Reset();

        if (notifyIdle)
        {
            SetStatus(ConnectionStatusKind.Idle);
        }
        await Task.CompletedTask;
    }

    private void SetStatus(ConnectionStatusKind status, string? error = null)
    {
        _status = status;
        ConnectionStateChanged?.Invoke(status, error);
    }

    private void EmitLog(LogCategory category, string message, string? hex = null) =>
        LogEmitted?.Invoke(new DeviceLogEntry(DateTimeOffset.Now, category, message, hex));

    private static byte[] ReadBuffer(IBuffer buffer)
    {
        var bytes = new byte[buffer.Length];
        if (bytes.Length == 0) return bytes;
        using var reader = DataReader.FromBuffer(buffer);
        reader.ReadBytes(bytes);
        return bytes;
    }

    private static IBuffer ToBuffer(byte[] data)
    {
        using var writer = new DataWriter();
        writer.WriteBytes(data);
        return writer.DetachBuffer();
    }

    private static string FormatBluetoothAddress(ulong address)
    {
        if (address == 0) return "—";
        var hex = address.ToString("X12");
        return string.Join(":", Enumerable.Range(0, 6).Select(i => hex.Substring(i * 2, 2)));
    }

    public void Dispose()
    {
        if (_disposed) return;
        _disposed = true;
        StopBleAdvertisementWatcher();
        DisconnectInternalAsync(notifyIdle: false).GetAwaiter().GetResult();
        _writeLock.Dispose();
    }
}
