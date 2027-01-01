using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;

namespace Codex94.Tray;

internal static class PanelPlacement
{
    // Screen.WorkingArea and SetWindowPos use device pixels, even on monitors
    // with a negative origin. WPF layout values are device-independent.
    [DllImport("user32.dll")]
    private static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int cx, int cy, uint flags);

    internal static System.Drawing.Point Corner(Rectangle area, int width, int height, int gap) =>
        new(Math.Max(area.Left, area.Right - width - gap), Math.Max(area.Top, area.Bottom - height - gap));

    internal static Rectangle Fit(Rectangle area, Anchor? saved, double width, double height, double dpi)
    {
        int padding = Math.Min((int)Math.Round(12 * dpi), Math.Min(area.Width, area.Height) / 4);
        var inner = Rectangle.Inflate(area, -padding, -padding);
        double factor = Math.Min(dpi, Math.Min(inner.Width / width, inner.Height / height));
        int w = Math.Max(1, (int)Math.Floor(width * factor));
        int h = Math.Max(1, (int)Math.Floor(height * factor));
        return new Rectangle(Math.Clamp(saved?.X ?? inner.Right - w, inner.Left, inner.Right - w),
                             Math.Clamp(saved?.Y ?? inner.Top, inner.Top, inner.Bottom - h), w, h);
    }

    internal static void PlaceStrip(Window strip, Anchor? saved, double width, double height)
    {
        var at = saved is { } p ? new System.Drawing.Point(p.X, p.Y) : System.Windows.Forms.Cursor.Position;
        var monitor = System.Windows.Forms.Screen.FromPoint(at);
        var dpi = VisualTreeHelper.GetDpi(strip);
        var target = Fit(monitor.WorkingArea, saved, width, height, dpi.DpiScaleX);
        strip.Width = target.Width / dpi.DpiScaleX;
        strip.Height = target.Height / dpi.DpiScaleY;
        var hwnd = new WindowInteropHelper(strip).Handle;
        if (hwnd != IntPtr.Zero) SetWindowPos(hwnd, IntPtr.Zero, target.Left, target.Top, 0, 0, 1 | 4 | 16);
    }

    internal static void Position(Window panel, Rectangle area)
    {
        var dpi = VisualTreeHelper.GetDpi(panel);
        int gap = (int)Math.Round(12 * dpi.DpiScaleX);
        panel.MaxWidth = Math.Max(1, area.Width - 2 * gap) / dpi.DpiScaleX;
        panel.MaxHeight = Math.Max(1, area.Height - 2 * gap) / dpi.DpiScaleY;
        var point = Corner(area, (int)Math.Ceiling(panel.ActualWidth * dpi.DpiScaleX),
                           (int)Math.Ceiling(panel.ActualHeight * dpi.DpiScaleY), gap);
        const uint noSize = 1, noZOrder = 4, noActivate = 16;
        SetWindowPos(new WindowInteropHelper(panel).Handle, IntPtr.Zero, point.X, point.Y, 0, 0,
                     noSize | noZOrder | noActivate);
    }
}
