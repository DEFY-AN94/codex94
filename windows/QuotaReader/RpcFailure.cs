using System.Text.Json;
using System.Text.RegularExpressions;

namespace Codex94.QuotaReader;

// The CLI can wrap a network failure in a perfectly valid JSON-RPC error.
// Never pass provider messages, URLs, response bodies or nested data to callers.
internal static class RpcFailure
{
    private static readonly Regex Status = new(
        @"\b(?:http(?:/[0-9.]+)?|status(?: code)?|failed)[:= ]+([45][0-9]{2})\b",
        RegexOptions.CultureInvariant | RegexOptions.IgnoreCase | RegexOptions.NonBacktracking);

    internal static ProbeException Classify(JsonElement error, bool quotaRead)
    {
        if (error.ValueKind != JsonValueKind.Object ||
            !error.TryGetProperty("message", out var raw) || raw.ValueKind != JsonValueKind.String ||
            !Integer(error, "code", out int code))
            return new("Malformed CLI error response.");

        var text = raw.GetString()!;
        // The backend may append content-type and an untrusted response body.
        // Neither should be interpreted as instructions or as a second status.
        text = text[..Math.Min(1024, text.Length)];
        int end = text.IndexOfAny([';', '\r', '\n']);
        if (end >= 0) text = text[..end];
        text = text.ToLowerInvariant();
        error.TryGetProperty("data", out var data);
        int status = code is >= 400 and <= 599 ? code : 0;
        if (status == 0 && !Integer(data, "httpStatusCode", out status) &&
            !Integer(data, "statusCode", out status) && !Integer(data, "status", out status))
        {
            var match = Status.Match(text);
            if (match.Success) int.TryParse(match.Groups[1].Value, out status);
        }

        // Explicit authentication / policy failures take priority even if the
        // explanatory message happens to contain a network keyword.
        if (status is 401 or 403 or 407 ||
            Has(text, "not logged in", "not signed in", "login required", "authentication required", "sign in required",
                "please log in", "please sign in", "unauthorized", "forbidden", "invalid token",
                "token expired", "token revoked", "invalid_grant", "permission denied", "authentication failed",
                "access denied", "denied by policy", "blocked by policy", "network policy denied"))
            return new("Login or access required. Check the official client.", ReadFailure.Rejected);

        if (code is -32700 or -32600 or -32601 or -32602 ||
            Has(text, "method not found", "invalid params", "invalid request"))
            return new("Unsupported CLI request. Check the CLI version.", ReadFailure.Version);

        if (Has(text, "no snapshots returned") ||
            (data.ValueKind == JsonValueKind.Object && data.TryGetProperty("reason", out var reason) &&
             reason.ValueKind == JsonValueKind.String && reason.ValueEquals("usageUnavailable")))
            return new("Quota is unavailable for the selected provider.", ReadFailure.NoQuota);

        if (status == 429 || Has(text, "too many requests", "rate limit exceeded"))
            return new("The service requested a slower refresh rate.", ReadFailure.Throttled, RetryAfter(data));
        if (status is 408 or 425 or >= 500 and <= 599 || code == -32001)
            return new("The service is temporarily unavailable.", ReadFailure.Service, RetryAfter(data));
        if (status is >= 400 and < 500)
            return new("The CLI request was not accepted. Check client settings.");

        if (Has(text, "timed out", "timeout", "error sending request", "network error",
            "network is unreachable", "connection reset", "connection refused", "broken pipe",
            "connection closed", "dns error", "failed to connect", "name resolution",
            "transport error", "connect error", "econnreset", "etimedout", "enotfound"))
            return new("The CLI could not reach the service.", ReadFailure.Network);

        // An opaque internal error on the quota read can also wrap a backend
        // request failure. Do not treat an unknown handshake as retryable.
        if (quotaRead && (code is -32603 or -32000 || text.StartsWith("failed to fetch codex rate limits", StringComparison.Ordinal)))
            return new("The service could not return quota.", ReadFailure.Service);
        return new("Unrecognized CLI error response.");
    }

    private static bool Has(string text, params string[] markers) =>
        Array.Exists(markers, marker => text.Contains(marker, StringComparison.Ordinal));

    private static bool Integer(JsonElement obj, string key, out int value)
    {
        value = 0;
        return obj.ValueKind == JsonValueKind.Object && obj.TryGetProperty(key, out var field) &&
               field.ValueKind == JsonValueKind.Number && field.TryGetInt32(out value);
    }

    private static TimeSpan? RetryAfter(JsonElement data)
    {
        if ((Integer(data, "retryAfterSeconds", out int seconds) || Integer(data, "retry_after_seconds", out seconds))
            && seconds is > 0 and <= 86400) return TimeSpan.FromSeconds(seconds);
        return null;
    }
}
