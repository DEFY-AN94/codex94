using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.Runtime.InteropServices;
using Codex94.QuotaReader;

namespace Codex94.Tray;

// A value key keeps a steady reading from allocating a new HICON on each tick.
internal readonly record struct TrayGlyph(TrayStyle Style, int? Value, int? Inner, bool Cached, bool Busy)
{
    internal static TrayGlyph? Current(UsageSession session, DateTimeOffset now)
    {
        if (session.Last is not { } report)
            return session.IsBusy || session.Error != Issue.None
                ? new(TrayStyle.Number, null, null, false, session.IsBusy) : null;
        var prefs = session.Settings;
        int? value = report.Select(prefs.Window, now).Percent;
        int? inner = null;
        if (prefs.Style == TrayStyle.DualRing)
        {
            var five = Report.Remaining(report.Quota.FiveHour, now);
            var week = Report.Remaining(report.Quota.Weekly, now);
            value = five ?? week;
            inner = five != null ? week : null;
        }
        return new(prefs.Style, value, inner, session.Cached(now), session.IsBusy);
    }

    private static Color ColorFor(int? percent) => percent switch
    {
        null => Color.FromArgb(182, 195, 210),
        >= 50 => Color.FromArgb(99, 239, 170),
        >= 20 => Color.FromArgb(255, 198, 83),
        _ => Color.FromArgb(255, 129, 110)
    };

    internal Bitmap Draw(int size)
    {
        var bitmap = new Bitmap(size, size, PixelFormat.Format32bppArgb);
        using var g = Graphics.FromImage(bitmap);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.PixelOffsetMode = PixelOffsetMode.HighQuality;
        g.ScaleTransform(size / 16f, size / 16f);
        using var ink = new SolidBrush(Color.FromArgb(13, 22, 29));
        using var tone = new SolidBrush(Cached ? ColorFor(null) : ColorFor(Value));
        bool mark = Busy || Cached;
        if (Style == TrayStyle.Number || Value == null)
        {
            using var tile = new GraphicsPath();
            tile.AddArc(0, 0, 6, 6, 180, 90);
            tile.AddArc(10, 0, 6, 6, 270, 90);
            tile.AddArc(10, 10, 6, 6, 0, 90);
            tile.AddArc(0, 10, 6, 6, 90, 90);
            tile.CloseFigure();
            g.FillPath(tone, tile);
            string label = Value?.ToString(CultureInfo.InvariantCulture) ?? "–";
            using var digits = new GraphicsPath();
            using var font = new FontFamily("Segoe UI");
            using var format = StringFormat.GenericTypographic;
            digits.AddString(label, font, (int)FontStyle.Bold, 24f, PointF.Empty, format);
            var bounds = digits.GetBounds();
            float height = label == "–" ? 2 : mark ? 9.5f : 11;
            float width = label.Length == 3 ? 14.5f : label.Length == 2 ? 13.6f : 8.2f;
            float x = width / bounds.Width, y = height / bounds.Height;
            using var map = new Matrix(x, 0, 0, y, 8 - width / 2 - bounds.X*x,
                (mark ? 6.5f : 8) - height / 2 - bounds.Y*y);
            digits.Transform(map);
            g.FillPath(ink, digits);
        }
        else
        {
            g.FillEllipse(ink, 0, 0, 16, 16);
            void Ring(int percent, float radius, float weight, Color color)
            {
                var rect = new RectangleF(8-radius, 8-radius, radius*2, radius*2);
                using var track = new Pen(Color.FromArgb(82, 94, 103), weight);
                using var fill = new Pen(color, weight);
                g.DrawEllipse(track, rect);
                if (percent > 0) g.DrawArc(fill, rect, -90, percent * 3.6f);
                else
                {
                    using var zero = new SolidBrush(color);
                    g.FillEllipse(zero, 6.8f, 7 - radius, 2.4f, 2.4f);
                }
            }
            Ring(Value.Value, Inner == null ? 6.1f : 6.5f, Inner == null ? 2.8f : 2.2f, tone.Color);
            if (Inner is int inner) Ring(inner, 3.4f, 2, Cached ? ColorFor(null) : ColorFor(inner));
        }
        if (mark)
        {
            using var color = new SolidBrush(Busy ? Color.FromArgb(71, 175, 255) : Color.FromArgb(255, 186, 52));
            g.FillRectangle(ink, 2, 12, 12, 4);
            g.FillRectangle(color, 3, 13, 10, 2);
        }
        return bitmap;
    }

    [DllImport("user32.dll")]
    private static extern bool DestroyIcon(IntPtr handle);

    internal Icon ToIcon()
    {
        using var image = Draw(32);
        IntPtr handle = image.GetHicon();
        try
        {
            using var borrowed = Icon.FromHandle(handle);
            return (Icon)borrowed.Clone();
        }
        finally { DestroyIcon(handle); }
    }
}
