using System.Globalization;
using System.Text.Json;

namespace Codex94.QuotaReader;

// Only normalized numeric fields leave the parser. No account, plan, credit ID,
// executable path, server message or raw JSON is part of the returned model.
public sealed record QuotaWindow(int Minutes, int Remaining, DateTimeOffset? Reset);
public sealed record Quota(QuotaWindow? FiveHour, QuotaWindow? Weekly, bool OtherWindow, bool? Allowed,
                           int? ResetCredits = null)
{
    private static bool Object(JsonElement item, string key, out JsonElement value) =>
        item.TryGetProperty(key, out value) && value.ValueKind == JsonValueKind.Object;

    private static bool Integer(JsonElement item, string key, out long number)
    {
        number = 0;
        return item.TryGetProperty(key, out var n) && n.ValueKind == JsonValueKind.Number &&
               n.TryGetInt64(out number);
    }

    internal static Quota Parse(JsonElement result)
    {
        // Prefer the default metered bucket. A model-specific bucket is never
        // substituted for a missing shared limit or stitched into another read.
        bool hasLegacy = Object(result, "rateLimits", out var bucket);
        string id = hasLegacy && bucket.TryGetProperty("limitId", out var rawId) &&
                    rawId.ValueKind == JsonValueKind.String && !string.IsNullOrWhiteSpace(rawId.GetString())
            ? rawId.GetString()! : "codex";
        if (Object(result, "rateLimitsByLimitId", out var map) && Object(map, id, out var preferred))
            bucket = preferred;
        else if (!hasLegacy)
            throw new ProbeException("No shared quota bucket was returned.", ReadFailure.NoQuota);

        bool? allowed = result.TryGetProperty("ordinaryUsageAllowed", out var flag) &&
                        flag.ValueKind is JsonValueKind.True or JsonValueKind.False ? flag.GetBoolean() : null;
        QuotaWindow? shortWindow = null, week = null;
        bool other = false;
        foreach (var key in new[] { "primary", "secondary" })
        {
            if (!Object(bucket, key, out var item) ||
                !Integer(item, "usedPercent", out long used) || used is < 0 or > 100) continue;
            if (!Integer(item, "windowDurationMins", out long minutes) || minutes is <= 0 or > int.MaxValue)
            {
                other = true;
                continue;
            }
            DateTimeOffset? reset = Integer(item, "resetsAt", out long seconds) && seconds is >= 0 and <= 253402300799
                ? DateTimeOffset.FromUnixTimeSeconds(seconds) : null;
            var w = new QuotaWindow((int)minutes, 100 - (int)used, reset);
            if (minutes is >= 240 and <= 360)
                shortWindow = Lower(shortWindow, w);
            else if (minutes is >= 9000 and <= 11000)
                week = Lower(week, w);
            else
                other = true;
        }
        if (shortWindow == null && week == null)
            throw new ProbeException(other ? "Unsupported quota window." : "No valid quota window.", ReadFailure.NoQuota);
        int? credits = Object(result, "rateLimitResetCredits", out var counts) &&
                       Integer(counts, "availableCount", out long count) && count is >= 0 and <= int.MaxValue
            ? (int)count : null;
        return new(shortWindow, week, other, allowed, credits);
    }

    private static QuotaWindow Lower(QuotaWindow? a, QuotaWindow b) => a == null || b.Remaining < a.Remaining ? b : a;

    public string Display(DateTimeOffset now)
    {
        var rows = new List<string> { "Codex · one read of the shared quota" };
        if (Allowed == false) rows.Add("The service reports that ordinary included usage is restricted.");
        foreach (var w in new[] { FiveHour, Weekly })
        {
            if (w == null) continue;
            string label = w == FiveHour ? "5h" : "Weekly";
            if (w.Reset <= now)
            {
                rows.Add($"{label} · reset time reached, current quota unknown");
                continue;
            }
            string time = w.Reset?.ToString("yyyy-MM-dd HH:mm:ss 'UTC'", CultureInfo.InvariantCulture) ?? "unknown";
            rows.Add($"{label} · {w.Remaining}% remaining · reset {time}");
        }
        if (OtherWindow) rows.Add("Other window not included.");
        return string.Join(Environment.NewLine, rows);
    }
}
