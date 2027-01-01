using System;

namespace Codex94.Tray;

internal enum Trigger { Manual, Launch, Timer, Open, Wake }

// One scheduler for all surfaces. Elapsed time controls intervals / retries.
// Wall time is used for the CLI's absolute reset times and freshness.
internal sealed class RefreshSchedule(TimeProvider clock)
{
    private long completed;
    private int failures;
    private TimeSpan minimumDelay;
    private bool throttled;
    private bool previousSuccess;
    private DateTimeOffset? consumed;
    internal bool Armed { get; private set; }
    internal bool Paused { get; private set; }
    internal bool Retrying => failures != 0;
    internal bool Automatic { get; private set; }

    internal void Clear()
    {
        Armed = Paused = Automatic = previousSuccess = false;
        consumed = null;
        failures = 0;
        minimumDelay = TimeSpan.Zero;
        throttled = false;
    }

    internal void Start(Trigger trigger, Report? previous)
    {
        Automatic = trigger != Trigger.Manual;
        Armed = true;
        Paused = false;
        Consume(previous);
    }

    internal void Finish(Report? report, Issue issue, TimeSpan? retryAfter = null)
    {
        completed = clock.GetTimestamp();
        previousSuccess = issue == Issue.None;
        Consume(report);
        Automatic = false;
        throttled = issue == Issue.Throttled;
        minimumDelay = retryAfter ?? TimeSpan.Zero;
        if (issue is Issue.Timeout or Issue.VersionTimeout or Issue.InitializeTimeout or
            Issue.Transport or Issue.Network or Issue.Service or Issue.Throttled)
        {
            failures = Math.Min(4, failures + 1);
            Paused = false;
        }
        else
        {
            failures = 0;
            Paused = issue is not (Issue.None or Issue.Cancelled);
        }
    }

    // One bounded burst per outage, followed by low-frequency checks until a
    // successful report. A throttle must never be accelerated by a reset/wake.
    private TimeSpan RecoveryDelay(int minutes)
    {
        int seconds = throttled ? minutes * 60 : failures switch
        {
            1 => 5, 2 => 20, 3 => 60, _ => Math.Min(minutes * 60, 120)
        };
        var delay = TimeSpan.FromSeconds(seconds);
        return minimumDelay > delay ? minimumDelay : delay;
    }

    private void Consume(Report? report)
    {
        var now = clock.GetUtcNow();
        foreach (var reset in Targets(report))
            if (reset is { } at && at <= now && (consumed == null || at > consumed)) consumed = at;
    }

    private static DateTimeOffset? Target(DateTimeOffset? reset) =>
        reset <= DateTimeOffset.MaxValue.AddSeconds(-5) ? reset?.AddSeconds(5) : null;

    private static DateTimeOffset?[] Targets(Report? report) =>
        [Target(report?.Quota.FiveHour?.Reset), Target(report?.Quota.Weekly?.Reset)];

    internal TimeSpan? Next(int minutes, Report? report)
    {
        if (!Armed || Paused || minutes == 0) return null;
        var elapsed = clock.GetElapsedTime(completed);
        var due = (Retrying ? RecoveryDelay(minutes) : TimeSpan.FromMinutes(minutes)) - elapsed;
        if (!Retrying)
        {
            var now = clock.GetUtcNow();
            foreach (var reset in Targets(report))
                if (reset is { } at && (consumed == null || at > consumed) && at - now < due) due = at - now;
        }
        return due < TimeSpan.Zero ? TimeSpan.Zero : due;
    }

    internal bool ShouldStart(Trigger trigger, int minutes, Report? report)
    {
        if (trigger == Trigger.Manual) return true;
        if (minutes == 0) return false;
        if (trigger == Trigger.Launch) return !Armed;
        var delay = Next(minutes, report);
        if (delay == null) return false;
        if (delay == TimeSpan.Zero) return true;
        if (Retrying || trigger is not (Trigger.Open or Trigger.Wake)) return false;
        if (report == null) return false;
        var age = clock.GetUtcNow() - report.ReadAt;
        return (age < TimeSpan.Zero || age >= TimeSpan.FromSeconds(60)) &&
               (previousSuccess || clock.GetElapsedTime(completed) >= TimeSpan.FromSeconds(60));
    }
}
