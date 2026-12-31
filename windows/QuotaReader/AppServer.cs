using System.Diagnostics;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Codex94.QuotaReader;

internal static class AppServer
{
    private const int MaximumOutput = 1_048_576;
    private static readonly UTF8Encoding Utf8 = new(false, true);
    private static readonly JsonDocumentOptions JsonOptions = new() { AllowDuplicateProperties = false, MaxDepth = 32 };

    internal static async Task<Quota> ReadOnceAsync(string executable, string directory, CancellationToken token,
                                                   TimeSpan? timeout = null,
                                                   CurrentCodexHome? home = null)
    {
        bool summaryOnly = await RunAsync(executable, directory, ["--version"], timeout ?? TimeSpan.FromSeconds(5),
            token, home, static () => ReadStage.Version,
            async (process, ct) => {
                var bytes = await new Frames(process.StandardOutput.BaseStream, 256).NextAsync(ct).ConfigureAwait(false);
                var version = Regex.Match(Utf8.GetString(bytes), @"\Acodex-cli ([0-9]+\.[0-9]+\.[0-9]+)(?:[-+][a-zA-Z0-9.+-]+)?\z",
                                          RegexOptions.CultureInvariant, TimeSpan.FromMilliseconds(100));
                if (!version.Success || !Version.TryParse(version.Groups[1].Value, out var core))
                    throw new ProbeException("Unexpected CLI version output.", ReadFailure.Version);
                await process.WaitForExitAsync(ct).ConfigureAwait(false);
                if (process.ExitCode != 0) throw new ProbeException("CLI version check failed.", ReadFailure.Version);
                // The 0.180 schema allows skipping the independent detail request
                // while keeping availableCount. Older clients retain the original RPC.
                return core >= new Version(0, 180, 0);
            }).ConfigureAwait(false);

        // app-server's default transport is local stdio. No shell, TCP listener,
        // interactive approvals, account metadata, chat or version-dependent login flow.
        var stage = ReadStage.Initialize;
        return await RunAsync(executable, directory, ["-s", "read-only", "-a", "never", "app-server"],
            timeout ?? TimeSpan.FromSeconds(30), token, home, () => stage, async (process, ct) => {
                var frames = new Frames(process.StandardOutput.BaseStream, MaximumOutput);
                var input = process.StandardInput;
                input.NewLine = "\n";
                await input.WriteLineAsync(JsonSerializer.Serialize(new {
                    id = 1, method = "initialize",
                    @params = new { clientInfo = new { name = "codex94_windows_probe", title = "Codex94", version = "0.1.0" } }
                }).AsMemory(), ct).ConfigureAwait(false);
                using var hello = await frames.ReceiveAsync(1, ct).ConfigureAwait(false);
                await input.WriteLineAsync("""{"method":"initialized"}""".AsMemory(), ct).ConfigureAwait(false);
                stage = ReadStage.Quota;
                string request = summaryOnly
                    ? """{"id":2,"method":"account/rateLimits/read","params":{"excludeResetCreditDetails":true}}"""
                    : """{"id":2,"method":"account/rateLimits/read"}""";
                await input.WriteLineAsync(request.AsMemory(), ct).ConfigureAwait(false);
                using var reply = await frames.ReceiveAsync(2, ct).ConfigureAwait(false);
                return Quota.Parse(reply.RootElement.GetProperty("result"));
            }).ConfigureAwait(false);
    }

