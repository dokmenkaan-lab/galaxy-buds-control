using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using GalaxyBudsControl.App.Bluetooth;
using GalaxyBudsControl.App.Services;
using GalaxyBudsControl.Core.Models;
using GalaxyBudsControl.Core.Services;
using MediaBrush = System.Windows.Media.Brush;
using WpfButton = System.Windows.Controls.Button;
using WpfTextBlock = System.Windows.Controls.TextBlock;
using WpfSlider = System.Windows.Controls.Slider;
using WpfOrientation = System.Windows.Controls.Orientation;
using WpfHorizontalAlignment = System.Windows.HorizontalAlignment;
using WpfClipboard = System.Windows.Clipboard;
using WpfMessageBox = System.Windows.MessageBox;
using SaveFileDialog = Microsoft.Win32.SaveFileDialog;

namespace GalaxyBudsControl.App;

public partial class MainWindow : Window
{
    private readonly BudsSessionController _controller;
    private readonly TrayNotificationService _tray;
    private readonly WpfSlider[] _customEqSliders = new WpfSlider[9];
    private string _activeNav = "Home";
    private bool _suppressUiEvents;
    private bool _isSheetOpen;
    private bool _allowClose;

    private static readonly string[] EqBandLabels = ["63", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"];

    [DllImport("dwmapi.dll", PreserveSig = true)]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);

    public MainWindow()
    {
        InitializeComponent();

        _tray = new TrayNotificationService();
        var transport = new WindowsHybridBluetoothTransport();
        var store = new JsonSettingsStore();
        _controller = new BudsSessionController(transport, store, _tray);

        _tray.OpenRequested += () => Dispatcher.Invoke(RestoreFromTray);
        _tray.ListeningModeRequested += mode => Dispatcher.Invoke(() => _ = _controller.SetListeningModeAsync(mode));
        _tray.ExitRequested += () => Dispatcher.Invoke(() =>
        {
            _allowClose = true;
            Close();
        });

        _controller.StateChanged += () => Dispatcher.Invoke(RefreshUi);
        _controller.BudsDiscoveredPromptRequested += () => Dispatcher.Invoke(() =>
        {
            if (!_isSheetOpen) ShowConnectionSheet();
        });

        BuildStaticControls();
        ApplyAppearance(_controller.Settings.Appearance);

        Loaded += async (_, _) =>
        {
            SyncTitleBarTheme(_controller.Settings.Appearance);
            RefreshUi();
            await _controller.StartAsync();
        };

        Closing += (_, e) =>
        {
            if (!_allowClose)
            {
                e.Cancel = true;
                Hide();
                return;
            }
            _tray.Dispose();
            _controller.Dispose();
        };
    }

    private void RestoreFromTray()
    {
        Show();
        WindowState = WindowState.Normal;
        Activate();
    }

    private void BuildStaticControls()
    {
        _suppressUiEvents = true;

        ModelProfileCombo.ItemsSource = GalaxyBudsModelCatalog.AllModels
            .Select(m => $"{m.GetDisplayName()} ({m.GetModelNumber()})")
            .ToList();

        BladeLightCombo.ItemsSource = Enum.GetValues<BladeLightStyle>().Select(b => b.ToString()).ToList();

        CustomEqSlidersGrid.Children.Clear();
        for (int i = 0; i < 9; i++)
        {
            int bandIndex = i;
            var stack = new DockPanel { Margin = new Thickness(4, 0, 4, 0) };
            var label = new WpfTextBlock
            {
                Text = EqBandLabels[i],
                FontSize = 11,
                HorizontalAlignment = WpfHorizontalAlignment.Center,
                Margin = new Thickness(0, 6, 0, 0)
            };
            label.SetResourceReference(WpfTextBlock.ForegroundProperty, "SecondaryBrush");
            DockPanel.SetDock(label, Dock.Bottom);
            stack.Children.Add(label);

            var slider = new WpfSlider
            {
                Orientation = WpfOrientation.Vertical,
                Minimum = -10,
                Maximum = 10,
                TickFrequency = 1,
                IsSnapToTickEnabled = true,
                HorizontalAlignment = WpfHorizontalAlignment.Center,
                Value = 0
            };
            slider.ValueChanged += (_, args) =>
            {
                if (_suppressUiEvents) return;
                _ = _controller.SetCustomEqualizerBandAsync(bandIndex, (int)Math.Round(args.NewValue));
            };
            _customEqSliders[i] = slider;
            stack.Children.Add(slider);
            CustomEqSlidersGrid.Children.Add(stack);
        }

        _suppressUiEvents = false;
    }

    // MARK: - Strict Pure White / Pure Black Theme Sync

    private void ApplyAppearance(AppearanceMode mode)
    {
        if (System.Windows.Application.Current is App app)
        {
            app.ApplyMonochromeTheme(mode);
        }
        SyncTitleBarTheme(mode);
        HomeIllustration.Redraw();
        SheetIllustration.Redraw();
        UpdateNavButtonStyles();
    }

