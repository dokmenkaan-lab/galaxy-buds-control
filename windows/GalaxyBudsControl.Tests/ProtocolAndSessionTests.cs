using GalaxyBudsControl.Core.Models;
using GalaxyBudsControl.Core.Protocol;
using GalaxyBudsControl.Core.Services;
using Xunit;

namespace GalaxyBudsControl.Tests;

public sealed class ProtocolAndSessionTests
{
    [Fact]
    public void AncAndVersionCommandsMatchHardwareTestVectors()
    {
        var frame = BudsCommandBuilder.SetListeningMode(ListeningMode.Anc);
        Assert.Equal("FD04007801D191DD", SamsungPacketCodec.ToHex(frame));

        var version = BudsCommandBuilder.RequestVersionInfo();
        Assert.Equal("FD030063C55CDD", SamsungPacketCodec.ToHex(version));

        var decoded = SamsungPacketCodec.DecodeSingleFrame(frame);
        Assert.NotNull(decoded);
        Assert.Equal(SamsungMessageId.NoiseControls, decoded!.KnownMessageId);
        Assert.Equal(new byte[] { 0x01 }, decoded.Payload);
    }

    [Fact]
    public void CorruptedCrcFrameIsRejected()
    {
        var frame = BudsCommandBuilder.SetListeningMode(ListeningMode.Ambient);
        frame[4] ^= 0xFF;
        Assert.Null(SamsungPacketCodec.DecodeSingleFrame(frame));
    }

    [Fact]
    public void StreamAssemblerReassemblesChunkedAndNoisyFrames()
    {
        var assembler = new SamsungFrameStreamAssembler();
        var frame1 = BudsCommandBuilder.SetListeningMode(ListeningMode.Anc);
        var frame2 = BudsCommandBuilder.SetEqualizer(EqualizerPreset.Dynamic);

        var stream = new List<byte> { 0x00, 0xAB, 0xCD };
        stream.AddRange(frame1);
        stream.Add(0xFF);
        stream.AddRange(frame2);

        var parsed = new List<SamsungFrame>();
        for (int i = 0; i < stream.Count; i += 3)
        {
            var chunk = stream.Skip(i).Take(3).ToArray();
            parsed.AddRange(assembler.Append(chunk));
        }

        Assert.Equal(2, parsed.Count);
        Assert.Equal(SamsungMessageId.NoiseControls, parsed[0].KnownMessageId);
        Assert.Equal(SamsungMessageId.Equalizer, parsed[1].KnownMessageId);
    }

    [Fact]
    public void AllTenModelsGenerateValidCommandsAndIdentifyCorrectly()
    {
        Assert.Equal(10, GalaxyBudsModelCatalog.AllModels.Length);
        foreach (var model in GalaxyBudsModelCatalog.AllModels)
        {
            var frame = BudsCommandBuilder.SetTouchControls(new TouchControlsState(), model);
            var decoded = SamsungPacketCodec.DecodeSingleFrame(frame);
            Assert.NotNull(decoded);
            Assert.Equal(SamsungMessageId.LockTouchpad, decoded!.KnownMessageId);
            Assert.Equal(model, GalaxyBudsModelCatalog.IdentifyByModelNumber(model.GetModelNumber()));
            Assert.Equal(model, GalaxyBudsModelCatalog.IdentifyByName(model.GetDisplayName()));
        }

        Assert.Equal(GalaxyBudsModel.BudsCore, GalaxyBudsModelCatalog.IdentifyByModelColorId(322)?.Model);
        Assert.Equal(GalaxyBudsModel.BudsFE, GalaxyBudsModelCatalog.IdentifyByModelColorId(330)?.Model);
        Assert.Equal(GalaxyBudsModel.Buds3, GalaxyBudsModelCatalog.IdentifyByModelColorId(333)?.Model);
        Assert.Equal(GalaxyBudsModel.Buds3FE, GalaxyBudsModelCatalog.IdentifyByModelColorId(347)?.Model);
        Assert.Equal(GalaxyBudsModel.Buds4Pro, GalaxyBudsModelCatalog.IdentifyByModelColorId(359)?.Model);
    }

    [Fact]
    public void ExtendedStatusParserDecodesLiveRfcommFrame()
    {
        var payload = new byte[46];
        payload[0] = 13;
        payload[2] = 86;
        payload[3] = 89;
        payload[6] = 0x31; // Left inOpenCase, Right inEar
        payload[7] = 74;   // Case 74%
        payload[9] = (byte)EqualizerPreset.BassBoost;
        payload[10] = 0x8F;
        payload[11] = 0x23;
        payload[12] = (byte)ListeningMode.Anc;
        payload[14] = 0x54; // 0x0154 = 340 Buds3 Pro Silver
        payload[15] = 0x01;
        payload[43] = 0x11; // Left + Case charging

        var evt = BudsStatusParser.Parse(new SamsungFrame((byte)SamsungMessageId.ExtendedStatusUpdated, payload));
        var ext = Assert.IsType<ExtendedStatusEvent>(evt);
        Assert.Equal(86, ext.LeftBattery);
        Assert.Equal(89, ext.RightBattery);
        Assert.Equal(74, ext.CaseBattery);
        Assert.Equal(ListeningMode.Anc, ext.ListeningMode);
        Assert.Equal(EqualizerPreset.BassBoost, ext.EqualizerPreset);
        Assert.Equal(GalaxyBudsModel.Buds3Pro, ext.DetectedModel);
        Assert.Equal("Silver", ext.ColorName);
        Assert.Equal(ChargingState.Charging, ext.LeftCharging);
        Assert.Equal(ChargingState.Discharging, ext.RightCharging);
    }

