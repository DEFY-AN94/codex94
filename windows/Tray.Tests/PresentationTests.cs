using System;
using System.IO;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Codex94.QuotaReader;
using Codex94.Tray;
using Drawing = System.Drawing;

namespace Codex94.TrayTests;

internal static partial class Program
{
    private static void Click(Button button) => button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));

    private static async Task CheckStripAndIcon(string? pictures)
    {
        var clock = new TestClock();
        var q = Report.Example(Start).Quota with { ResetCredits = 3 };
        int calls = 0;
        bool fail = false;
        var session = new UsageSession((_, _, _) =>
        {
            calls++;
            return fail ? Task.FromException<Quota>(new TimeoutException()) : Task.FromResult(q);
        }, clock, false);
        var labels = new Labels(true);
        var panel = new TrayPanel(session, clock, labels, null, () => null)
            { ShowActivated = false, ShowInTaskbar = false, IsHitTestVisible = false, Opacity = 0 };
        var strip = new FloatingStrip(session) { IsHitTestVisible = false, Opacity = 0 };
        int panels = 0, strips = 0;
        using var host = new TrayHost(session, clock, labels, () => { panels++; return panel; }, () => { strips++; return strip; });
        Check(!host.PanelCreated && panels == 0 && strips == 0, "Unrequested panel construction");
        Check(TrayGlyph.Current(session, Start) == null, "Idle tray must show logo");
        host.Open();
        Click(panel.SettingsButton);
        Check(panel.SettingsPage.Content is DisplayOptions, "Settings navigation");
        var options = (DisplayOptions)panel.SettingsPage.Content;
        Capture(panel, pictures, "preferences-zh");
        Click((Button)options.Frequency.Children[3]);
        Click((Button)options.Source.Children[1]);
        Click((Button)options.Appearance.Children[2]);
        Check(session.Settings.Minutes == 15 && session.Settings.Window == TrayWindow.FiveHour &&
              session.Settings.Style == TrayStyle.DualRing && !options.Source.IsEnabled, "Settings controls");
        Click(panel.LanguageButton);
        Capture(panel, pictures, "preferences-en");
        Click(panel.LanguageButton);
        Click((Button)options.Appearance.Children[0]);
        Click((Button)options.Source.Children[0]);
        Click((Button)options.Frequency.Children[2]);
        Click(panel.Primary);
        Click(panel.CadenceButton);
        Check(panel.SettingsPage.Visibility == Visibility.Visible, "Refresh shortcut did not open settings");
        Click(panel.Primary);
        Click(panel.Secondary);
        Click(panel.StripButton);
        await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
        Check(host.StripVisible && strip.Brand.Text == labels.Example && !strip.RefreshButton.IsEnabled &&
              TrayGlyph.Current(session, Start) == null && calls == 0, "Demo escaped to monitor");
        Click(strip.HideButton);
        Click(panel.Primary);
        Check(!panel.IsExample && !host.StripVisible && calls == 0, "Demo dismissal");
        session.Select(Fake);
        await session.ReadOnceAsync();
        Check(TrayGlyph.Current(session, Start)?.Value == 38, "Lowest remaining");
        Capture(panel, pictures, "summary-zh");
        session.Change(session.Settings with { Window = TrayWindow.FiveHour });
        Check(TrayGlyph.Current(session, Start)?.Value == 76, "Pinned 5h");
        session.Change(session.Settings with { Style = TrayStyle.DualRing });
        Check(TrayGlyph.Current(session, Start) is { Value: 76, Inner: 38 }, "Dual order");
        Check(session.Last?.Select(TrayWindow.Auto, Start.AddHours(3)).Percent == 38, "Ignore reset window");
        Check(session.Last?.Select(TrayWindow.FiveHour, Start.AddHours(3)).Percent == null, "Pinned expired");
        Check(TrayGlyph.Current(session, Start.AddDays(8))?.Value == null, "Hide fully expired");
        Check(new Report(new(new(300, 30, null), new(10080, 30, null), false, null), Start)
              .Select(TrayWindow.Auto, Start).Window == TrayWindow.FiveHour, "Tied windows");
        session.Change(session.Settings with { Style = TrayStyle.Number });
        host.ToggleStrip();
        await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
        Check(panels == 1 && strips == 1 && strip.Topmost && strip.Width == 680 && calls == 1, "Shared strip");
        CaptureStrip(strip, pictures, "strip-both-zh");
        Click(strip.ExpandButton);
        Check(strip.Expanded && strip.Height == 132 && strip.DetailText.Text.Contains('3'), "Strip expansion");
        CaptureStrip(strip, pictures, "strip-both-expanded-zh");
        Click(strip.PinButton);
        Check(!strip.Topmost && !session.Settings.Pinned && calls == 1, "Pin changed quota");
        fail = true;
        Click(strip.RefreshButton);
        Check(calls == 2 && session.Cached(Start) && TrayGlyph.Current(session, Start) is { Cached: true, Value: 76 } &&
              panel.Feedback.Text != "" && strip.Age.Text.Contains(labels.Cached), "Shared cached state");
        Capture(panel, pictures, "cached-zh");
        fail = false;
        q = new(null, new QuotaWindow(10080, 0, Start.AddDays(3)), false, false, 0);
        Click(strip.RefreshButton);
        await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
        Check(calls == 3 && strip.Width == 480 && strip.Week.Amount.Text == "0%" && !strip.Five.IsVisible, "Weekly only");
        Check(session.Settings.Window == TrayWindow.Auto && TrayGlyph.Current(session, Start)?.Value == 0, "Missing pin fallback");
        CaptureStrip(strip, pictures, "strip-weekly-zh");
        Click(panel.LanguageButton);
        CaptureStrip(strip, pictures, "strip-weekly-en");
        Check(strip.Week.Title.Text == "Weekly" && panel.Text == new Labels(false), "Shared locale");
        Click(strip.HideButton);
        Click(panel.StripButton);
        Click(strip.OpenButton);
        Check(calls == 3 && panels == 1 && strips == 1, "Strip actions read or recreated");
        panel.Forget();
        Check(TrayGlyph.Current(session, Start) == null && strip.Week.Amount.Text == "—", "Clear connection failed");
        CaptureStrip(strip, pictures, "strip-empty-en");
        Click(strip.HideButton);
        Check(!host.StripVisible, "Hide strip");
        await panel.StopAsync();
        panel.Close();

        foreach (var area in new[] { new Drawing.Rectangle(-1920, -240, 1920, 1040), new Drawing.Rectangle(0, 0, 320, 600) })
        foreach (var anchor in new Anchor?[] { null, new(-10000, 9000), new(1880, 1040) })
        foreach (double dpi in new[] { 1, 1.25, 1.5, 2 })
        {
            var box = PanelPlacement.Fit(area, anchor, 680, 132, dpi);
            Check(area.Contains(box) && box.Width > 0 && box.Height > 0, "Floating monitor bounds");
        }
        CheckIcons(pictures);
    }

    private static void CaptureStrip(FloatingStrip strip, string? dir, string name)
    {
        strip.UpdateLayout();
        var view = strip.Card;
        Check(view.ActualWidth == view.Width && view.ActualHeight == (strip.Expanded ? 132 : 90),
              $"Bad strip size {view.ActualWidth} x {view.ActualHeight}");
        if (dir == null) return;
        var bitmap = new RenderTargetBitmap((int)view.ActualWidth * 2, (int)view.ActualHeight * 2, 192, 192, PixelFormats.Pbgra32);
        bitmap.Render(view);
        var encoder = new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(bitmap));
        using var file = File.Open(Path.Combine(dir, name + ".png"), FileMode.CreateNew);
        encoder.Save(file);
    }

    private static void CheckIcons(string? pictures)
    {
        int?[] values = [0, 7, 19, 20, 38, 50, 76, 99, 100, null];
        using var sheet = new Drawing.Bitmap(values.Length * 72, 4 * 72);
        using var g = Drawing.Graphics.FromImage(sheet);
        g.Clear(Drawing.Color.FromArgb(28, 32, 40));
        for (int j = 0; j < 4; j++)
        for (int i = 0; i < values.Length; i++)
        {
            var glyph = new TrayGlyph(j < 2 ? TrayStyle.Number : j == 2 ? TrayStyle.Ring : TrayStyle.DualRing,
                values[i], j == 3 ? 36 : null, j == 1 && i%2 == 0, j == 1 && i%2 == 1);
            using var ico = glyph.ToIcon();
            using var decoded = ico.ToBitmap();
            Check(ico.Width == 32 && ico.Height == 32 && decoded.GetPixel(16, 16).A != 0, "Icon conversion");
            g.DrawImage(decoded, i * 72 + 8, j * 72 + 3, 48, 48);
            g.DrawImage(decoded, i * 72 + 24, j * 72 + 53, 16, 16);
        }
        if (pictures != null) sheet.Save(Path.Combine(pictures, "tray-icons.png"), Drawing.Imaging.ImageFormat.Png);
    }
}