    private static async Task<T> RunAsync<T>(string exe, string directory, string[] args, TimeSpan timeout,
                                             CancellationToken token, CurrentCodexHome? home, Func<ReadStage> stage,
                                             Func<Process, CancellationToken, Task<T>> read)
    {
        var start = new ProcessStartInfo(exe) {
            WorkingDirectory = directory, UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true,
            StandardInputEncoding = Utf8, StandardOutputEncoding = Utf8, StandardErrorEncoding = Utf8
        };
        foreach (var arg in args) start.ArgumentList.Add(arg);
        start.Environment.Clear();
        foreach (var key in new[] { "SystemRoot", "WINDIR", "USERPROFILE", "LOCALAPPDATA", "APPDATA", "TEMP", "TMP" })
            if (Environment.GetEnvironmentVariable(key) is { Length: > 0 } value) start.Environment[key] = value;
        start.Environment["PATH"] = Environment.SystemDirectory;
        home?.ApplyTo(start);
        token.ThrowIfCancellationRequested();
        using var process = Process.Start(start) ?? throw new ProbeException("Unable to start the CLI.", ReadFailure.Transport);
        using var lifetime = CancellationTokenSource.CreateLinkedTokenSource(token);
        lifetime.CancelAfter(timeout);
        // Drain without accumulating or interpreting stderr, even if it is not UTF-8.
        Task drain = process.StandardError.BaseStream.CopyToAsync(Stream.Null, lifetime.Token);
        try
        {
            return await read(process, lifetime.Token).WaitAsync(lifetime.Token).ConfigureAwait(false);
        }
        catch (OperationCanceledException) when (!token.IsCancellationRequested)
        {
            throw new ProbeTimeoutException(stage());
        }
        finally
        {
            try { process.StandardInput.Close(); }
            catch (IOException) { }
            if (!process.HasExited && (lifetime.IsCancellationRequested || !process.WaitForExit(300)))
            {
                try { process.Kill(entireProcessTree: true); }
                catch (InvalidOperationException) when (process.HasExited) { }
                if (!process.WaitForExit(2000)) throw new ProbeException("CLI shutdown could not be confirmed.");
            }
            lifetime.Cancel();
            try { await drain.WaitAsync(TimeSpan.FromSeconds(1)).ConfigureAwait(false); }
            catch (Exception ex) when (ex is IOException or OperationCanceledException or TimeoutException) { }
        }
    }

    private sealed class Frames(Stream stream, int remaining)
    {
        private readonly byte[] buffer = new byte[8192];
        private int offset, count;

        // Bound the whole conversation, including unrelated notifications.
        // Parse raw bytes only after finding LF, including across UTF-8 splits.
        public async Task<byte[]> NextAsync(CancellationToken ct)
        {
            using var line = new MemoryStream();
            while (true)
            {
                if (offset == count)
                {
                    if (remaining == 0) throw new ProbeException("CLI output exceeded the limit.");
                    count = await stream.ReadAsync(buffer.AsMemory(0, Math.Min(buffer.Length, remaining)), ct).ConfigureAwait(false);
                    if (count == 0) throw new ProbeException("The CLI closed before completing the read.", ReadFailure.Transport);
                    offset = 0;
                    remaining -= count;
                }
                int lf = Array.IndexOf(buffer, (byte)'\n', offset, count - offset);
                int end = lf < 0 ? count : lf;
                line.Write(buffer, offset, end - offset);
                offset = end;
                if (lf < 0) continue;
                offset++;
                if (line.Length > 0 && line.GetBuffer()[line.Length - 1] == '\r') line.SetLength(line.Length - 1);
                return line.ToArray();
            }
        }

        public async Task<JsonDocument> ReceiveAsync(int id, CancellationToken ct)
        {
            for (int i = 0; i < 64; i++)
            {
                var bytes = await NextAsync(ct).ConfigureAwait(false);
                JsonDocument doc;
                try { doc = JsonDocument.Parse(bytes, JsonOptions); }
                catch (JsonException) { throw new ProbeException("Unexpected CLI response format."); }
                var obj = doc.RootElement;
                if (obj.ValueKind == JsonValueKind.Object)
                {
                    bool hasId = obj.TryGetProperty("id", out var value);
                    bool hasMethod = obj.TryGetProperty("method", out _);
                    if (!hasId && hasMethod)
                    {
                        doc.Dispose();
                        continue;
                    }
                    if (!hasMethod && hasId && value.ValueKind == JsonValueKind.Number && value.TryGetInt32(out int n))
                    {
                        if (n != id) { doc.Dispose(); continue; }
                        if (obj.TryGetProperty("error", out var error))
                        {
                            using (doc)
                            {
                                if (obj.TryGetProperty("result", out _))
                                    throw new ProbeException("Ambiguous CLI response.");
                                throw RpcFailure.Classify(error, quotaRead: id == 2);
                            }
                        }
                        if (obj.TryGetProperty("result", out var result) && result.ValueKind == JsonValueKind.Object)
                            return doc;
                    }
                }
                doc.Dispose();
                throw new ProbeException("Unexpected CLI response. No action approved.");
            }
            throw new ProbeException("Too many unrelated responses.");
        }
    }
}