    private void SyncTitleBarTheme(AppearanceMode mode)
    {
        try
        {
            var hwnd = new WindowInteropHelper(this).Handle;
            if (hwnd == IntPtr.Zero) return;
            int dark = mode == AppearanceMode.Black ? 1 : 0;
            _ = DwmSetWindowAttribute(hwnd, 20, ref dark, sizeof(int)); // DWMWA_USE_IMMERSIVE_DARK_MODE
            int captionColor = mode == AppearanceMode.Black ? 0x00000000 : 0x00FFFFFF; // COLORREF BGR
            _ = DwmSetWindowAttribute(hwnd, 35, ref captionColor, sizeof(int)); // DWMWA_CAPTION_COLOR
        }
        catch { }
    }

    // MARK: - Central UI Refresh

    private void RefreshUi()
    {
        _suppressUiEvents = true;

        var model = _controller.ActiveModel;
        var caps = _controller.Capabilities;
        var info = _controller.DeviceInfo;
        var bat = _controller.Battery;
        var ctrl = _controller.Controls;

        // Sidebar
        SidebarDeviceName.Text = _controller.DisplayDeviceName;
        SidebarStatusText.Text = FormatConnectionHeadline();
        SidebarStatusDot.SetResourceReference(System.Windows.Shapes.Shape.FillProperty,
            _controller.IsConnected ? "CheckmarkBrush" : "TertiaryBrush");
        UpdateNavButtonStyles();

        // Home Header & Artwork
        HomeDeviceTitle.Text = _controller.DisplayDeviceName;
        HomeDeviceSubtitle.Text = string.IsNullOrEmpty(info.ColorName)
            ? model.GetModelNumber()
            : $"{model.GetModelNumber()} · {info.ColorName}";

        HomeIllustration.UpdateVisuals(model.GetFormFactor(), showCase: false, _controller.IsConnected, caps.SupportsBladeLights);

        HomeStatusHeadline.Text = FormatConnectionHeadline();
        HomeStatusDot.SetResourceReference(System.Windows.Shapes.Shape.FillProperty,
            _controller.IsConnected ? "PrimaryBrush" : "TertiaryBrush");
        HomeTransportBadge.Text = _controller.IsConnected
            ? info.Transport switch
            {
                BluetoothTransportKind.RfcommClassic => "· RFCOMM SPP",
                BluetoothTransportKind.BleGatt => "· BLE GATT",
                _ => ""
            }
            : "";

        HomeStatusDetail.Text = _controller.LastErrorMessage ?? FormatConnectionDetail();
        HomeStatusDetail.Visibility = _controller.IsConnected && string.IsNullOrEmpty(_controller.LastErrorMessage)
            ? Visibility.Collapsed
            : Visibility.Visible;

        bool readySamsung = _controller.ActiveCandidate is { IsConnectable: true, IsConfirmedSamsung: true };
        HomeConnectPrimaryBtn.Content = readySamsung ? "Connect" : "Find Earbuds Nearby";
        HomeConnectPrimaryBtn.Visibility = _controller.IsConnected ? Visibility.Collapsed : Visibility.Visible;

        // Battery Telemetry
        HomeBatterySource.Text = bat.HasAnyReading ? FormatBatterySource(bat.Source) : "";
        UpdateBatteryColumn(LeftBatText, LeftBatBar, LeftBatMeta, bat.Left);
        UpdateBatteryColumn(RightBatText, RightBatBar, RightBatMeta, bat.Right);
        UpdateBatteryColumn(CaseBatText, CaseBatBar, CaseBatMeta, bat.ChargingCase);

        // Listening Mode Grids
        HomeListeningModeLabel.Text = FormatListeningModeTitle(ctrl.ListeningMode);
        BuildListeningSegmentGrid(HomeListeningGrid, caps.SupportedListeningModes, ctrl.ListeningMode, _controller.CanSendCommands);
        BuildListeningSegmentGrid(ControlsListeningGrid, caps.SupportedListeningModes, ctrl.ListeningMode, _controller.CanSendCommands);
        BuildListeningSegmentGrid(SheetListeningGrid, caps.SupportedListeningModes, ctrl.ListeningMode, _controller.CanSendCommands);

        // Controls Screen
        ControlsNotice.Visibility = _controller.CanSendCommands ? Visibility.Collapsed : Visibility.Visible;
        ControlsNotice.Text = !_controller.IsConnected
            ? $"Connect your {model.GetDisplayName()} to adjust noise cancellation, equalizer, and gesture controls."
            : "This connection did not expose the Samsung control channel. Pair your earbuds in Windows Bluetooth Settings for full RFCOMM control.";

        AncStrengthRow.Visibility = caps.SupportsAncStrength ? Visibility.Visible : Visibility.Collapsed;
        AncStrengthSlider.Maximum = Math.Max(caps.AncStrengthSteps - 1, 1);
        AncStrengthSlider.Value = Math.Clamp(ctrl.AncStrength, 0, (int)AncStrengthSlider.Maximum);
        AncStrengthSlider.IsEnabled = _controller.CanSendCommands;
        AncStrengthValue.Text = $"Level {ctrl.AncStrength + 1} / {Math.Max(caps.AncStrengthSteps, 1)}";

        AncOneEarbudToggle.IsChecked = ctrl.AncWithOneEarbud;
        AncOneEarbudToggle.IsEnabled = _controller.CanSendCommands;

        AmbientVolSlider.Maximum = caps.MaxAmbientStep;
        AmbientVolSlider.Value = Math.Min((int)ctrl.AmbientVolume, caps.MaxAmbientStep);
        AmbientVolSlider.IsEnabled = _controller.CanSendCommands;
        AmbientVolValue.Text = ctrl.AmbientVolume.ToString();

        ExtraHighAmbientRow.Visibility = caps.SupportsExtraHighAmbient ? Visibility.Visible : Visibility.Collapsed;
        ExtraHighAmbientToggle.IsChecked = ctrl.ExtraHighAmbient;
        ExtraHighAmbientToggle.IsEnabled = _controller.CanSendCommands;

        AmbientCallsToggle.IsChecked = ctrl.AmbientDuringCalls;
        AmbientCallsToggle.IsEnabled = _controller.CanSendCommands;

        VoiceDetectRow.Visibility = caps.SupportsVoiceDetect ? Visibility.Visible : Visibility.Collapsed;
        VoiceDetectToggle.IsChecked = ctrl.VoiceDetectEnabled;
        VoiceDetectToggle.IsEnabled = _controller.CanSendCommands;

        SirenDetectRow.Visibility = caps.SupportsSirenDetect ? Visibility.Visible : Visibility.Collapsed;
        SirenDetectToggle.IsChecked = ctrl.SirenDetectEnabled;
        SirenDetectToggle.IsEnabled = _controller.CanSendCommands;

        AdaptiveVolumeRow.Visibility = caps.SupportsAdaptiveVolume ? Visibility.Visible : Visibility.Collapsed;
        AdaptiveVolumeToggle.IsChecked = ctrl.AdaptiveVolumeEnabled;
        AdaptiveVolumeToggle.IsEnabled = _controller.CanSendCommands;

        PauseRemovedRow.Visibility = caps.SupportsPauseMediaWhenRemoved ? Visibility.Visible : Visibility.Collapsed;
        PauseRemovedToggle.IsChecked = ctrl.PauseMediaWhenRemoved;
        PauseRemovedToggle.IsEnabled = _controller.CanSendCommands;

        // Equalizer
        ActiveEqLabel.Text = FormatEqPreset(ctrl.EqualizerPreset);
        BuildEqualizerPresets(caps.SupportedEqualizerPresets, ctrl.EqualizerPreset);
        CustomEqContainer.Visibility = caps.SupportsCustomEqualizer ? Visibility.Visible : Visibility.Collapsed;
        for (int i = 0; i < 9; i++)
        {
            _customEqSliders[i].Value = ctrl.CustomEqualizerBands[i];
            _customEqSliders[i].IsEnabled = _controller.CanSendCommands;
        }

        // Touch / Pinch Controls
        TouchSectionHeader.Text = caps.UsesPinchGestures ? "PINCH & SWIPE CONTROLS" : "TOUCH CONTROLS";
        TouchMasterToggle.IsChecked = ctrl.TouchControls.TouchEnabled;
        TouchSingleToggle.IsChecked = ctrl.TouchControls.SingleTap;
        TouchDoubleToggle.IsChecked = ctrl.TouchControls.DoubleTap;
        TouchTripleToggle.IsChecked = ctrl.TouchControls.TripleTap;
        TouchHoldToggle.IsChecked = ctrl.TouchControls.TouchAndHold;
        EdgeDoubleTapRow.Visibility = caps.SupportsEdgeDoubleTapVolume ? Visibility.Visible : Visibility.Collapsed;
        EdgeDoubleTapToggle.IsChecked = ctrl.TouchControls.DoubleTapEdgeVolume;
        SwipeVolumeRow.Visibility = caps.SupportsSwipeVolume ? Visibility.Visible : Visibility.Collapsed;
        SwipeVolumeToggle.IsChecked = ctrl.TouchControls.SwipeVolume;
        BladeLightRow.Visibility = caps.SupportsBladeLights ? Visibility.Visible : Visibility.Collapsed;
        BladeLightCombo.SelectedIndex = (int)ctrl.TouchControls.BladeLightStyle;

        bool touchReady = _controller.CanSendCommands;
        TouchMasterToggle.IsEnabled = touchReady;
        TouchSingleToggle.IsEnabled = touchReady && ctrl.TouchControls.TouchEnabled;
        TouchDoubleToggle.IsEnabled = touchReady && ctrl.TouchControls.TouchEnabled;
        TouchTripleToggle.IsEnabled = touchReady && ctrl.TouchControls.TouchEnabled;
        TouchHoldToggle.IsEnabled = touchReady && ctrl.TouchControls.TouchEnabled;
        EdgeDoubleTapToggle.IsEnabled = touchReady;
        SwipeVolumeToggle.IsEnabled = touchReady && ctrl.TouchControls.TouchEnabled;
        BladeLightCombo.IsEnabled = touchReady;

        // Find My Earbuds & Reset
        FindStartStopBtn.Content = ctrl.FindIsSearching ? "Stop Ringing" : "Ring Earbuds";
        FindStartStopBtn.IsEnabled = _controller.CanSendCommands;
        FindMuteLeftBtn.Content = ctrl.FindLeftMuted ? "Unmute Left" : "Mute Left";
        FindMuteLeftBtn.IsEnabled = _controller.CanSendCommands && ctrl.FindIsSearching;
        FindMuteRightBtn.Content = ctrl.FindRightMuted ? "Unmute Right" : "Mute Right";
        FindMuteRightBtn.IsEnabled = _controller.CanSendCommands && ctrl.FindIsSearching;
        FactoryResetBtn.IsEnabled = _controller.CanSendCommands;

        // Device Screen
        ModelProfileCombo.SelectedIndex = Array.IndexOf(GalaxyBudsModelCatalog.AllModels, model);
        DevModelNumber.Text = info.ModelNumber;
        DevFirmware.Text = info.FirmwareVersion ?? "Unavailable";
        DevAddress.Text = info.BluetoothAddress;
        DevTransport.Text = info.Transport switch
        {
            BluetoothTransportKind.RfcommClassic => "Bluetooth Classic (RFCOMM SPP)",
            BluetoothTransportKind.BleGatt => "Bluetooth Low Energy (GATT)",
            _ => "Not Connected"
        };
        DevReadback.Text = info.HasReceivedInboundFrame
            ? "Live Hardware Sync (0x60/0x61)"
            : (_controller.IsConnected ? "Connected (Waiting for Status)" : "—");
        DevRssi.Text = _controller.CurrentRssi.HasValue ? $"{_controller.CurrentRssi.Value} dBm" : "—";
        DevConnectDisconnectBtn.Content = _controller.IsConnected ? "Disconnect" : "Connect";

        LogsTextBox.Text = _controller.Logs.Count == 0
            ? "No diagnostic events recorded yet."
            : string.Join(Environment.NewLine, _controller.Logs.Take(120).Select(l =>
                $"[{l.ShortTime}] [{l.Category}] {l.Message}" + (string.IsNullOrEmpty(l.HexPayload) ? "" : $" [{l.HexPayload}]")));

        // Settings Screen
        StyleSegmentSelection(ThemeWhiteBtn, _controller.Settings.Appearance == AppearanceMode.White);
        StyleSegmentSelection(ThemeBlackBtn, _controller.Settings.Appearance == AppearanceMode.Black);
        AutoReconnectToggle.IsChecked = _controller.Settings.AutoReconnect;
        NotifMasterToggle.IsChecked = _controller.Settings.Notifications.Enabled;
        NotifConnectedToggle.IsChecked = _controller.Settings.Notifications.OnConnected;
        NotifDisconnectedToggle.IsChecked = _controller.Settings.Notifications.OnDisconnected;
        NotifLowBatToggle.IsChecked = _controller.Settings.Notifications.OnLowBattery;
        NotifChargeStartToggle.IsChecked = _controller.Settings.Notifications.OnChargingStarted;
        NotifChargeDoneToggle.IsChecked = _controller.Settings.Notifications.OnChargingCompleted;

        // Connection Sheet
        RefreshConnectionSheet();

        // Tray summary
        _tray.UpdateSummary(_controller.DisplayDeviceName, _controller.IsConnected, bat);

        _suppressUiEvents = false;
    }

