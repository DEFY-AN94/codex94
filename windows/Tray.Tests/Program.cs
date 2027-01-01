using System;
using System.IO;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Codex94.QuotaReader;
using Codex94.Tray;
using Forms = System.Windows.Forms;

namespace Codex94.TrayTests;

internal static partial class Program
{
    private static int assertions;
    private static readonly DateTimeOffset Start = new(2026, 12, 31, 6, 0, 0, TimeSpan.Zero);
    private static readonly string Home = Path.Combine(AppContext.BaseDirectory, "Synthetic 中文 home");
    private static readonly string Marker = Path.Combine(Home, "requests");
    private static readonly string Scenario = Path.Combine(Home, "scenario");
    private static readonly string Fake = Path.Combine(AppContext.BaseDirectory, "codex.exe");
    private const string Private = "synthetic-private-value";

    [STAThread]
    private static int Main(string[] args)
    {
        if (args is ["--version"] or ["-s", "read-only", "-a", "never", "app-server"]) return FakeServer(args);
        if (args is not ([] or ["--render", _])) return 2;
        if (Path.Exists(Fake) || Path.Exists(Home)) throw new InvalidOperationException("Run from an isolated output directory.");
        string? pictures = args.Length == 2 ? args[1] : null;
        if (pictures != null) Directory.CreateDirectory(pictures);
        File.Copy(Environment.ProcessPath!, Fake, overwrite: false);
        try
        {
            Directory.CreateDirectory(Home);
            Environment.SetEnvironmentVariable("CODEX_HOME", Home);
            RenderOptions.ProcessRenderMode = RenderMode.SoftwareOnly;
            var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
            app.Startup += async (_, _) =>
            {
                try
                {
                    await CheckSession();
                    await CheckPanel(pictures);
                    await CheckTray();
                    await CheckDaily(pictures);
                    Console.WriteLine($"PASS · {assertions} assertions · Windows tray, WPF and synthetic CLI");
                    app.Shutdown(0);
                }
                catch (Exception ex)
                {
                    Console.Error.WriteLine(ex);
                    app.Shutdown(1);
                }
            };
            return app.Run();
        }
        finally
        {
            File.Delete(Fake);
            File.Delete(Marker);
            File.Delete(Scenario);
            Directory.Delete(Home);
        }
    }

    private static void Check(bool value, string name)
    {
        if (!value) throw new InvalidOperationException(name);
        assertions++;
    }

    private static async Task CheckSession()
    {
        var clock = new TestClock();
        int calls = 0;
        var wait = new TaskCompletionSource<Quota>(TaskCreationOptions.RunContinuationsAsynchronously);
        var session = new UsageSession((_, optedIn, _) =>
        {
            Check(optedIn, "Missing explicit custom home");
            calls++;
            return wait.Task;
        }, clock, true);
        await session.ReadOnceAsync();
        Check(calls == 0, "Startup read");
        session.Select("codex.cmd");
        Check(!session.CanRead && session.Error == Issue.Executable, "Script accepted");
        session.Select(Fake);
        await session.ReadOnceAsync();
        Check(!session.CanRead && calls == 0, "Implicit custom home");
        session.ConfirmHome(true);
        var read = session.ReadOnceAsync();
        await session.ReadOnceAsync();
        session.Select(null);
        session.ConfirmHome(false);
        Check(session.IsBusy && session.UseCurrentHome && session.Executable == Fake && calls == 1, "Duplicate or mutable request");
        session.Cancel();
        await session.ReadOnceAsync();
        Check(calls == 1 && session.IsBusy, "Read during teardown");
        wait.SetResult(Report.Example(Start).Quota);
        await read;
        Check(session.Last == null && session.Error == Issue.Cancelled && !session.IsBusy, "Late response after cancellation");
        await session.ReadOnceAsync();
        Check(calls == 2 && session.Last?.ReadAt == Start && session.Error == Issue.None, "Explicit retry");
        session.ConfirmHome(false);
        Check(session.Last == null && !session.CanRead, "Consent removal must clear data");
        session.ConfirmHome(true);
        session.Select(Fake);
        Check(!session.UseCurrentHome, "Changed executable inherits consent");

        var report = Report.Example(Start);
        Check(report.NextDisplayChange(Start, true) == TimeSpan.FromMinutes(1), "Unexpected sub-minute redraw");
        Check(report.NextDisplayChange(Start.AddSeconds(55), true) == TimeSpan.FromSeconds(5), "Countdown boundary");
        Check(report.NextDisplayChange(Start.AddSeconds(55), false) == TimeSpan.FromMinutes(1), "Hidden panel repaint");
        Check(report.NextDisplayChange(Start.AddSeconds(599), false) == TimeSpan.FromSeconds(1), "Stale tooltip boundary");
        Check(report.NextDisplayChange(Start.AddMinutes(142).AddSeconds(-1), false) == TimeSpan.FromSeconds(1),
              "Reset must expire while hidden");
        Check(!report.IsOld(Start.AddSeconds(599)) && report.IsOld(Start.AddMinutes(10)), "Old report boundary");
        Check(report.IsOld(Start.AddSeconds(-1)), "Clock rollback");
        Check(Report.Remaining(new(300, 0, null), Start) == 0, "True zero with no reset");
        Check(Report.Remaining(new(300, 100, Start), Start) == null, "Reset boundary");
        Check(Report.Remaining(new(300, 27, Start.AddTicks(1)), Start) == 27, "Before reset");
        Check(Report.Remaining(null, Start) == null, "Missing window");
        Check(OrbitMeter.ColorFor(20) == OrbitMeter.ColorFor(49) && OrbitMeter.ColorFor(50) != OrbitMeter.ColorFor(49)
              && OrbitMeter.ColorFor(19) != OrbitMeter.ColorFor(20), "Meter thresholds");
        var area = new System.Drawing.Rectangle(-1920, -120, 1920, 1040);
        var corner = PanelPlacement.Corner(area, 620, 510, 15);
        Check(corner.X == -635 && corner.Y == 395, "Mixed monitor origin");
        Check(PanelPlacement.Corner(area, 2000, 1200, 20) == area.Location, "Constrained desktop");
        foreach (bool chinese in new[] { true, false })
        {
            var text = new Labels(chinese);
            foreach (var issue in Enum.GetValues<Issue>())
                Check((issue == Issue.None) == string.IsNullOrWhiteSpace(text.Explain(issue)), "Untranslated issue");
        }
    }

