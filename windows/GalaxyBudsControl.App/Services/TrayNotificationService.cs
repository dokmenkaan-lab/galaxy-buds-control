using System.Drawing;
using System.IO;
using System.Windows.Forms;
using GalaxyBudsControl.Core.Models;
using GalaxyBudsControl.Core.Services;

namespace GalaxyBudsControl.App.Services;

/// <summary>Native Windows System Tray icon, quick ANC menu, and desktop notifications.</summary>
public sealed class TrayNotificationService : IDesktopNotificationService, IDisposable
{
    private readonly NotifyIcon _notifyIcon;
    private readonly ToolStripMenuItem _statusItem;
    private readonly ToolStripMenuItem _batteryItem;

    public event Action? OpenRequested;
    public event Action<ListeningMode>? ListeningModeRequested;
    public event Action? ExitRequested;

    public TrayNotificationService()
    {
        Icon icon;
        try
        {
            var streamInfo = System.Windows.Application.GetResourceStream(new Uri("pack://application:,,,/Assets/AppIcon.ico"));
            icon = streamInfo is not null ? new Icon(streamInfo.Stream) : SystemIcons.Application;
        }
        catch
        {
            icon = SystemIcons.Application;
        }

        _statusItem = new ToolStripMenuItem("Galaxy Buds Control") { Enabled = false };
        _batteryItem = new ToolStripMenuItem("Not Connected") { Enabled = false };

        var menu = new ContextMenuStrip();
        menu.Items.Add(_statusItem);
        menu.Items.Add(_batteryItem);
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("Active Noise Cancelling", null, (_, _) => ListeningModeRequested?.Invoke(ListeningMode.Anc));
        menu.Items.Add("Ambient Sound", null, (_, _) => ListeningModeRequested?.Invoke(ListeningMode.Ambient));
        menu.Items.Add("Adaptive Mode", null, (_, _) => ListeningModeRequested?.Invoke(ListeningMode.Adaptive));
        menu.Items.Add("Noise Control Off", null, (_, _) => ListeningModeRequested?.Invoke(ListeningMode.Off));
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("Open Window", null, (_, _) => OpenRequested?.Invoke());
        menu.Items.Add("Quit", null, (_, _) => ExitRequested?.Invoke());

        _notifyIcon = new NotifyIcon
        {
            Icon = icon,
            Text = "Galaxy Buds Control",
            ContextMenuStrip = menu,
            Visible = true
        };
        _notifyIcon.DoubleClick += (_, _) => OpenRequested?.Invoke();
    }

    public void UpdateSummary(string deviceName, bool isConnected, BudsBatteryState battery)
    {
        _statusItem.Text = isConnected ? $"{deviceName} · Connected" : deviceName;
        _batteryItem.Text = battery.HasAnyReading
            ? $"L {battery.Left.FormattedPercentage}  ·  R {battery.Right.FormattedPercentage}  ·  Case {battery.ChargingCase.FormattedPercentage}"
            : (isConnected ? "Connected" : "Not Connected");

        var tooltip = isConnected && battery.HasAnyReading
            ? $"{deviceName}: L {battery.Left.FormattedPercentage} R {battery.Right.FormattedPercentage}"
            : $"Galaxy Buds Control — {(isConnected ? "Connected" : "Idle")}";
        _notifyIcon.Text = tooltip.Length > 63 ? tooltip[..63] : tooltip;
    }

    public void Notify(string title, string message)
    {
        try
        {
            _notifyIcon.ShowBalloonTip(3500, title, message, ToolTipIcon.None);
        }
        catch { }
    }

    public void Dispose()
    {
        _notifyIcon.Visible = false;
        _notifyIcon.Dispose();
    }
}
