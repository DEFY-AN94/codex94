using System;
using System.Diagnostics;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Threading;
using Codex94.QuotaReader;
using Codex94.Tray;

namespace Codex94.TrayTests;

internal static partial class Program
{
    private static async Task CheckNetworkRecovery(string? pictures)
    {
        var clock = new TestClock();
        var directory = Directory.CreateTempSubdirectory("Codex94-Offline-");
        try
        {
            int starts = 0;
            var storage = new PreferencesStore(directory.FullName);
            var session = new UsageSession((path, current, ct) =>
            {
                starts++;
                return Task.Run(() => QuotaClient.ReadOnceAsync(path, current, ct), ct);
            }, clock, true, storage, Home);
            var labels = new Labels(true);
            var panel = new TrayPanel(session, clock, labels, null, () => Fake)
                { ShowActivated = false, ShowInTaskbar = false, Opacity = 0, IsHitTestVisible = false };
            var strip = new FloatingStrip(session) { Opacity = 0, IsHitTestVisible = false };
            using var host = new TrayHost(session, clock, labels, () => panel, () => strip);
            host.Open();
            session.FindDesktop(() => Fake);
            session.ConfirmHome(true);
            session.Remember(true);
            await session.ReadOnceAsync();
            Check(session.Last != null && session.RememberDesktop && session.Settings.Matches(Home), "Setup for outage");
            host.ToggleStrip();
            Click(strip.ExpandButton);
            var original = session.Last;
            var binding = session.Settings.DesktopBinding;
            clock.Advance(300);
            File.WriteAllText(Scenario, "offline");
            await session.RefreshAsync(Trigger.Timer);
            Check(session.Error == Issue.Network && !session.Paused && session.Last == original, "Network RPC paused");
            Check(session.Cached(clock.Current) && panel.Badge.IsVisible && panel.NextTime.Text.Contains("自动重试"),
                  "No automatic recovery cue");
            Check(!panel.Feedback.Text.Contains(Private) && !strip.DetailText.Text.Contains(Private) &&
                  !panel.Text.Tooltip(session, clock.Current).Contains(Private), "RPC text reached UI");
            Check(TrayGlyph.Current(session, clock.Current) is { Value: 0, Cached: true } &&
                  strip.Age.Text.Contains(labels.Cached) && strip.DetailText.Text.Contains("自动重试"), "Missing cached indicator");
            Capture(panel, pictures, "retry-network-zh");
            foreach (var seconds in new[] { 5, 20, 60, 120, 120 })
            {
                int before = starts;
                Check(session.NextRefresh == TimeSpan.FromSeconds(seconds), "Outage cadence");
                clock.Advance(seconds - 1);
                await session.RefreshAsync(Trigger.Open);
                await session.RefreshAsync(Trigger.Wake);
                await session.RefreshAsync(Trigger.Timer);
                Check(starts == before && session.Last == original, "Premature recovery or altered cache");
                clock.Advance(1);
                File.WriteAllText(Scenario, seconds == 20 ? "offline" : "service");
                await session.RefreshAsync(Trigger.Timer);
                Check(starts == before + 1 && session.Retrying && session.Error is Issue.Service or Issue.Network,
                      "Recovery fell out of scheduling");
                Check(session.Executable == Fake && session.UseCurrentHome && session.RememberDesktop &&
                      storage.Load().DesktopBinding == binding, "Network failure changed connection");
            }
            File.WriteAllText(Scenario, "recovered");
            clock.Advance(120);
            await session.RefreshAsync(Trigger.Timer);
            await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
            Check(session.Last?.ReadAt == clock.Current && !session.Retrying && session.Error == Issue.None &&
                  session.NextRefresh == TimeSpan.FromMinutes(5), "Successful read did not resume normal interval");
            Check(panel.WeekLine.Value.Text == "76%" && strip.Week.Amount.Text == "76%" &&
                  TrayGlyph.Current(session, clock.Current) is { Value: 76, Cached: false } && !panel.Badge.IsVisible,
                  "Recovered surfaces not in sync");
            Capture(panel, pictures, "recovered-zh");

            session.Change(session.Settings with { Minutes = 1 });
            File.WriteAllText(Scenario, "offline");
            clock.Advance(60);
            await session.RefreshAsync(Trigger.Timer);
            Check(session.NextRefresh == TimeSpan.FromSeconds(5), "First delay did not reset on success");
            File.WriteAllText(Scenario, "throttled");
            clock.Advance(5);
            await session.RefreshAsync(Trigger.Timer);
            Check(session.Error == Issue.Throttled && session.NextRefresh == TimeSpan.FromSeconds(180),
                  "Throttle hint was ignored");
            int atThrottle = starts;
            clock.Advance(179);
            await session.RefreshAsync(Trigger.Wake);
            await session.RefreshAsync(Trigger.Open);
            Check(starts == atThrottle, "Throttle accelerated");
            File.WriteAllText(Scenario, "recovered");
            clock.Advance(1);
            await session.RefreshAsync(Trigger.Timer);
            Check(session.Error == Issue.None && session.NextRefresh == TimeSpan.FromMinutes(1), "Throttle recovery");

            foreach (var (scenario, reason) in new[] { ("login", Issue.Rejected), ("invalid", Issue.Version) })
            {
                File.WriteAllText(Scenario, scenario);
                await session.ReadOnceAsync();
                int baseline = starts;
                clock.Advance(1800);
                await session.RefreshAsync(Trigger.Timer);
                await session.RefreshAsync(Trigger.Wake);
                await session.RefreshAsync(Trigger.Open);
                Check(starts == baseline && session.Paused && session.Error == reason && session.NextRefresh == null,
                      "Non-retryable RPC was replayed");
                Check(storage.Load().DesktopBinding == binding, "Pause discarded a connection");
            }
            File.WriteAllText(Scenario, "offline");
            await session.ReadOnceAsync();
            session.Change(session.Settings with { Minutes = 0 });
            int manual = starts;
            clock.Advance(3600);
            await session.RefreshAsync(Trigger.Wake);
            await session.RefreshAsync(Trigger.Timer);
            Check(starts == manual && !session.Retrying && session.NextRefresh == null, "Manual mode retried");
            panel.Forget();
            session.Change(session.Settings with { Minutes = 1 });
            await session.RefreshAsync(Trigger.Timer);
            Check(starts == manual && session.NextRefresh == null && storage.Load().DesktopBinding == null,
                  "Cleared connection retried");
            await panel.StopAsync();
            panel.Close();
        }
        finally
        {
            File.Delete(Scenario);
            directory.Delete(recursive: true);
        }
    }

