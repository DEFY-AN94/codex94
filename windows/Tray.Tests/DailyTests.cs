using System;
using System.IO;
using System.Threading.Tasks;
using Codex94.QuotaReader;
using Codex94.Tray;

namespace Codex94.TrayTests;

internal static partial class Program
{
    private static async Task CheckDaily(string? pictures)
    {
        await CheckSchedule();
        await CheckNetworkRecovery(pictures);
        await CheckColdRecoveryTimer();
        await CheckSavedSettings();
        await CheckRestoredProbe();
        await CheckStripAndIcon(pictures);
        Console.WriteLine("PASS · auto-refresh, settings, tray selection and floating strip");
    }

    private static async Task CheckSchedule()
    {
        foreach (int minutes in new[] { 0, 1, 5, 15, 30 })
        {
            var clock = new TestClock();
            int calls = 0;
            var s = new UsageSession((_, _, _) =>
            {
                calls++;
                return Task.FromResult(Report.Example(clock.Current).Quota);
            }, clock, false);
            s.Change(s.Settings with { Minutes = minutes });
            s.Select(Fake);
            foreach (var reason in new[] { Trigger.Timer, Trigger.Open, Trigger.Wake })
                await s.RefreshAsync(reason);
            Check(calls == 0, "Selection started a monitor");
            await s.ReadOnceAsync();
            Check(calls == 1, "First manual read");
            if (minutes == 0)
            {
                clock.Advance(60 * 60 * 24);
                foreach (var reason in new[] { Trigger.Timer, Trigger.Open, Trigger.Wake })
                    await s.RefreshAsync(reason);
                Check(calls == 1 && s.NextRefresh == null, "Manual mode fetched");
                continue;
            }
            Check(s.NextRefresh == TimeSpan.FromMinutes(minutes), "Cadence");
            clock.Advance(59);
            await s.RefreshAsync(Trigger.Open);
            await s.RefreshAsync(Trigger.Wake);
            Check(calls == 1, "Fresh report was not reused");
            clock.Advance(1);
            await s.RefreshAsync(Trigger.Open);
            await s.RefreshAsync(Trigger.Wake);
            Check(calls == 2, "One-minute threshold or adjacent wake");
            clock.Advance(minutes * 60 - 0.01);
            await s.RefreshAsync(Trigger.Timer);
            Check(calls == 2, "Early scheduled read");
            clock.Advance(0.01);
            await s.RefreshAsync(Trigger.Timer);
            await s.RefreshAsync(Trigger.Timer);
            Check(calls == 3, "Due read or duplicate");
            clock.Advance(60);
            await s.RefreshAsync(Trigger.Wake);
            Check(calls == 4, "Wake missed");
        }

        var time = new TestClock();
        int count = 0;
        var q = new Quota(new(300, 46, Start.AddSeconds(10)), new(10080, 57, Start.AddSeconds(20)), false, null);
        var reset = new UsageSession((_, _, _) => { count++; return Task.FromResult(q); }, time, false);
        reset.Select(Fake);
        await reset.ReadOnceAsync();
        Check(reset.NextRefresh == TimeSpan.FromSeconds(15), "Earliest reset + 5");
        time.Advance(14.999);
        await reset.RefreshAsync(Trigger.Timer);
        Check(count == 1 && Report.Remaining(q.FiveHour, time.Current) == null, "Reset delay or expiry");
        time.Advance(0.001);
        await reset.RefreshAsync(Trigger.Timer);
        Check(count == 2 && reset.NextRefresh == TimeSpan.FromSeconds(10), "Consumed reset");
        time.Advance(10);
        await reset.RefreshAsync(Trigger.Timer);
        time.Current = Start;
        time.Advance(25);
        await reset.RefreshAsync(Trigger.Timer);
        Check(count == 3, "Clock rollback repeated reset");
        var max = new Report(new Quota(null, new(10080, 0, DateTimeOffset.MaxValue), false, null), Start);
        var scheduler = new RefreshSchedule(time);
        scheduler.Start(Trigger.Manual, max);
        scheduler.Finish(max, Issue.None);
        Check(scheduler.Next(5, max) == TimeSpan.FromMinutes(5), "Max reset overflow");

        var t = new TestClock();
        int attempts = 0;
        var recovery = new UsageSession((_, _, _) =>
        {
            attempts++;
            return attempts is 1 or 6 ? Task.FromResult(Report.Example(t.Current).Quota)
                                     : Task.FromException<Quota>(new TimeoutException(Private));
        }, t, false);
        recovery.Select(Fake);
        await recovery.ReadOnceAsync();
        var original = recovery.Last;
        t.Advance(300);
        await recovery.RefreshAsync(Trigger.Timer);
        foreach (int seconds in new[] { 5, 20, 60 })
        {
            Check(recovery.NextRefresh == TimeSpan.FromSeconds(seconds) && recovery.Retrying, "Wrong retry delay");
            Check(recovery.Last == original && recovery.Cached(t.Current), "Lost cached reading");
            int baseline = attempts;
            t.Advance(seconds - 1);
            await recovery.RefreshAsync(Trigger.Wake);
            await recovery.RefreshAsync(Trigger.Open);
            Check(attempts == baseline, "Bypassed retry delay");
            t.Advance(1);
            await recovery.RefreshAsync(Trigger.Timer);
        }
        Check(recovery.Retrying && attempts == 5 && recovery.NextRefresh == TimeSpan.FromMinutes(2), "Persistent retry");
        t.Advance(120);
        await recovery.RefreshAsync(Trigger.Timer);
        Check(!recovery.Cached(t.Current) && recovery.Error == Issue.None &&
            recovery.NextRefresh == TimeSpan.FromMinutes(5), "Automatic recovery");

        int pendingCalls = 0;
        var wait = new TaskCompletionSource<Quota>(TaskCreationOptions.RunContinuationsAsynchronously);
        var single = new UsageSession((_, _, _) => ++pendingCalls == 1 ? Task.FromResult(q) : wait.Task, t, false);
        single.Select(Fake);
        await single.ReadOnceAsync();
        t.Advance(500);
        var request = single.RefreshAsync(Trigger.Timer);
        await single.RefreshAsync(Trigger.Wake);
        await single.ReadOnceAsync();
        Check(pendingCalls == 2 && single.IsBusy && single.Last?.Quota == q, "In-flight read lost state");
        single.Change(single.Settings with { Minutes = 0 });
        wait.SetResult(Report.Example(t.Current).Quota);
        await request;
        Check(single.Error == Issue.Cancelled && single.Last?.Quota == q && single.NextRefresh == null, "Disabled during read");

        int failures = 0;
        var bad = new UsageSession((_, _, _) => { failures++; throw new InvalidDataException(Private); }, t, false);
        bad.Select(Fake);
        await bad.ReadOnceAsync();
        t.Advance(3600);
        await bad.RefreshAsync(Trigger.Wake);
        await bad.RefreshAsync(Trigger.Timer);
        Check(bad.Paused && bad.NextRefresh == null && failures == 1, "Unrecoverable failure not paused");

        var sleep = new TestClock();
        int wakes = 0;
        var resumed = new UsageSession((_, _, _) =>
        {
            wakes++;
            return Task.FromResult(Report.Example(sleep.Current).Quota);
        }, sleep, false);
        resumed.Select(Fake);
        await resumed.ReadOnceAsync();
        sleep.Current = Start.AddMinutes(2);
        await resumed.RefreshAsync(Trigger.Wake);
        await resumed.RefreshAsync(Trigger.Open);
        Check(wakes == 2, "Wall-time wake without elapsed counter was suppressed");
        sleep.Current = Start.AddDays(-1);
        await resumed.RefreshAsync(Trigger.Wake);
        Check(wakes == 3, "Future-dated report must not defer a wake");
        var terminating = new UsageSession(async (_, _, token) =>
        {
            await Task.Delay(TimeSpan.FromSeconds(30), token);
            return q;
        }, sleep, false);
        terminating.Select(Fake);
        var pending = terminating.ReadOnceAsync();
        await terminating.StopAsync();
        Check(pending.IsCompleted && !terminating.CanRead && terminating.Error == Issue.Cancelled, "Quit left pending work");
    }

