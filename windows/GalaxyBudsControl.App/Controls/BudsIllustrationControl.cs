using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Shapes;
using GalaxyBudsControl.Core.Models;
using MediaBrush = System.Windows.Media.Brush;
using MediaPoint = System.Windows.Point;
using MediaColor = System.Windows.Media.Color;

namespace GalaxyBudsControl.App.Controls;

/// <summary>
/// Procedural monochrome vector artwork rendering Samsung Galaxy Buds Pebble (Buds Pro/2/2 Pro/FE/Core)
/// and Blade-Stem (Buds3/3 Pro/3 FE/4/4 Pro) designs with animated opening charging case.
/// </summary>
public sealed class BudsIllustrationControl : Canvas
{
    private BudsFormFactor _formFactor = BudsFormFactor.Pebble;
    private bool _showCase;
    private bool _isConnected;
    private bool _hasBladeLight;
    private double _lidOpenProgress = 1.0;

    public BudsIllustrationControl()
    {
        Width = 240;
        Height = 160;
        SnapsToDevicePixels = false;
        Loaded += (_, _) => Redraw();
    }

    public void UpdateVisuals(BudsFormFactor formFactor, bool showCase, bool isConnected, bool hasBladeLight, bool animateLid = false)
    {
        _formFactor = formFactor;
        _showCase = showCase;
        _isConnected = isConnected;
        _hasBladeLight = hasBladeLight;

        if (animateLid && showCase)
        {
            _lidOpenProgress = 0.0;
            Redraw();
            var anim = new DoubleAnimation(0.0, 1.0, TimeSpan.FromMilliseconds(520))
            {
                EasingFunction = new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = 0.25 }
            };
            var timer = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromMilliseconds(16) };
            var start = DateTime.UtcNow;
            timer.Tick += (_, _) =>
            {
                double t = Math.Clamp((DateTime.UtcNow - start).TotalMilliseconds / 520.0, 0.0, 1.0);
                // Smooth cubic ease-out
                _lidOpenProgress = 1.0 - Math.Pow(1.0 - t, 3.0);
                Redraw();
                if (t >= 1.0) timer.Stop();
            };
            timer.Start();
            _ = anim;
        }
        else
        {
            _lidOpenProgress = 1.0;
            Redraw();
        }
    }

    public void Redraw()
    {
        Children.Clear();

        var primary = TryFindResource("PrimaryBrush") as MediaBrush ?? System.Windows.Media.Brushes.Black;
        var secondary = TryFindResource("SecondaryBrush") as MediaBrush ?? System.Windows.Media.Brushes.Gray;
        var bg = TryFindResource("BgBrush") as MediaBrush ?? System.Windows.Media.Brushes.White;
        var hairline = TryFindResource("HairlineBrush") as MediaBrush ?? System.Windows.Media.Brushes.LightGray;
        var check = TryFindResource("CheckmarkBrush") as MediaBrush ?? System.Windows.Media.Brushes.Green;

        if (_showCase)
        {
            DrawOpeningCase(primary, secondary, bg, hairline, check);
        }
        else
        {
            DrawFloatingPair(primary, secondary, bg, hairline);
        }
    }

    private void DrawFloatingPair(MediaBrush primary, MediaBrush secondary, MediaBrush bg, MediaBrush hairline)
    {
        if (_formFactor == BudsFormFactor.Pebble)
        {
            // Left Pebble
            DrawPebbleEarbud(54, 34, primary, bg, secondary, flip: false);
            // Right Pebble
            DrawPebbleEarbud(130, 34, primary, bg, secondary, flip: true);
        }
        else
        {
            // Left Blade-Stem (Buds3 / Buds4)
            DrawBladeEarbud(64, 24, primary, bg, secondary, hairline, flip: false);
            // Right Blade-Stem
            DrawBladeEarbud(136, 24, primary, bg, secondary, hairline, flip: true);
        }
    }

    private void DrawOpeningCase(MediaBrush primary, MediaBrush secondary, MediaBrush bg, MediaBrush hairline, MediaBrush check)
    {
        double lidLift = 26.0 * _lidOpenProgress;
        double caseLeft = _formFactor == BudsFormFactor.Pebble ? 62 : 76;
        double caseWidth = _formFactor == BudsFormFactor.Pebble ? 116 : 88;
        double caseTop = 64;
        double caseHeight = _formFactor == BudsFormFactor.Pebble ? 74 : 84;

        // Upper lid (opens upward smoothly)
        var lid = new System.Windows.Shapes.Rectangle
        {
            Width = caseWidth,
            Height = 32,
            RadiusX = 16,
            RadiusY = 16,
            Fill = bg,
            Stroke = primary,
            StrokeThickness = 1.6
        };
        SetLeft(lid, caseLeft);
        SetTop(lid, caseTop - 16 - lidLift);
        Children.Add(lid);

        // Earbuds emerging slightly as lid opens
        double budY = caseTop - 8 - (lidLift * 0.45);
        if (_formFactor == BudsFormFactor.Pebble)
        {
            DrawMiniPebble(caseLeft + 24, budY, primary, bg);
            DrawMiniPebble(caseLeft + caseWidth - 46, budY, primary, bg);
        }
        else
        {
            DrawMiniBlade(caseLeft + 22, budY - 4, primary, bg);
            DrawMiniBlade(caseLeft + caseWidth - 36, budY - 4, primary, bg);
        }

        // Lower case shell
        var baseRect = new System.Windows.Shapes.Rectangle
        {
            Width = caseWidth,
            Height = caseHeight,
            RadiusX = 20,
            RadiusY = 20,
            Fill = bg,
            Stroke = primary,
            StrokeThickness = 1.8
        };
        SetLeft(baseRect, caseLeft);
        SetTop(baseRect, caseTop);
        Children.Add(baseRect);

        // Subtle front lip notch
        var notch = new System.Windows.Shapes.Rectangle
        {
            Width = 28,
            Height = 3,
            RadiusX = 1.5,
            RadiusY = 1.5,
            Fill = hairline
        };
        SetLeft(notch, caseLeft + (caseWidth - 28) / 2);
        SetTop(notch, caseTop + 10);
        Children.Add(notch);

        // Front status LED dot
        var led = new Ellipse
        {
            Width = 6,
            Height = 6,
            Fill = _isConnected ? check : secondary
        };
        SetLeft(led, caseLeft + (caseWidth - 6) / 2);
        SetTop(led, caseTop + 26);
        Children.Add(led);
    }

    private void DrawPebbleEarbud(double x, double y, MediaBrush primary, MediaBrush bg, MediaBrush secondary, bool flip)
    {
        var body = new Ellipse
        {
            Width = 56,
            Height = 72,
            Fill = primary,
            Stroke = primary,
            StrokeThickness = 1.5
        };
        SetLeft(body, x);
        SetTop(body, y);
        Children.Add(body);

        var acousticMesh = new Ellipse
        {
            Width = 14,
            Height = 20,
            Fill = bg,
            Opacity = 0.22
        };
        SetLeft(acousticMesh, flip ? x + 14 : x + 28);
        SetTop(acousticMesh, y + 18);
        Children.Add(acousticMesh);

        var tip = new Ellipse
        {
            Width = 22,
            Height = 16,
            Fill = bg,
            Stroke = primary,
            StrokeThickness = 1.5
        };
        SetLeft(tip, flip ? x - 6 : x + 40);
        SetTop(tip, y + 36);
        Children.Add(tip);

        var micDot = new Ellipse
        {
            Width = 4,
            Height = 4,
            Fill = bg
        };
        SetLeft(micDot, x + 26);
        SetTop(micDot, y + 54);
        Children.Add(micDot);
        _ = secondary;
    }

    private void DrawBladeEarbud(double x, double y, MediaBrush primary, MediaBrush bg, MediaBrush secondary, MediaBrush hairline, bool flip)
    {
        // Sculpted earbud head
        var head = new Ellipse
        {
            Width = 34,
            Height = 32,
            Fill = primary
        };
        SetLeft(head, flip ? x - 8 : x + 6);
        SetTop(head, y);
        Children.Add(head);

        // Angular blade stem
        var stem = new System.Windows.Shapes.Rectangle
        {
            Width = 11,
            Height = 84,
            RadiusX = 5,
            RadiusY = 5,
            Fill = primary
        };
        SetLeft(stem, x + 12);
        SetTop(stem, y + 18);
        Children.Add(stem);

        // Signature monochrome Blade Light accent strip on Buds3 Pro
        if (_hasBladeLight)
        {
            var bladeStrip = new System.Windows.Shapes.Rectangle
            {
                Width = 2.5,
                Height = 52,
                RadiusX = 1.2,
                RadiusY = 1.2,
                Fill = bg,
                Opacity = _isConnected ? 0.92 : 0.35
            };
            SetLeft(bladeStrip, x + 16.25);
            SetTop(bladeStrip, y + 34);
            Children.Add(bladeStrip);
        }

        _ = secondary;
        _ = hairline;
    }

    private void DrawMiniPebble(double x, double y, MediaBrush primary, MediaBrush bg)
    {
        var e = new Ellipse { Width = 22, Height = 26, Fill = primary, Stroke = bg, StrokeThickness = 1 };
        SetLeft(e, x);
        SetTop(e, y);
        Children.Add(e);
    }

    private void DrawMiniBlade(double x, double y, MediaBrush primary, MediaBrush bg)
    {
        var head = new Ellipse { Width = 14, Height = 14, Fill = primary, Stroke = bg, StrokeThickness = 1 };
        SetLeft(head, x);
        SetTop(head, y);
        Children.Add(head);

        var stem = new System.Windows.Shapes.Rectangle { Width = 6, Height = 24, RadiusX = 3, RadiusY = 3, Fill = primary };
        SetLeft(stem, x + 4);
        SetTop(stem, y + 10);
        Children.Add(stem);
    }
}