    private static async Task CheckColdRecoveryTimer()
    {
        // Real dispatcher time, fake child. After startup fails once, the only
        // way to obtain a report here is the production timer firing on its own.
        var directory = Directory.CreateTempSubdirectory("Codex94-ColdRetry-");
        try
        {
            File.WriteAllText(Scenario, "offline");
            var store = new PreferencesStore(directory.FullName);
            store.Save(new Preferences { Minutes = 30, DesktopBinding = Preferences.Bind(Home) });
            var clock = TimeProvider.System;
            int calls = 0;
            var timer = new Stopwatch();
            var recovered = new TaskCompletionSource<TimeSpan>(TaskCreationOptions.RunContinuationsAsynchronously);
            var session = new UsageSession((path, current, ct) =>
            {
                if (++calls == 2) recovered.TrySetResult(timer.Elapsed);
                return Task.Run(() => QuotaClient.ReadOnceAsync(path, current, ct), ct);
            }, clock, true, store, Home);
            var text = new Labels(true);
            using var host = new TrayHost(session, clock, text, () => throw new InvalidOperationException("Unrequested UI"));
            await session.RestoreAsync(() => Fake);
            timer.Start();
            Check(session.Error == Issue.Network && session.Last == null && session.Retrying && calls == 1,
                  "Startup outage did not schedule a retry");
            Check(text.Tooltip(session, clock.GetUtcNow()).Contains("自动重试"), "Startup retry not in tooltip");
            File.WriteAllText(Scenario, "recovered");
            var elapsed = await recovered.Task.WaitAsync(TimeSpan.FromSeconds(20));
            var deadline = Task.Delay(TimeSpan.FromSeconds(40));
            while (session.IsBusy && !deadline.IsCompleted) await Task.Delay(20);
            Check(elapsed >= TimeSpan.FromSeconds(4.8) && calls == 2 && !host.PanelCreated && session.Error == Issue.None &&
                  session.Last?.Quota.Weekly?.Remaining == 76 && !session.Retrying, "Cold-start automatic recovery failed");
            Console.WriteLine($"PASS · offline at startup, actual dispatcher retried after {elapsed.TotalSeconds:F2}s · no user input");
            await session.StopAsync();
        }
        finally
        {
            File.Delete(Scenario);
            directory.Delete(recursive: true);
        }
    }
}