    private static async Task CheckSavedSettings()
    {
        var dir = Directory.CreateTempSubdirectory("Codex94-Settings-");
        var path = Path.Combine(dir.FullName, "windows.v1.json");
        try
        {
            var clock = new TestClock();
            int calls = 0, lookups = 0;
            string Locate() { lookups++; return Fake; }
            UsageSession New(string? home = null) => new((_, use, _) =>
            {
                if (!use) throw new InvalidOperationException();
                calls++;
                return Task.FromResult(Report.Example(Start).Quota);
            }, clock, !string.IsNullOrEmpty(home), new PreferencesStore(dir.FullName), home);
            var first = New(Home);
            await first.RestoreAsync(Locate);
            Check(calls == 0 && lookups == 0 && !File.Exists(path), "Startup without consent");
            first.Change(first.Settings with { Minutes = 15, Chinese = true, Window = TrayWindow.Weekly,
                Style = TrayStyle.Ring, Pinned = false, Position = new(-900, 350), ShowStripOnLaunch = true });
            first.FindDesktop(Locate);
            first.ConfirmHome(true);
            first.Remember(true);
            Check(new PreferencesStore(dir.FullName).Load().DesktopBinding == null, "Remembered before first success");
            await first.ReadOnceAsync();
            var saved = File.ReadAllText(path);
            Check(!saved.Contains(Private) && !saved.Contains("codex.exe") && !saved.Contains("Quota") &&
                  !saved.Contains("ReadAt") && !saved.Contains("Remaining"), "Private state serialized");
            var second = New(Home);
            Check(second.Settings == first.Settings && second.Last == null && second.Settings.Matches(Home), "Settings round trip");
            await second.RestoreAsync(Locate);
            await second.RestoreAsync(Locate);
            Check(calls == 2 && lookups == 2 && second.Last != null && second.UseCurrentHome, "Restore once");
            foreach (var changed in new[] { null, Home + "-other" })
            {
                var different = New(changed);
                await different.RestoreAsync(Locate);
                Check(!different.CanRead && different.Error == Issue.HomeChanged && calls == 2 && lookups == 2, "Home change fallback");
            }
            second.Change(second.Settings with { Minutes = 0 });
            var third = New(Home);
            await third.RestoreAsync(Locate);
            Check(third.CanRead && third.Last == null && calls == 2, "Restored manual session auto-read");
            third.Change(third.Settings with { Minutes = 5 });
            Check(calls == 3 && third.Last != null, "Resume remembered auto mode");
            third.Select(null);
            await New(Home).RestoreAsync(Locate);
            Check(calls == 3 && lookups == 3 && third.Last == null, "Clear failed to revoke");
            third.Select(Fake);
            third.ConfirmHome(true);
            third.Remember(true);
            await third.ReadOnceAsync();
            Check(!third.RememberDesktop && new PreferencesStore(dir.FullName).Load().DesktopBinding == null, "Arbitrary executable persisted");
            foreach (string invalid in new[] { "{", """{"Minutes":2}""", """{"Window":42}""", """{"Schema":9}""",
                     """{"Minutes":1,"Minutes":0}""", """{"DesktopBinding":"bad"}""", """{"Path":"unexpected"}""", new string('x',4097) })
            {
                File.WriteAllText(path, invalid);
                var rejected = New(Home);
                Check(rejected.SettingsUnavailable && rejected.Settings == new Preferences(), "Invalid preferences accepted");
                await rejected.RestoreAsync(Locate);
                Check(lookups == 3, "Lookup from invalid preferences");
            }
            File.Delete(path);
            Directory.CreateDirectory(path);
            var unavailable = New();
            unavailable.Change(unavailable.Settings with { Minutes = 1 });
            Check(unavailable.SettingsUnavailable && unavailable.Settings.Minutes == 1, "Save failure must be visible and nonfatal");
            Directory.Delete(path);
            Check(Directory.GetFileSystemEntries(dir.FullName).Length == 0, "Settings temp file leaked");
        }
        finally { dir.Delete(recursive: true); }
    }

