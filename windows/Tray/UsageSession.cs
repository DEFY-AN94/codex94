using System;
using System.Threading;
using System.Threading.Tasks;
using Codex94.QuotaReader;

namespace Codex94.Tray;

internal enum Issue
{
    None, Desktop, Executable, GraphicalApp, Home, Version, Rejected, NoQuota, Protocol,
    Transport, Timeout, VersionTimeout, InitializeTimeout, Network, Service, Throttled, Local, Cancelled, HomeChanged
}

internal sealed record Report(Quota Quota, DateTimeOffset ReadAt)
{
    internal bool IsOld(DateTimeOffset now) => now < ReadAt || now - ReadAt >= TimeSpan.FromMinutes(10);

    internal static int? Remaining(QuotaWindow? window, DateTimeOffset now) =>
        window is null || window.Reset <= now ? null : window.Remaining;

    // Countdown text uses ceiling minutes. Wake at its next boundary, not
    // every second. A hidden panel only has a tooltip and no countdown.
    internal TimeSpan NextDisplayChange(DateTimeOffset now, bool visible)
    {
        var next = TimeSpan.FromMinutes(1);
        void Consider(TimeSpan delay)
        {
            if (delay > TimeSpan.Zero && delay < next) next = delay;
        }
        Consider(ReadAt - now);
        Consider(ReadAt.AddMinutes(10) - now);
        foreach (var value in new[] { Quota.FiveHour, Quota.Weekly })
        {
            if (value?.Reset is not { } at || at <= now) continue;
            Consider(at - now);
            if (visible) Consider(TimeSpan.FromTicks((at - now).Ticks % TimeSpan.TicksPerMinute));
        }
        // Bound WPF rounding around the last fraction of a millisecond.
        return TimeSpan.FromMilliseconds(Math.Max(1, Math.Ceiling(next.TotalMilliseconds)));
    }

    internal (TrayWindow Window, int? Percent) Select(TrayWindow choice, DateTimeOffset now)
    {
        int? five = Remaining(Quota.FiveHour, now);
        int? week = Remaining(Quota.Weekly, now);
        if (choice == TrayWindow.Auto)
            choice = five != null && (week == null || five <= week) ? TrayWindow.FiveHour : TrayWindow.Weekly;
        return (choice, choice == TrayWindow.FiveHour ? five : week);
    }

    internal static Report Example(DateTimeOffset now) =>
        new(new Quota(new(300, 76, now.AddMinutes(142)), new(10080, 38, now.AddHours(85)), false, null), now);
}

// All reads enter here on the UI thread. Cancellation holds the slot through
// child teardown. No view, notification icon or timer owns a second quota copy.
internal sealed class UsageSession
{
    private readonly Func<string, bool, CancellationToken, Task<Quota>> fetch;
    private readonly TimeProvider clock;
    private readonly PreferencesStore? store;
    private readonly string? home;
    private readonly RefreshSchedule schedule;
    private CancellationTokenSource? pending;
    private Task active = Task.CompletedTask;
    private bool stopping;

    internal UsageSession(Func<string, bool, CancellationToken, Task<Quota>> fetch, TimeProvider clock,
                          bool customHome, PreferencesStore? store = null, string? home = null)
    {
        this.fetch = fetch;
        this.clock = clock;
        this.store = store;
        this.home = home;
        CustomHome = customHome;
        Settings = store?.Load() ?? new();
        schedule = new RefreshSchedule(clock);
    }

    internal event Action? Changed;
    internal Preferences Settings { get; private set; }
    internal bool SettingsUnavailable => store?.Unavailable == true;
    internal string? Executable { get; private set; }
    internal bool CustomHome { get; }
    internal bool DesktopSelected { get; private set; }
    internal bool RememberDesktop { get; private set; }
    internal bool UseCurrentHome { get; private set; }
    internal bool IsBusy => pending != null;
    internal bool CanRead => !stopping && !IsBusy && Executable != null && (!CustomHome || UseCurrentHome);
    internal Issue Error { get; private set; }
    internal Report? Last { get; private set; }
    internal bool Paused => Settings.Minutes > 0 && schedule.Paused;
    internal bool Retrying => schedule.Retrying && Settings.Minutes > 0;
    internal bool Cached(DateTimeOffset now) => Last is { } last &&
        (last.IsOld(now) || Error is not (Issue.None or Issue.Cancelled));
    internal TimeSpan? NextRefresh => CanRead ? schedule.Next(Settings.Minutes, Last) : null;

    private void Save(Preferences prefs)
    {
        if (prefs == Settings && !SettingsUnavailable) return;
        Settings = prefs;
        store?.Save(prefs);
    }

    internal void Change(Preferences prefs)
    {
        // Connection opt-in may only be changed via the connection methods.
        prefs = prefs with { DesktopBinding = Settings.DesktopBinding };
        if (!prefs.Valid()) return;
        bool startRemembered = Settings.Minutes == 0 && prefs.Minutes != 0 && RememberDesktop &&
                               prefs.DesktopBinding != null && !schedule.Armed;
        Save(prefs);
        if (prefs.Minutes == 0 && schedule.Automatic) Cancel();
        Changed?.Invoke();
        if (startRemembered) _ = RefreshAsync(Trigger.Launch);
    }