    private void RefreshConnectionSheet()
    {
        var model = _controller.ActiveModel;
        var caps = _controller.Capabilities;
        var bat = _controller.Battery;

        SheetDeviceName.Text = _controller.DisplayDeviceName;
        SheetCheckmark.Visibility = _controller.IsConnected ? Visibility.Visible : Visibility.Collapsed;
        SheetStatusLine.Text = _controller.IsConnected
            ? "Connected"
            : (_controller.ActiveCandidate is { } cand
                ? $"{cand.ReadinessLabel} · {cand.Rssi} dBm"
                : FormatConnectionHeadline());

        SheetIllustration.UpdateVisuals(model.GetFormFactor(), showCase: true, _controller.IsConnected, caps.SupportsBladeLights);

        SheetLeftBat.Text = bat.Left.FormattedPercentage;
        SheetRightBat.Text = bat.Right.FormattedPercentage;
        SheetCaseBat.Text = bat.ChargingCase.FormattedPercentage;

        if (!_controller.IsConnected && !string.IsNullOrEmpty(_controller.LastErrorMessage))
        {
            SheetNoticeText.Text = _controller.LastErrorMessage;
            SheetNoticeText.Visibility = Visibility.Visible;
        }
        else if (!_controller.IsConnected && _controller.VisibleDevices.Count == 0)
        {
            SheetNoticeText.Text = "Pair your Galaxy Buds in Windows Settings → Bluetooth & devices first, then open the charging case.";
            SheetNoticeText.Visibility = Visibility.Visible;
        }
        else
        {
            SheetNoticeText.Visibility = Visibility.Collapsed;
        }

        SheetConnectedAncPanel.Visibility = _controller.IsConnected ? Visibility.Visible : Visibility.Collapsed;
        SheetDeviceListScroll.Visibility = !_controller.IsConnected && _controller.VisibleDevices.Count > 0
            ? Visibility.Visible
            : Visibility.Collapsed;

        SheetDeviceListPanel.Children.Clear();
        if (!_controller.IsConnected)
        {
            foreach (var dev in _controller.VisibleDevices.Take(10))
            {
                bool selected = dev.Id == _controller.ActiveCandidate?.Id;
                var rowBtn = new WpfButton
                {
                    Style = (Style)FindResource("NavRailButton"),
                    Margin = new Thickness(0, 2, 0, 2),
                    Tag = dev.Id
                };
                if (selected)
                {
                    rowBtn.SetResourceReference(BackgroundProperty, "TrackBrush");
                }

                var row = new DockPanel { LastChildFill = true };
                var rightMeta = new WpfTextBlock
                {
                    Text = dev.Transport == BluetoothTransportKind.RfcommClassic ? "RFCOMM" : $"{dev.Rssi} dBm",
                    FontSize = 11,
                    VerticalAlignment = VerticalAlignment.Center
                };
                rightMeta.SetResourceReference(WpfTextBlock.ForegroundProperty, "SecondaryBrush");
                DockPanel.SetDock(rightMeta, Dock.Right);
                row.Children.Add(rightMeta);

                var leftText = new StackPanel();
                var title = new WpfTextBlock
                {
                    Text = dev.Name,
                    FontSize = 14,
                    FontWeight = selected ? FontWeights.SemiBold : FontWeights.Normal
                };
                title.SetResourceReference(WpfTextBlock.ForegroundProperty, "PrimaryBrush");
                var sub = new WpfTextBlock
                {
                    Text = $"{dev.Model.GetModelNumber()} · {dev.ReadinessLabel}",
                    FontSize = 11
                };
                sub.SetResourceReference(WpfTextBlock.ForegroundProperty, "SecondaryBrush");
                leftText.Children.Add(title);
                leftText.Children.Add(sub);
                row.Children.Add(leftText);

                rowBtn.Content = row;
                rowBtn.Click += (_, _) =>
                {
                    _controller.SelectedDeviceId = dev.Id;
                    if (dev.IsConnectable)
                    {
                        _ = _controller.ConnectAsync(dev.Id);
                    }
                    else
                    {
                        RefreshUi();
                    }
                };
                SheetDeviceListPanel.Children.Add(rowBtn);
            }
        }

        if (_controller.IsConnected)
        {
            SheetPrimaryBtn.Content = "Done";
            SheetSecondaryBtn.Content = "Disconnect";
        }
        else if (_controller.ConnectionStatus is ConnectionStatusKind.Connecting or ConnectionStatusKind.DiscoveringServices or ConnectionStatusKind.Reconnecting)
        {
            SheetPrimaryBtn.Content = "Connecting… (Click to Rescan)";
            SheetSecondaryBtn.Content = "Cancel";
        }
        else
        {
            SheetPrimaryBtn.Content = _controller.ActiveCandidate?.IsConnectable == true ? "Connect" : "Scan Again";
            SheetSecondaryBtn.Content = "Cancel";
        }
    }