    // The same fake apphost as the manual test now runs from a restored
    // connection. Count both process stages and keep all production CLIs out.
    private static async Task CheckRestoredProbe()
    {
        var directory = Directory.CreateTempSubdirectory("Codex94-Restore-");
        try
        {
            var prefs = new PreferencesStore(directory.FullName);
            prefs.Save(new Preferences { DesktopBinding = Preferences.Bind(Home), Minutes = 1 });
            var clock = new TestClock();
            var session = new UsageSession((exe, current, token) =>
                Task.Run(() => QuotaClient.ReadOnceAsync(exe, current, token), token), clock, true, prefs, Home);
            string before = File.ReadAllText(Marker);
            using var host = new TrayHost(session, clock, new Labels(true), () => throw new InvalidOperationException("Loaded UI"));
            await session.RestoreAsync(() => Fake);
            Check(File.ReadAllText(Marker) == before + "VR" && session.Last?.Quota.Weekly?.Remaining == 0,
                  "Startup did not use synthetic CLI exactly once");
            Check(TrayGlyph.Current(session, clock.Current)?.Value == 0 && !host.PanelCreated, "Cold tray projection");
            clock.Advance(59);
            host.Reconcile(Trigger.Timer);
            Check(!session.IsBusy && File.ReadAllText(Marker) == before + "VR", "Hidden trigger ran early");
            clock.Advance(1);
            host.Reconcile(Trigger.Timer);
            host.Reconcile(Trigger.Wake);
            var timeout = Task.Delay(TimeSpan.FromSeconds(35));
            while (session.IsBusy && !timeout.IsCompleted) await Task.Delay(20);
            Check(session.Last?.ReadAt == clock.Current && File.ReadAllText(Marker) == before + "VRVR",
                  "Scheduled CLI handshake or request coalescing");
            Check(!host.PanelCreated, "Background refresh constructed the panel");
            await session.StopAsync();
        }
        finally { directory.Delete(recursive: true); }
    }
}