    private void SetExecutable(string? path, bool desktop)
    {
        schedule.Clear();
        Last = null;
        UseCurrentHome = false;
        RememberDesktop = false;
        var kind = path == null ? ExecutableKind.Invalid : QuotaClient.InspectExecutable(path);
        Executable = kind == ExecutableKind.Console ? path : null;
        DesktopSelected = desktop && Executable != null;
        Error = kind switch
        {
            ExecutableKind.GraphicalApp => Issue.GraphicalApp,
            ExecutableKind.Invalid when path != null => Issue.Executable,
            _ => Issue.None
        };
    }

    internal void Select(string? path)
    {
        if (IsBusy) return;
        SetExecutable(path, false);
        Save(Settings with { DesktopBinding = null });
        Changed?.Invoke();
    }

    private void Locate(Func<string?> lookup)
    {
        try { SetExecutable(lookup(), true); }
        catch (Exception) { SetExecutable(null, false); }
        if (Executable == null && Error != Issue.GraphicalApp) Error = Issue.Desktop;
    }

    internal void FindDesktop(Func<string?> lookup)
    {
        if (IsBusy || Executable != null) return;
        Locate(lookup);
        Save(Settings with { DesktopBinding = null });
        Changed?.Invoke();
    }

    internal Task RestoreAsync(Func<string?> lookup)
    {
        if (stopping || IsBusy || Executable != null || Settings.DesktopBinding == null) return Task.CompletedTask;
        if (!Settings.Matches(home) || CustomHome != !string.IsNullOrEmpty(home))
        {
            Error = Issue.HomeChanged;
            Changed?.Invoke();
            return Task.CompletedTask;
        }
        Locate(lookup);
        if (DesktopSelected)
        {
            UseCurrentHome = CustomHome;
            RememberDesktop = true;
        }
        Changed?.Invoke();
        return RefreshAsync(Trigger.Launch);
    }

    internal void ConfirmHome(bool confirmed)
    {
        if (IsBusy || !CustomHome || UseCurrentHome == confirmed) return;
        UseCurrentHome = confirmed;
        Last = null;
        Error = Issue.None;
        schedule.Clear();
        if (!confirmed) Remember(false);
        else Changed?.Invoke();
    }

    internal void Remember(bool remember)
    {
        if (IsBusy || (remember && (!DesktopSelected || !CanRead))) return;
        RememberDesktop = remember;
        Save(Settings with { DesktopBinding = remember && Last != null ? Preferences.Bind(home) : null });
        Changed?.Invoke();
    }

    internal void Cancel() => pending?.Cancel();

    internal Task StopAsync()
    {
        stopping = true;
        Cancel();
        return active;
    }

    internal Task ReadOnceAsync() => RefreshAsync(Trigger.Manual);

    internal Task RefreshAsync(Trigger trigger)
    {
        if (!CanRead || !schedule.ShouldStart(trigger, Settings.Minutes, Last)) return Task.CompletedTask;
        return active = FetchAsync(trigger);
    }

    private async Task FetchAsync(Trigger trigger)
    {
        using var stop = new CancellationTokenSource();
        pending = stop;
        schedule.Start(trigger, Last);
        Changed?.Invoke();
        TimeSpan? retryAfter = null;
        try
        {
            // The session publishes its result to WPF controls on the UI thread.
            var quota = await fetch(Executable!, UseCurrentHome, stop.Token).ConfigureAwait(true);
            stop.Token.ThrowIfCancellationRequested();
            Last = new Report(quota, clock.GetUtcNow());
            Error = Issue.None;
            var next = Settings;
            if ((next.Window == TrayWindow.FiveHour && quota.FiveHour == null) ||
                (next.Window == TrayWindow.Weekly && quota.Weekly == null))
                next = next with { Window = TrayWindow.Auto };
            if (RememberDesktop && next.DesktopBinding == null) next = next with { DesktopBinding = Preferences.Bind(home) };
            Save(next);
        }
        catch (Exception) when (stop.IsCancellationRequested) { Error = Issue.Cancelled; }
        catch (OperationCanceledException) { Error = Issue.Cancelled; }
        catch (ProbeTimeoutException ex)
        {
            Error = ex.Stage switch
            {
                ReadStage.Version => Issue.VersionTimeout,
                ReadStage.Initialize => Issue.InitializeTimeout,
                _ => Issue.Timeout
            };
        }
        catch (TimeoutException) { Error = Issue.Timeout; }
        catch (ProbeException ex)
        {
            retryAfter = ex.RetryAfter;
            Error = ex.Failure switch
            {
                ReadFailure.Executable => Issue.Executable,
                ReadFailure.GraphicalApp => Issue.GraphicalApp,
                ReadFailure.Home => Issue.Home,
                ReadFailure.Version => Issue.Version,
                ReadFailure.Rejected => Issue.Rejected,
                ReadFailure.NoQuota => Issue.NoQuota,
                ReadFailure.Transport => Issue.Transport,
                ReadFailure.Network => Issue.Network,
                ReadFailure.Service => Issue.Service,
                ReadFailure.Throttled => Issue.Throttled,
                _ => Issue.Protocol
            };
            if (Error is Issue.Executable or Issue.GraphicalApp)
            {
                Executable = null;
                DesktopSelected = false;
                UseCurrentHome = false;
            }
            if (Error == Issue.Home) UseCurrentHome = false;
        }
        catch (Exception ex) when (ex is System.IO.IOException or System.ComponentModel.Win32Exception)
        {
            Error = Issue.Transport;
        }
        catch (Exception) { Error = Issue.Local; }
        finally
        {
            pending = null;
            schedule.Finish(Last, Error, retryAfter);
            if (!stopping) Changed?.Invoke();
        }
    }
}
