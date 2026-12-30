using System.Diagnostics;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Codex94.QuotaProbe;

internal static class AppServer
{
    private const int MaximumOutput = 1_048_576;
    private static readonly UTF8Encoding Utf8 = new(false, true);
    private static readonly JsonDocumentOptions JsonOptions = new() { AllowDuplicateProperties = false, MaxDepth = 32 };

    internal static async Task<Quota> ReadOnceAsync(string executable, string directory, CancellationToken token,
                                                   TimeSpan? timeout = null,
                                                   CurrentCodexHome? home = null)
    {
        await RunAsync(executable, directory, ["--version"], timeout ?? TimeSpan.FromSeconds(5), token, home,
            async (process, ct) => {
                var bytes = await new Frames(process.StandardOutput.BaseStream, 256).NextAsync(ct);
                if (!Regex.IsMatch(Utf8.GetString(bytes), @"\Acodex-cli [0-9]+\.[0-9]+\.[0-9]+(?:[-+][a-zA-Z0-9.+-]+)?\z",
                                   RegexOptions.CultureInvariant, TimeSpan.FromMilliseconds(100)))
                    throw new ProbeException("Unexpected CLI version output.");
                await process.WaitForExitAsync(ct);
                if (process.ExitCode != 0) throw new ProbeException("CLI version check failed.");
                return true;
            });

        // app-server's default transport is local stdio. No shell, TCP listener,
        // interactive approvals, account metadata, chat or version-dependent login flow.
        return await RunAsync(executable, directory, ["-s", "read-only", "-a", "never", "app-server"],
            timeout ?? TimeSpan.FromSeconds(22), token, home, async (process, ct) => {
                var frames = new Frames(process.StandardOutput.BaseStream, MaximumOutput);
                var input = process.StandardInput;
                input.NewLine = "\n";
                await input.WriteLineAsync(JsonSerializer.Serialize(new {
                    id = 1, method = "initialize",
                    @params = new { clientInfo = new { name = "codex94_windows_probe", title = "Codex94", version = "0.1.0" } }
                }).AsMemory(), ct);
                using var hello = await frames.ReceiveAsync(1, ct);
                await input.WriteLineAsync("""{"method":"initialized"}""".AsMemory(), ct);
                await input.WriteLineAsync("""{"id":2,"method":"account/rateLimits/read"}""".AsMemory(), ct);
                using var reply = await frames.ReceiveAsync(2, ct);
                return Quota.Parse(reply.RootElement.GetProperty("result"));
            });
    }

    private static async Task<T> RunAsync<T>(string exe, string directory, string[] args, TimeSpan timeout,
                                             CancellationToken token, CurrentCodexHome? home,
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
        using var process = Process.Start(start) ?? throw new ProbeException("Unable to start the CLI.");
        using var lifetime = CancellationTokenSource.CreateLinkedTokenSource(token);
        lifetime.CancelAfter(timeout);
        // Drain without accumulating or interpreting stderr, even if it is not UTF-8.
        Task drain = process.StandardError.BaseStream.CopyToAsync(Stream.Null, lifetime.Token);
        try
        {
            return await read(process, lifetime.Token).WaitAsync(lifetime.Token);
        }
        catch (OperationCanceledException) when (!token.IsCancellationRequested)
        {
            throw new TimeoutException();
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
            try { await drain.WaitAsync(TimeSpan.FromSeconds(1)); }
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
                    count = await stream.ReadAsync(buffer.AsMemory(0, Math.Min(buffer.Length, remaining)), ct);
                    if (count == 0) throw new ProbeException("The CLI closed before completing the read.");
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
                var bytes = await NextAsync(ct);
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
                        if (obj.TryGetProperty("error", out _))
                        {
                            doc.Dispose();
                            throw new ProbeException("CLI rejected the request. Check login and version in Codex.");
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