    private static async Task CheckPanel(string? pictures)
    {
        var clock = new TestClock();
        var session = new UsageSession((path, used, ct) =>
            Task.Run(() => QuotaClient.ReadOnceAsync(path, used, ct), ct), clock, true);
        int lookups = 0;
        var panel = new TrayPanel(session, clock, new Labels(true), @"D:\Demo\Codex",
                                  () => ++lookups == 1 ? null : Fake);
        void Click(Button button)
        {
            Check(button.IsEnabled && button.Visibility == Visibility.Visible, "Button unavailable " + button.Name);
            button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        }

        Check(!panel.Primary.IsEnabled && panel.HomeSection.Visibility == Visibility.Visible, "Initial opt-in");
        Capture(panel, pictures, "setup-zh");
        // Windows compares these two filenames case-insensitively. Use real
        // apphosts of both subsystem types, never execute the graphical one.
        var graphical = Path.Combine(Home, "Codex.exe");
        File.Copy(Path.Combine(AppContext.BaseDirectory, "Codex94.exe"), graphical);
        try
        {
            session.Select(graphical.ToLowerInvariant());
            panel.RenderPanel();
            Check(session.Error == Issue.GraphicalApp && session.Executable == null, "GUI accepted as CLI");
            Check(!panel.Primary.IsEnabled && panel.Feedback.Text.Contains(@"app\resources\codex.exe"),
                  "Missing recovery for a desktop executable");
            Capture(panel, pictures, "wrong-exe-zh");
            Check(QuotaClient.InspectExecutable(graphical) == ExecutableKind.GraphicalApp, "Wrong PE classification");
            Check(!File.Exists(Marker), "Selection ran the CLI");
            panel.Forget();
        }
        finally { File.Delete(graphical); }
        Click(panel.Secondary);
        Check(panel.IsExample && panel.FiveLine.Value.Text == "76%" && panel.WeekLine.Value.Text == "38%", "Demo projection");
        Capture(panel, pictures, "demo-zh");
        Click(panel.LanguageButton);
        Check(panel.BadgeLabel.Text == "Demo data" && panel.IsExample, "Demo language switch");
        Capture(panel, pictures, "demo-en");
        Click(panel.Secondary);
        Check(panel.FiveLine.Visibility == Visibility.Collapsed && panel.WeekLine.Value.Text == "38%", "Weekly demo");
        Capture(panel, pictures, "demo-weekly-en");
        Click(panel.Primary);
        Check(session.Last == null && !panel.IsExample && !File.Exists(Marker), "Demo performed a read");
        Check(lookups == 0, "Automatic package search");
        Click(panel.ChooseButton);
        Check(session.Error == Issue.Desktop && !panel.Primary.IsEnabled && !File.Exists(Marker), "Missing package fallback");
        Capture(panel, pictures, "no-package-en");
        Click(panel.ChooseButton);
        Check(lookups == 2 && !File.Exists(Marker), "Lookup ran the executable");
        Check(!panel.Primary.IsEnabled && panel.HomeCheck.IsEnabled, "Home checkbox required");
        panel.HomeCheck.IsChecked = true;
        panel.HomeCheck.RaiseEvent(new RoutedEventArgs(CheckBox.ClickEvent));
        Check(panel.Primary.IsEnabled && !File.Exists(Marker), "Setup executed CLI");
        Click(panel.Primary);
        Check(session.IsBusy && panel.PrimaryLabel.Text == "Cancel", "Missing progress");
        var deadline = Task.Delay(TimeSpan.FromSeconds(35));
        while (session.IsBusy && !deadline.IsCompleted) await Task.Delay(20);
        Check(!session.IsBusy && session.Last != null && session.Error == Issue.None, "Synthetic CLI did not return quota: " + session.Error);
        Check(panel.WeekLine.Value.Text == "0%" && panel.FiveLine.Visibility == Visibility.Collapsed, "Weekly zero displayed incorrectly");
        Check(panel.Feedback.Text.Contains("restricted") && panel.Feedback.Text.Contains("unsupported"), "Missing quota warnings");
        Check(!panel.Text.Tooltip(session, Start).Contains(Private) && !panel.Feedback.Text.Contains(Private), "Output leaked");
        Capture(panel, pictures, "weekly-zero-en");
        clock.Current = Start.AddMinutes(10);
        Click(panel.LanguageButton);
        Check(panel.Badge.Visibility == Visibility.Visible && panel.BadgeLabel.Text == "上次读数", "Stale marker");
        clock.Current = Start.AddMinutes(20);
        panel.RenderPanel();
        Check(!panel.WeekLine.Value.Text.Contains('%') && !panel.Text.Tooltip(session, clock.Current).Contains('%'), "Expired percentages");
        Capture(panel, pictures, "expired-zh");
        Click(panel.Secondary);
        Click(panel.Secondary);
        Check(File.ReadAllText(Marker) == "VR", "Extra CLI request");
        panel.Forget();
        Check(!session.CanRead && session.Last == null && panel.Setup.Visibility == Visibility.Visible, "Forget");
        await panel.StopAsync();
        panel.Close();

        var failed = new UsageSession((_, _, _) => throw new TimeoutException(Private), clock, false);
        var fallback = new TrayPanel(failed, clock, new Labels(true), null);
        Check(fallback.HomeSection.Visibility == Visibility.Collapsed, "Default directory needs no opt-in");
        Capture(fallback, pictures, "default-zh");
        failed.Select(Fake);
        fallback.RenderPanel();
        Click(fallback.Primary);
        Check(failed.Error == Issue.Timeout && !fallback.Feedback.Text.Contains(Private), "Exception was not sanitized");
        await fallback.StopAsync();
        fallback.Close();
    }