    private void UpdateBatteryColumn(WpfTextBlock pctLabel, Border fillBar, WpfTextBlock metaLabel, BatteryComponent comp)
    {
        pctLabel.Text = comp.ChargingState == ChargingState.Charging ? $"⚡ {comp.FormattedPercentage}" : comp.FormattedPercentage;
        pctLabel.SetResourceReference(WpfTextBlock.ForegroundProperty, comp.Percentage.HasValue ? "PrimaryBrush" : "TertiaryBrush");
        fillBar.Width = 114.0 * comp.NormalizedLevel;
        metaLabel.Text = comp.ChargingState switch
        {
            ChargingState.Charging => "Charging",
            ChargingState.FullyCharged => "Charged",
            _ => ""
        };
    }

    private void BuildListeningSegmentGrid(UniformGrid grid, IReadOnlyList<ListeningMode> modes, ListeningMode current, bool enabled)
    {
        grid.Children.Clear();
        foreach (var mode in modes)
        {
            var btn = new WpfButton
            {
                Content = mode switch
                {
                    ListeningMode.Off => "Off",
                    ListeningMode.Anc => "ANC",
                    ListeningMode.Ambient => "Ambient",
                    ListeningMode.Adaptive => "Adaptive",
                    _ => mode.ToString()
                },
                Style = (Style)FindResource("SegmentOptionButton"),
                IsEnabled = enabled
            };
            StyleSegmentSelection(btn, mode == current);
            btn.Click += (_, _) => _ = _controller.SetListeningModeAsync(mode);
            grid.Children.Add(btn);
        }
    }