    [Fact]
    public void AdvertisementParserDecodesBuds4ProAndBatteryBlock()
    {
        var payload = new byte[37];
        payload[0] = 0x42;
        payload[1] = 0x09;
        payload[12] = 0x01;
        payload[13] = 0x67; // 0x0167 = 359 Buds4 Pro Black
        payload[15] = 0x3C; // Lid open
        payload[31] = 68;   // Case 68%
        payload[32] = 94;   // Left 94%
        payload[33] = 92;   // Right 92%

        var parsed = SamsungAdvertisementParser.ParseWinRtManufacturerPayload(SamsungUuids.SamsungCompanyId, payload);
        Assert.NotNull(parsed);
        Assert.True(parsed!.IsSamsungBuds);
        Assert.Equal(GalaxyBudsModel.Buds4Pro, parsed.DetectedModel);
        Assert.Equal("Black", parsed.ColorName);
        Assert.True(parsed.IsLidOpenPopupInvited);
        Assert.Equal(68, parsed.CaseBattery);
        Assert.Equal(94, parsed.LeftBattery);
        Assert.Equal(92, parsed.RightBattery);
    }

    [Fact]
    public async Task SessionControllerSyncsRfcommStatusAndDispatchesCommands()
    {
        var mock = new FakeTransport();
        var tempPath = Path.Combine(Path.GetTempPath(), $"gbc-test-{Guid.NewGuid():N}.json");
        try
        {
            using var controller = new BudsSessionController(mock, new JsonSettingsStore(tempPath));
            await controller.StartAsync();

            mock.EmitDevice(new DiscoveredBudsDevice(
                "rfcomm-1", "Galaxy Buds3 Pro", "AA:BB:CC:DD:EE:FF",
                GalaxyBudsModel.Buds3Pro, -44, BluetoothTransportKind.RfcommClassic,
                IsPaired: true, IsSystemConnected: true, IsConnectable: true, IsConfirmedSamsung: true));

            Assert.Single(controller.VisibleDevices);
            await controller.ConnectCandidateAsync();
            Assert.True(controller.IsConnected);
            Assert.True(controller.CanSendCommands);

            await controller.SetListeningModeAsync(ListeningMode.Adaptive);
            Assert.Equal(ListeningMode.Adaptive, controller.Controls.ListeningMode);
            Assert.Single(mock.SentFrames);
            var decoded = SamsungPacketCodec.DecodeSingleFrame(mock.SentFrames[0]);
            Assert.Equal(SamsungMessageId.NoiseControls, decoded?.KnownMessageId);
            Assert.Equal(new byte[] { 0x03 }, decoded?.Payload);
        }
        finally
        {
            if (File.Exists(tempPath)) File.Delete(tempPath);
        }
    }

    private sealed class FakeTransport : IBluetoothBudsTransport
    {
        public event Action<ConnectionStatusKind, string?>? ConnectionStateChanged;
        public event Action<DiscoveredBudsDevice>? DeviceDiscovered;
        public event Action<BudsBatteryState>? BatteryUpdated;
        public event Action<BudsDeviceInfo>? DeviceInfoUpdated;
        public event Action<int>? RssiUpdated;
        public event Action<InboundBudsEvent>? InboundProtocolEvent;
        public event Action<DeviceLogEntry>? LogEmitted;

        public bool IncludeAllNearbyDevices { get; set; } = true;
        public List<byte[]> SentFrames { get; } = [];

        public void EmitDevice(DiscoveredBudsDevice d) => DeviceDiscovered?.Invoke(d);

        public Task StartDiscoveryAsync()
        {
            ConnectionStateChanged?.Invoke(ConnectionStatusKind.Scanning, null);
            return Task.CompletedTask;
        }

        public Task StopDiscoveryAsync() => Task.CompletedTask;

        public Task ConnectAsync(string deviceId)
        {
            DeviceInfoUpdated?.Invoke(new BudsDeviceInfo
            {
                DeviceId = deviceId,
                Model = GalaxyBudsModel.Buds3Pro,
                ModelNumber = "SM-R630",
                Name = "Galaxy Buds3 Pro",
                Transport = BluetoothTransportKind.RfcommClassic,
                HasControlPipe = true,
                HasReceivedInboundFrame = true
            });
            BatteryUpdated?.Invoke(new BudsBatteryState
            {
                Left = new BatteryComponent(88),
                Right = new BatteryComponent(90),
                ChargingCase = new BatteryComponent(75),
                Source = BatterySource.SamsungProtocol
            });
            RssiUpdated?.Invoke(-45);
            ConnectionStateChanged?.Invoke(ConnectionStatusKind.Connected, null);
            InboundProtocolEvent?.Invoke(new NoiseControlChangedEvent(ListeningMode.Anc));
            LogEmitted?.Invoke(new DeviceLogEntry(DateTimeOffset.Now, LogCategory.Bluetooth, "Connected"));
            return Task.CompletedTask;
        }

        public Task DisconnectAsync()
        {
            ConnectionStateChanged?.Invoke(ConnectionStatusKind.Idle, null);
            return Task.CompletedTask;
        }

        public Task RefreshTelemetryAsync() => Task.CompletedTask;

        public Task SendFrameAsync(byte[] frame, string description)
        {
            SentFrames.Add(frame);
            return Task.CompletedTask;
        }

        public void Dispose() { }
    }
}