    // Invoke the same handlers with a transparent, non-activating WPF window.
    // No input injection, registered system icon, provider lookup or real login.
    private static async Task CheckTray()
    {
        int calls = 0;
        var clock = new TestClock();
        var session = new UsageSession((_, _, _) =>
        {
            calls++;
            return Task.FromResult(Report.Example(Start).Quota);
        }, clock, false);
        var panel = new TrayPanel(session, clock, new Labels(true), null, () => null)
        {
            ShowInTaskbar = false, ShowActivated = false, Opacity = 0, IsHitTestVisible = false
        };
        using var host = new TrayHost(panel, session, clock);
        var left = new Forms.MouseEventArgs(Forms.MouseButtons.Left, 1, 0, 0, 0);
        var right = new Forms.MouseEventArgs(Forms.MouseButtons.Right, 1, 0, 0, 0);
        host.OnIconClick(null, right);
        Check(!panel.IsVisible && calls == 0, "Right click toggled panel");
        session.Select(Fake);
        session.Change(session.Settings with { Minutes = 0 });
        await session.ReadOnceAsync();
        var window = new WindowInteropHelper(panel);
        host.Open();
        var first = window.Handle;
        Check(panel.IsVisible && !panel.Topmost && first != IntPtr.Zero, "First open");
        for (int cycle = 0; cycle < 20; cycle++)
        {
            host.OnIconClick(null, left);
            Check(!panel.IsVisible, "Tray hide");
            host.OnIconClick(null, left);
            await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
            Check(panel.IsVisible && panel.Topmost && window.Handle == first, "Tray wake");
            Check(panel.Summary.IsVisible && panel.WeekLine.Value.Text == "38%" &&
                  panel.FiveLine.Value.Text == "76%" && calls == 1, "Wake lost report or performed extra read");
            panel.Hide();
            host.Open();
            await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
            Check(panel.IsVisible && !panel.Topmost && window.Handle == first, "Launch wake");
        }
        panel.Hide();
        clock.Current = Start.AddMinutes(142);
        host.OnIconClick(null, left);
        Check(!panel.FiveLine.Value.Text.Contains('%') && panel.WeekLine.Value.Text == "38%", "Expired while hidden");
        Check(calls == 1 && panel.Badge.IsVisible, "Wake misreported old data");
        await panel.StopAsync();
        panel.Close();
        Console.WriteLine("PASS · 20 tray callback cycles + 20 launch cycles · one window · no extra read");
    }