    private void BuildEqualizerPresets(IReadOnlyList<EqualizerPreset> presets, EqualizerPreset current)
    {
        EqPresetPanel.Children.Clear();
        foreach (var preset in presets)
        {
            var btn = new WpfButton
            {
                Content = FormatEqPreset(preset),
                Style = (Style)FindResource("SecondaryMonochromeButton"),
                Padding = new Thickness(14, 8, 14, 8),
                Margin = new Thickness(0, 0, 8, 8),
                IsEnabled = _controller.CanSendCommands
            };
            if (preset == current)
            {
                btn.SetResourceReference(BackgroundProperty, "PrimaryBrush");
                btn.SetResourceReference(ForegroundProperty, "InversePrimaryBrush");
            }
            btn.Click += (_, _) => _ = _controller.SetEqualizerAsync(preset);
            EqPresetPanel.Children.Add(btn);
        }
    }

    private void StyleSegmentSelection(WpfButton btn, bool selected)
    {
        if (selected)
        {
            btn.SetResourceReference(BackgroundProperty, "PrimaryBrush");
            btn.SetResourceReference(ForegroundProperty, "InversePrimaryBrush");
            btn.FontWeight = FontWeights.SemiBold;
        }
        else
        {
            btn.Background = System.Windows.Media.Brushes.Transparent;
            btn.SetResourceReference(ForegroundProperty, "SecondaryBrush");
            btn.FontWeight = FontWeights.Medium;
        }
    }

