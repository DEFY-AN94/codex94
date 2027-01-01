using System;
using System.Windows;
using System.Windows.Media;

namespace Codex94.Tray;

// Match the 4.4.0 Orbit ordering and 50 / 20 percent color thresholds.
// With only one reported window it occupies the outer ring.
internal sealed class OrbitMeter : FrameworkElement
{
    private static readonly Brush Track = Solid(49, 57, 65);
    private static readonly Brush Healthy = Solid(99, 239, 170);
    private static readonly Brush Warning = Solid(255, 198, 83);
    private static readonly Brush Low = Solid(255, 129, 110);
    private static readonly Brush Neutral = Solid(180, 193, 207);
    private int? outer, inner;
    private bool paired;

    private static Brush Solid(byte r, byte g, byte b)
    {
        var brush = new SolidColorBrush(Color.FromRgb(r, g, b));
        brush.Freeze();
        return brush;
    }

    internal static Brush ColorFor(int? remaining) => remaining switch
    {
        null => Neutral,
        >= 50 => Healthy,
        >= 20 => Warning,
        _ => Low
    };

    internal void Set(int? first, int? second, bool both)
    {
        if ((outer, inner, paired) == (first, second, both)) return;
        (outer, inner, paired) = (first, second, both);
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext dc)
    {
        var center = new Point(RenderSize.Width / 2, RenderSize.Height / 2);
        double radius = Math.Min(center.X, center.Y) - 7;
        if (radius < 22) return;
        Draw(radius, outer);
        if (paired) Draw(radius - 17, inner);

        void Draw(double r, int? remaining)
        {
            var pen = new Pen(ColorFor(remaining), 11) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
            dc.DrawEllipse(null, remaining == 100 ? pen : new Pen(Track, 11), center, r, r);
            if (remaining is not (> 0 and < 100)) return;
            double angle = remaining.Value * Math.PI / 50;
            var end = new Point(center.X + r * Math.Sin(angle), center.Y - r * Math.Cos(angle));
            var path = new StreamGeometry();
            using (var g = path.Open())
            {
                g.BeginFigure(new Point(center.X, center.Y - r), false, false);
                g.ArcTo(end, new Size(r, r), 0, remaining > 50, SweepDirection.Clockwise, true, false);
            }
            dc.DrawGeometry(null, pen, path);
        }
    }
}