    // WPF renders the real control tree without opening a desktop window.
    // Only save isolated, synthetic views. Never render the local CLI path.
    private static void Capture(TrayPanel panel, string? directory, string name)
    {
        var view = panel.Surface;
        view.Measure(new Size(panel.Width, double.PositiveInfinity));
        view.Arrange(new Rect(0, 0, panel.Width, view.DesiredSize.Height));
        view.UpdateLayout();
        Check(view.ActualHeight is > 180 and < 640 && view.ActualWidth == panel.Width, "Unexpected layout " + name);
        if (directory == null) return;
        var bitmap = new RenderTargetBitmap((int)panel.Width * 2, (int)Math.Ceiling(view.ActualHeight * 2),
                                            192, 192, PixelFormats.Pbgra32);
        bitmap.Render(view);
        var encoder = new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(bitmap));
        using var file = File.Open(Path.Combine(directory, name + ".png"), FileMode.CreateNew);
        encoder.Save(file);
    }

    private static int FakeServer(string[] args)
    {
        if (Environment.GetEnvironmentVariable("CODEX_HOME") != Home ||
            !Path.GetFileName(Environment.CurrentDirectory).StartsWith("Codex94-probe-", StringComparison.Ordinal)) return 90;
        Console.OutputEncoding = new UTF8Encoding(false);
        if (args is ["--version"])
        {
            File.AppendAllText(Marker, "V");
            Console.WriteLine("codex-cli 0.180.0-alpha.5.1");
            return 0;
        }
        if (!Request("initialize", 1)) return 91;
        Console.WriteLine("""{"id":1,"result":{}}""");
        if (!Request("initialized", null) || !Request("account/rateLimits/read", 2)) return 92;
        File.AppendAllText(Marker, "R");
        var scenario = File.Exists(Scenario) ? File.ReadAllText(Scenario) : "";
        if (scenario is "offline" or "service" or "login" or "throttled" or "invalid")
        {
            int code = scenario == "throttled" ? 429 : scenario == "invalid" ? -32601 : -32603;
            string message = scenario switch
            {
                "offline" => "failed to fetch codex rate limits: error sending request for url",
                "service" => "failed to fetch codex rate limits: HTTP 503",
                "throttled" => "Too many requests",
                "invalid" => "Method not found",
                _ => "ChatGPT authentication required to read rate limits"
            };
            Console.WriteLine(JsonSerializer.Serialize(new
            {
                id = 2, error = new { code, message = message + " " + Private,
                    data = new { retryAfterSeconds = scenario == "throttled" ? 180 : 0 } }
            }));
            return Console.ReadLine() == null ? 0 : 93;
        }
        Console.WriteLine(JsonSerializer.Serialize(new
        {
            id = 2,
            result = new
            {
                accountId = Private, ordinaryUsageAllowed = scenario == "recovered",
                rateLimits = new
                {
                    primary = new { usedPercent = 11, windowDurationMins = 63 },
                    secondary = new { usedPercent = scenario == "recovered" ? 24 : 100,
                        windowDurationMins = 10080, resetsAt = Start.AddMinutes(20).ToUnixTimeSeconds() }
                }
            }
        }));
        return Console.ReadLine() == null ? 0 : 93;

        static bool Request(string method, int? id)
        {
            using var doc = JsonDocument.Parse(Console.ReadLine() ?? "{}");
            var obj = doc.RootElement;
            if (id == 2 && obj.GetProperty("params").GetRawText() != """{"excludeResetCreditDetails":true}""") return false;
            return obj.GetProperty("method").GetString() == method &&
                (id == null ? !obj.TryGetProperty("id", out _) : obj.GetProperty("id").GetInt32() == id);
        }
    }

    private sealed class TestClock : TimeProvider
    {
        public DateTimeOffset Current { get; set; } = Start;
        public override DateTimeOffset GetUtcNow() => Current;
        public override long TimestampFrequency => TimeSpan.TicksPerSecond;
        public override long GetTimestamp() => Elapsed.Ticks;
        internal TimeSpan Elapsed { get; private set; }
        internal void Advance(double seconds)
        {
            Current = Current.AddSeconds(seconds);
            Elapsed += TimeSpan.FromSeconds(seconds);
        }
    }
}