    private void UpdateNavButtonStyles()
    {
        var map = new (WpfButton Btn, string Key)[]
        {
            (NavHomeBtn, "Home"),
            (NavControlsBtn, "Controls"),
            (NavDeviceBtn, "Device"),
            (NavSettingsBtn, "Settings")
        };

        foreach (var (btn, key) in map)
        {
            bool selected = _activeNav == key;
            if (selected)
            {
                btn.SetResourceReference(BackgroundProperty, "PrimaryBrush");
                btn.SetResourceReference(ForegroundProperty, "InversePrimaryBrush");
                btn.FontWeight = FontWeights.SemiBold;
            }
            else
            {
                btn.Background = System.Windows.Media.Brushes.Transparent;
                btn.SetResourceReference(ForegroundProperty, "PrimaryBrush");
                btn.FontWeight = FontWeights.Normal;
            }
        }
    }

    // MARK: - Sheet Open / Close Animations

    private void ShowConnectionSheet()
    {
        _isSheetOpen = true;
        ConnectionSheetOverlay.Visibility = Visibility.Visible;
        RefreshConnectionSheet();

        var slide = new DoubleAnimation(420, 0, TimeSpan.FromMilliseconds(360))
        {
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut }
        };
        SheetTranslate.BeginAnimation(TranslateTransform.YProperty, slide);
        SheetIllustration.UpdateVisuals(
            _controller.ActiveModel.GetFormFactor(),
            showCase: true,
            _controller.IsConnected,
            _controller.Capabilities.SupportsBladeLights,
            animateLid: true);

        if (!_controller.IsConnected)
        {
            _ = _controller.StartScanningAsync();
        }
    }

    private void HideConnectionSheet(bool cancelConnect)
    {
        if (!_isSheetOpen) return;
        _isSheetOpen = false;
        if (cancelConnect && _controller.ConnectionStatus is ConnectionStatusKind.Connecting or ConnectionStatusKind.DiscoveringServices)
        {
            _ = _controller.DisconnectAsync();
        }

        var slide = new DoubleAnimation(0, 420, TimeSpan.FromMilliseconds(240))
        {
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseIn }
        };
        slide.Completed += (_, _) => ConnectionSheetOverlay.Visibility = Visibility.Collapsed;
        SheetTranslate.BeginAnimation(TranslateTransform.YProperty, slide);
    }

    // MARK: - Event Handlers

    private void OnNavClick(object sender, RoutedEventArgs e)
    {
        if (sender is not WpfButton btn || btn.Tag is not string key) return;
        _activeNav = key;
        HomePanel.Visibility = key == "Home" ? Visibility.Visible : Visibility.Collapsed;
        ControlsPanel.Visibility = key == "Controls" ? Visibility.Visible : Visibility.Collapsed;
        DevicePanel.Visibility = key == "Device" ? Visibility.Visible : Visibility.Collapsed;
        SettingsPanel.Visibility = key == "Settings" ? Visibility.Visible : Visibility.Collapsed;
        UpdateNavButtonStyles();
    }

    private void OnOpenConnectionSheetClick(object sender, RoutedEventArgs e) => ShowConnectionSheet();
    private void OnHomeArtworkClick(object sender, MouseButtonEventArgs e) => ShowConnectionSheet();

    private void OnHomeConnectPrimaryClick(object sender, RoutedEventArgs e)
    {
        ShowConnectionSheet();
        if (_controller.ActiveCandidate is { IsConnectable: true, IsConfirmedSamsung: true })
        {
            _ = _controller.ConnectCandidateAsync();
        }
    }

    private void OnSheetScrimClick(object sender, MouseButtonEventArgs e) => HideConnectionSheet(cancelConnect: false);

    private void OnSheetPrimaryClick(object sender, RoutedEventArgs e)
    {
        if (_controller.IsConnected)
        {
            HideConnectionSheet(cancelConnect: false);
        }
        else if (_controller.ConnectionStatus is ConnectionStatusKind.Connecting or ConnectionStatusKind.DiscoveringServices)
        {
            _ = _controller.StartScanningAsync();
        }
        else
        {
            _ = _controller.ConnectCandidateAsync();
        }
    }

    private void OnSheetSecondaryClick(object sender, RoutedEventArgs e)
    {
        if (_controller.IsConnected)
        {
            _ = _controller.DisconnectAsync();
        }
        else
        {
            HideConnectionSheet(cancelConnect: true);
        }
    }

    private void OnAncStrengthChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        if (_suppressUiEvents) return;
        _ = _controller.SetAncStrengthAsync((int)Math.Round(e.NewValue));
    }

    private void OnAncOneEarbudClick(object sender, RoutedEventArgs e) => _ = _controller.SetAncWithOneEarbudAsync(AncOneEarbudToggle.IsChecked == true);

    private void OnAmbientVolumeChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        if (_suppressUiEvents) return;
        _ = _controller.SetAmbientVolumeAsync((AmbientVolumeLevel)(int)Math.Round(e.NewValue));
    }

    private void OnExtraHighAmbientClick(object sender, RoutedEventArgs e) => _ = _controller.SetExtraHighAmbientAsync(ExtraHighAmbientToggle.IsChecked == true);
    private void OnAmbientCallsClick(object sender, RoutedEventArgs e) => _ = _controller.SetAmbientDuringCallsAsync(AmbientCallsToggle.IsChecked == true);
    private void OnVoiceDetectClick(object sender, RoutedEventArgs e) => _ = _controller.SetVoiceDetectAsync(VoiceDetectToggle.IsChecked == true);
    private void OnSirenDetectClick(object sender, RoutedEventArgs e) => _ = _controller.SetSirenDetectAsync(SirenDetectToggle.IsChecked == true);
    private void OnAdaptiveVolumeClick(object sender, RoutedEventArgs e) => _ = _controller.SetAdaptiveVolumeAsync(AdaptiveVolumeToggle.IsChecked == true);
    private void OnPauseRemovedClick(object sender, RoutedEventArgs e) => _ = _controller.SetPauseMediaWhenRemovedAsync(PauseRemovedToggle.IsChecked == true);

    private void OnTouchSettingClick(object sender, RoutedEventArgs e)
    {
        if (_suppressUiEvents) return;
        var tc = _controller.Controls.TouchControls;
        tc.TouchEnabled = TouchMasterToggle.IsChecked == true;
        tc.SingleTap = TouchSingleToggle.IsChecked == true;
        tc.DoubleTap = TouchDoubleToggle.IsChecked == true;
        tc.TripleTap = TouchTripleToggle.IsChecked == true;
        tc.TouchAndHold = TouchHoldToggle.IsChecked == true;
        tc.SwipeVolume = SwipeVolumeToggle.IsChecked == true;
        _ = _controller.ApplyTouchControlsAsync();
    }

    private void OnEdgeDoubleTapClick(object sender, RoutedEventArgs e) => _ = _controller.SetDoubleTapEdgeVolumeAsync(EdgeDoubleTapToggle.IsChecked == true);

    private void OnBladeLightChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_suppressUiEvents || BladeLightCombo.SelectedIndex < 0) return;
        _controller.Controls.TouchControls.BladeLightStyle = (BladeLightStyle)BladeLightCombo.SelectedIndex;
        _ = _controller.ApplyTouchControlsAsync();
    }

    private void OnFindToggleClick(object sender, RoutedEventArgs e)
    {
        if (_controller.Controls.FindIsSearching) _ = _controller.StopFindMyEarbudsAsync();
        else _ = _controller.StartFindMyEarbudsAsync();
    }

    private void OnFindMuteLeftClick(object sender, RoutedEventArgs e) => _ = _controller.ToggleFindMuteAsync(left: true);
    private void OnFindMuteRightClick(object sender, RoutedEventArgs e) => _ = _controller.ToggleFindMuteAsync(left: false);

    private void OnFactoryResetClick(object sender, RoutedEventArgs e)
    {
        var answer = WpfMessageBox.Show(
            this,
            $"Reset {_controller.ActiveModel.GetDisplayName()} to factory defaults? All paired devices and settings stored on the earbuds will be cleared.",
            "Reset Earbuds",
            MessageBoxButton.YesNo,
            MessageBoxImage.Warning);

        if (answer == MessageBoxResult.Yes)
        {
            _ = _controller.PerformFactoryResetAsync();
        }
    }

    private void OnModelProfileChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_suppressUiEvents || ModelProfileCombo.SelectedIndex < 0) return;
        _controller.SelectModelOverride(GalaxyBudsModelCatalog.AllModels[ModelProfileCombo.SelectedIndex]);
    }

    private void OnRefreshTelemetryClick(object sender, RoutedEventArgs e) => _ = _controller.RefreshTelemetryAsync();

    private void OnDeviceConnectToggleClick(object sender, RoutedEventArgs e)
    {
        if (_controller.IsConnected) _ = _controller.DisconnectAsync();
        else ShowConnectionSheet();
    }

    private void OnOpenWindowsBluetoothClick(object sender, RoutedEventArgs e)
    {
        try
        {
            Process.Start(new ProcessStartInfo("ms-settings:bluetooth") { UseShellExecute = true });
        }
        catch { }
    }

    private void OnCopyReportClick(object sender, RoutedEventArgs e)
    {
        try { WpfClipboard.SetText(_controller.BuildDiagnosticReport()); } catch { }
    }

    private void OnExportLogsClick(object sender, RoutedEventArgs e)
    {
        var dialog = new SaveFileDialog
        {
            FileName = $"galaxy-buds-control-log-{DateTime.Now:yyyyMMdd-HHmm}.txt",
            Filter = "Text Files (*.txt)|*.txt"
        };
        if (dialog.ShowDialog(this) == true)
        {
            File.WriteAllText(dialog.FileName, _controller.BuildDiagnosticReport());
        }
    }

    private void OnClearLogsClick(object sender, RoutedEventArgs e) => _controller.ClearLogs();

    private void OnThemeWhiteClick(object sender, RoutedEventArgs e)
    {
        _controller.SetAppearance(AppearanceMode.White);
        ApplyAppearance(AppearanceMode.White);
    }

    private void OnThemeBlackClick(object sender, RoutedEventArgs e)
    {
        _controller.SetAppearance(AppearanceMode.Black);
        ApplyAppearance(AppearanceMode.Black);
    }

    private void OnAutoReconnectClick(object sender, RoutedEventArgs e)
    {
        _controller.Settings.AutoReconnect = AutoReconnectToggle.IsChecked == true;
        _controller.SaveSettings();
    }

    private void OnNotifSettingClick(object sender, RoutedEventArgs e)
    {
        var n = _controller.Settings.Notifications;
        n.Enabled = NotifMasterToggle.IsChecked == true;
        n.OnConnected = NotifConnectedToggle.IsChecked == true;
        n.OnDisconnected = NotifDisconnectedToggle.IsChecked == true;
        n.OnLowBattery = NotifLowBatToggle.IsChecked == true;
        n.OnChargingStarted = NotifChargeStartToggle.IsChecked == true;
        n.OnChargingCompleted = NotifChargeDoneToggle.IsChecked == true;
        _controller.SaveSettings();
    }

    // MARK: - Formatting Helpers

    private string FormatConnectionHeadline() => _controller.ConnectionStatus switch
    {
        ConnectionStatusKind.Connected => "Connected",
        ConnectionStatusKind.Connecting => "Connecting…",
        ConnectionStatusKind.DiscoveringServices => "Preparing Controls…",
        ConnectionStatusKind.Reconnecting => "Reconnecting…",
        ConnectionStatusKind.Scanning => "Searching for Galaxy Buds…",
        ConnectionStatusKind.Discovered => "Earbuds Ready",
        ConnectionStatusKind.BluetoothOff => "Bluetooth Off",
        ConnectionStatusKind.Failed => "Connection Failed",
        _ => "Not Connected"
    };

    private string FormatConnectionDetail() => _controller.ConnectionStatus switch
    {
        ConnectionStatusKind.BluetoothOff => "Turn on Bluetooth in Windows Settings to connect to your Galaxy Buds.",
        ConnectionStatusKind.Connecting or ConnectionStatusKind.DiscoveringServices => "Establishing RFCOMM / BLE link with your earbuds…",
        ConnectionStatusKind.Discovered => "Tap Connect to open the live RFCOMM / BLE control link.",
        _ => "Pair your Galaxy Buds in Windows Settings → Bluetooth & devices, then open the charging case."
    };

    private static string FormatBatterySource(BatterySource src) => src switch
    {
        BatterySource.SamsungProtocol => "Live RFCOMM",
        BatterySource.GattBatteryService => "BLE GATT",
        BatterySource.Advertisement => "BLE Broadcast",
        _ => ""
    };

    private static string FormatListeningModeTitle(ListeningMode mode) => mode switch
    {
        ListeningMode.Off => "Off",
        ListeningMode.Anc => "Active Noise Cancelling",
        ListeningMode.Ambient => "Ambient Sound",
        ListeningMode.Adaptive => "Adaptive",
        _ => mode.ToString()
    };

    private static string FormatEqPreset(EqualizerPreset preset) => preset switch
    {
        EqualizerPreset.BassBoost => "Bass Boost",
        EqualizerPreset.TrebleBoost => "Treble Boost",
        _ => preset.ToString()
    };
}
