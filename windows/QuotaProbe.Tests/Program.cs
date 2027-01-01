using System.Diagnostics;
using System.Text;
using System.Text.Json;
using Codex94.QuotaReader;

// The test executable is also the fixture child. It has no locator, real CLI
// path, provider state or dependency on the host's sign-in.
internal static class Program
{
    private const string Sentinel = "synthetic-private-text";
    private const string Weekly = """{"usedPercent":27,"windowDurationMins":10080,"resetsAt":2000000000}""";
    private static int assertions;
    private static void Check(bool ok, string reason)
    {
        if (!ok) throw new InvalidOperationException(reason);
        assertions++;
    }

    public static async Task<int> Main(string[] args)
    {
        if (args.Length > 0) return await FakeServer(args);
        TestWindows();
        TestRpcErrors();
        string self = Environment.ProcessPath!;
        Check(Path.GetFileNameWithoutExtension(self) != "dotnet", "Use the test apphost, not a DLL.");
        var root = Directory.CreateTempSubdirectory("QuotaProbe-tests-");
        try
        {
            Environment.SetEnvironmentVariable("CODEX94_SYNTHETIC_ENV", Sentinel);
            if (OperatingSystem.IsWindows())
            {
                CheckPathRules(root.FullName);
                await CheckWindowsCommand(self);
            }
            foreach (string name in new[] { "weekly", "legacy-client", "notifications", "split", "stderr", "linger" })
            {
                var quota = await Read(name);
                Check(quota.Weekly?.Remaining == 73 && quota.FiveHour == null, name);
                Check(!quota.Display(DateTimeOffset.UnixEpoch).Contains(Sentinel), "Redaction");
                Check(File.Exists(Path.Combine(root.FullName, name, "handshake-ok")), "Missing handshake");
            }
            foreach (var (scenario, kind) in new[] {
                ("network", ReadFailure.Network), ("down", ReadFailure.Service),
                ("auth-required", ReadFailure.Rejected), ("throttle", ReadFailure.Throttled),
                ("ambiguous", ReadFailure.Protocol), ("invalid-params", ReadFailure.Version) })
            {
                try { await Read(scenario); throw new InvalidOperationException("Failed RPC became success"); }
                catch (ProbeException ex)
                {
                    Check(ex.Failure == kind, scenario + " mapped to " + ex.Failure);
                    Check(!ex.Message.Contains(Sentinel), "RPC message reached the UI");
                    if (kind == ReadFailure.Throttled) Check(ex.RetryAfter == TimeSpan.FromSeconds(90), "Backoff not propagated");
                }
            }
            foreach (string name in new[] { "wrong-version", "version-exit", "corrupt", "login",
                       "approval", "duplicate-id", "wrong-id", "missing", "flood", "oversize", "early-exit" })
            {
                try { await Read(name); throw new InvalidOperationException("Unexpected success: " + name); }
                catch (ProbeException ex) { Check(!ex.Message.Contains(Sentinel), "Leaked provider text"); }
                if (name is "wrong-version" or "version-exit")
                    Check(!File.Exists(Path.Combine(root.FullName, name, "server-pid")), "Failed version allowed a launch");
            }
            foreach (var (scenario, stage) in new[] { ("slow-version", ReadStage.Version),
                ("slow-init", ReadStage.Initialize), ("slow", ReadStage.Quota) })
            {
                try { await Read(scenario, TimeSpan.FromSeconds(3)); throw new InvalidOperationException("No timeout"); }
                catch (ProbeTimeoutException ex)
                {
                    Check(ex.Stage == stage && !ex.Message.Contains(Sentinel), "Timeout stage " + scenario);
                }
            }
            using var cts = new CancellationTokenSource();
            var pending = Read("cancel", token: cts.Token);
            var marker = Path.Combine(root.FullName, "cancel", "handshake-ok");
            var timer = Stopwatch.StartNew();
            while (!File.Exists(marker) && !pending.IsCompleted && timer.Elapsed < TimeSpan.FromSeconds(10))
                await Task.Delay(10);
            cts.Cancel();
            try { await pending; throw new InvalidOperationException("No cancellation"); }
            catch (OperationCanceledException) { Check(File.Exists(marker), "Cancellation before handshake"); }
            try { await Read("pre-cancel", token: cts.Token); throw new InvalidOperationException("No cancellation"); }
            catch (OperationCanceledException)
            {
                Check(!File.Exists(Path.Combine(root.FullName, "pre-cancel", "version-ok")), "Cancelled launch");
            }
            Console.WriteLine($"PASS · {assertions} assertions · synthetic app-server and quota projection · {Environment.OSVersion.Platform}");
            return 0;
        }
        finally
        {
            Environment.SetEnvironmentVariable("CODEX94_SYNTHETIC_ENV", null);
            root.Delete(recursive: true);
        }

        async Task<Quota> Read(string name, TimeSpan? timeout = null, CancellationToken token = default)
        {
            var dir = root.CreateSubdirectory(name).FullName;
            try { return await AppServer.ReadOnceAsync(self, dir, token, timeout); }
            finally
            {
                Check(!File.Exists(Path.Combine(dir, "unexpected-input")), "Unexpected request");
                var pid = Path.Combine(dir, "server-pid");
                if (File.Exists(pid))
                {
                    try
                    {
                        using var child = Process.GetProcessById(int.Parse(File.ReadAllText(pid)));
                        Check(child.HasExited, "Child still running");
                    }
                    catch (ArgumentException) { Check(true, "Child gone"); }
                }
                if (name is "slow" or "cancel" or "linger")
                    Check(File.Exists(Path.Combine(dir, "handshake-ok")), "Unexercised server teardown");
            }
        }
    }

    // The only executable we stage as codex.exe is this suite's own apphost.
    // No PATH lookup. File.Copy refuses a pre-existing destination.
    private static async Task CheckWindowsCommand(string self)
    {
        var host = AppContext.BaseDirectory;
        var probe = Path.Combine(host, "Codex94.QuotaProbe.exe");
        var fake = Path.Combine(host, "codex.exe");
        // The first (default-home) launch must never use another run's markers.
        if (Path.Exists(SyntheticHome)) throw new InvalidOperationException("Fixture already exists");
        File.Copy(self, fake, overwrite: false);
        try
        {
            var start = new ProcessStartInfo(probe)
            {
                UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true,
                StandardOutputEncoding = Encoding.UTF8, StandardErrorEncoding = Encoding.UTF8
            };
            start.ArgumentList.Add("--read-once");
            start.ArgumentList.Add(fake);
            start.Environment.Remove("CODEX_HOME");
            using var child = Process.Start(start)!;
            var text = child.StandardOutput.ReadToEndAsync();
            var errors = child.StandardError.ReadToEndAsync();
            try { await child.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(35)); }
            finally { if (!child.HasExited) child.Kill(entireProcessTree: true); }
            var result = await text;
            Check(child.ExitCode == 0 && (await errors).Length == 0, "Native probe exit");
            Check(result.Contains("Weekly") && result.Contains("73% remaining"), "Native projection");
            Check(!result.Contains(Sentinel) && !result.Contains(host), "Native output privacy");
            Console.WriteLine("Windows --read-once passed using the synthetic native test apphost.");
            int baseline = assertions;
            await CheckCurrentHome(probe, fake);
            Console.WriteLine($"Current home checks passed: {assertions - baseline} assertions.");
        }
        finally { File.Delete(fake); }
    }

    private const string HomeFlag = "--use-current-codex-home";
    private static string SyntheticHome => Path.Combine(AppContext.BaseDirectory, Sentinel + " 中文 home");

    private static async Task CheckCurrentHome(string probe, string fake)
    {
        string home = SyntheticHome;
        if (Path.Exists(home)) throw new InvalidOperationException("Fixture already exists");
        Directory.CreateDirectory(home);
        string version = Path.Combine(home, "version");
        string server = Path.Combine(home, "server");
        try
        {
            await Run(home, optIn: false, success: false);
            await Run(null, optIn: true, success: false);
            string root = Path.GetPathRoot(home)!;
            foreach (string invalid in new[] {
                "", " ", Sentinel, root[..2] + Sentinel, @"\" + Sentinel, root, fake,
                Path.Combine(home, "missing"), home + ":stream", home + @"\.",
                home + @"\..\候选", home + @"\..\" + Path.GetFileName(home),
                home + " ", home + ".", home + @"\NUL.txt", home + @"\COM1",
                @"\\invalid.example\share\" + Sentinel, @"\\?\" + home, @"\\.\" + home,
                home.Replace('\\', '/'), home + @"\\child"
            }) await Run(invalid, optIn: true, success: false);
            await Run(home, optIn: true, success: false, extra: home);
            await Run(home, optIn: true, success: false, extra: HomeFlag);
            await Run(home, optIn: true, success: true);
        }
        finally
        {
            File.Delete(version);
            File.Delete(server);
            Directory.Delete(home);
        }

        async Task Run(string? value, bool optIn, bool success, string? extra = null)
        {
            var start = new ProcessStartInfo(probe)
            {
                UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true,
                StandardOutputEncoding = Encoding.UTF8, StandardErrorEncoding = Encoding.UTF8
            };
            start.ArgumentList.Add("--read-once");
            start.ArgumentList.Add(fake);
            if (optIn) start.ArgumentList.Add(HomeFlag);
            if (extra != null) start.ArgumentList.Add(extra);
            if (value == null) start.Environment.Remove("CODEX_HOME");
            else start.Environment["CODEX_HOME"] = value;
            start.Environment["CODEX94_SYNTHETIC_ENV"] = Sentinel;

            using var child = Process.Start(start)!;
            var stdout = child.StandardOutput.ReadToEndAsync();
            var stderr = child.StandardError.ReadToEndAsync();
            try { await child.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(35)); }
            finally { if (!child.HasExited) child.Kill(entireProcessTree: true); }
            string output = await stdout, error = await stderr;
            Check(child.ExitCode == (success ? 0 : 2), "Home selection exit");
            Check(File.Exists(version) == success && File.Exists(server) == success, "Home propagation");
            Check(!(output + error).Contains(Sentinel) && !(output + error).Contains(AppContext.BaseDirectory)
                  && !(output + error).Contains("invalid.example"), "Home privacy");
            if (success)
                Check(error.Length == 0 && output.Contains("73% remaining"), "Synthetic read");
            else if (extra == null)
                Check(output.Length == 0 && error.Trim() == (optIn ? "A valid current local Codex home is required."
                    : "Custom Codex homes require explicit opt-in."), "Fixed rejection");
            else
                Check(error.Length == 0 && output.Contains("Usage:"), "No path or duplicate flag accepted");
        }
    }

    private static void CheckPathRules(string root)
    {
        var probe = Path.Combine(root, "codex.exe");
        File.WriteAllText(probe, "path validation fixture");
        Check(QuotaClient.InspectExecutable(probe) == ExecutableKind.Invalid, "Non-PE file accepted");
        File.Copy(Environment.ProcessPath!, probe, overwrite: true);
        Check(QuotaClient.InspectExecutable(probe) == ExecutableKind.Console, "Absolute native path rejected");
        foreach (var name in new[] { "codex.exe", "codex.cmd", "codex.ps1", "other.exe" })
            Check(QuotaClient.InspectExecutable(name) == ExecutableKind.Invalid, "Bare executable accepted");
        foreach (var name in new[] { "codex.cmd", "codex.ps1", "other.exe" })
        {
            var item = Path.Combine(root, name);
            File.WriteAllText(item, "not executed");
            Check(QuotaClient.InspectExecutable(item) == ExecutableKind.Invalid, "Script or unrelated executable accepted");
        }
        Check(QuotaClient.InspectExecutable(probe + ":extra") == ExecutableKind.Invalid, "Stream path accepted");
    }

    private static void TestWindows()
    {
        static Quota Parse(string json)
        {
            using var obj = JsonDocument.Parse(json);
            return Quota.Parse(obj.RootElement);
        }

        var q = Parse("""{"rateLimits":{"primary":{"usedPercent":100,"windowDurationMins":300},"secondary":{"usedPercent":0,"windowDurationMins":10080}}}""");
        Check(q.FiveHour?.Remaining == 0 && q.Weekly?.Remaining == 100, "True zero and 100");
        Check(q.Weekly?.Reset is null, "Unknown reset");
        Check(q.ResetCredits == null, "Missing credits must remain unknown");
        foreach (string count in new[] { "0", "7", "-1", "1.2", "null", "false", "\"3\"", "2147483648" })
        {
            var item = Parse("""{"rateLimits":{"secondary":""" + Weekly +
                """},"rateLimitResetCredits":{"credits":[{},{}],"availableCount":""" + count + "}}");
            Check(item.ResetCredits == (count == "0" ? 0 : count == "7" ? 7 : (int?)null), "Strict credit count");
        }
        q = Parse("""{"rateLimits":{"limitId":"base","primary":{"windowDurationMins":300,"usedPercent":10}},"rateLimitsByLimitId":{"base":{"primary":{"windowDurationMins":300,"usedPercent":54},"secondary":{"windowDurationMins":60,"usedPercent":99}},"other":{"primary":{"windowDurationMins":300,"usedPercent":99}}},"ordinaryUsageAllowed":false}""");
        Check(q.FiveHour?.Remaining == 46 && q.OtherWindow && q.Allowed == false, "Default bucket or restriction");
        Check(q.Display(DateTimeOffset.UtcNow).Contains("restricted"), "Suppressed restriction");
        q = Parse("""{"rateLimitsByLimitId":{"codex":{"primary":{"windowDurationMins":10080,"usedPercent":31,"resetsAt":2000000000}}}}""");
        Check(q.FiveHour == null && q.Weekly?.Remaining == 69 && q.Allowed == null, "Weekly only");
        var reset = DateTimeOffset.FromUnixTimeSeconds(2_000_000_000);
        Check(q.Display(reset.AddSeconds(-1)).Contains("69%"), "Before reset");
        Check(!q.Display(reset).Contains('%'), "Expired quota reported as current");
        foreach (var invalid in new[] { "true","-1","101","1.3","null","9223372036854775808","\"90\"" })
        {
            try { Parse("""{"rateLimits":{"primary":{"windowDurationMins":300,"usedPercent":""" + invalid + "}}}");
                  throw new InvalidOperationException("Invalid percentage accepted"); }
            catch (ProbeException) { Check(true,"Rejected bad percentage"); }
        }
        foreach (var minutes in new[] { 15, 60, 1440 })
        {
            try { Parse("""{"rateLimits":{"primary":{"usedPercent":42,"windowDurationMins":""" + minutes + "}}}");
                  throw new InvalidOperationException("Other duration treated as supported quota"); }
            catch (ProbeException e) { Check(e.Message.Contains("Unsupported"),"Incorrect duration error"); }
        }
    }

    private static void TestRpcErrors()
    {
        foreach (var (code, message, kind) in new[] {
            (-32603, "failed to fetch codex rate limits: error sending request for url", ReadFailure.Network),
            (-32603, "timed out", ReadFailure.Network),
            (-32603, "DNS error", ReadFailure.Network),
            (-32603, "connection reset by peer", ReadFailure.Network),
            (-32603, "failed to fetch codex rate limits: GET usage failed: 502 Bad Gateway; body=login required", ReadFailure.Service),
            (-32603, "failed to fetch codex rate limits: no snapshots returned", ReadFailure.NoQuota),
            (-32603, "GET usage failed: 401 Unauthorized; body=network error", ReadFailure.Rejected),
            (-32603, "HTTP/2 403", ReadFailure.Rejected),
            (-32603, "HTTP 429", ReadFailure.Throttled),
            (-32603, "HTTP 408", ReadFailure.Service),
            (-32603, "internal error", ReadFailure.Service),
            (-32001, "Server overloaded", ReadFailure.Service),
            (-32600, "chatgpt authentication required to read rate limits", ReadFailure.Rejected),
            (-32600, "invalid request", ReadFailure.Version),
            (-32602, "invalid params", ReadFailure.Version),
            (-32601, "method not found", ReadFailure.Version),
            (401, "timeout", ReadFailure.Rejected),
            (403, "error sending request", ReadFailure.Rejected),
            (429, "too many requests", ReadFailure.Throttled),
            (503, "unavailable", ReadFailure.Service),
            (404, "not found", ReadFailure.Protocol),
            (17, "unrecognized error", ReadFailure.Protocol) })
        {
            using var doc = JsonDocument.Parse(JsonSerializer.Serialize(new {code, message = message + " " + Sentinel}));
            var failure = RpcFailure.Classify(doc.RootElement, true);
            Check(failure.Failure == kind, $"Unexpected classification {code} -> {failure.Failure}, expected {kind}");
            Check(!failure.Message.Contains(Sentinel), "Provider text leaked");
        }
        foreach (string invalid in new[] { "null", "[]", "{}", """{"message":"timeout"}""",
                       """{"code":"-32603","message":"timeout"}""", """{"code":-32603,"message":true}""" })
        {
            using var doc = JsonDocument.Parse(invalid);
            Check(RpcFailure.Classify(doc.RootElement, true).Failure == ReadFailure.Protocol, "Malformed error is not retryable");
        }
        using var opaque = JsonDocument.Parse("""{"code":-32603,"message":"unknown"}""");
        Check(RpcFailure.Classify(opaque.RootElement, false).Failure == ReadFailure.Protocol, "Unknown handshake was retried");
        using var denied = JsonDocument.Parse("""{"code":-32603,"message":"timeout","data":{"httpStatusCode":401}}""");
        Check(RpcFailure.Classify(denied.RootElement, true).Failure == ReadFailure.Rejected, "Authentication took lower priority");
        using var limited = JsonDocument.Parse("""{"code":-32603,"message":"busy","data":{"statusCode":503,"retryAfterSeconds":75}}""");
        Check(RpcFailure.Classify(limited.RootElement, true).RetryAfter == TimeSpan.FromSeconds(75), "Server delay lost");
        using var badDelay = JsonDocument.Parse("""{"code":429,"message":"busy","data":{"retryAfterSeconds":2147483647}}""");
        Check(RpcFailure.Classify(badDelay.RootElement, true).RetryAfter == null, "Hostile delay accepted");
    }

    private static async Task<int> FakeServer(string[] args)
    {
        string name = Path.GetFileName(Environment.CurrentDirectory);
        bool commandTest = name.StartsWith("Codex94-probe-", StringComparison.Ordinal);
        if (commandTest)
        {
            bool custom = Directory.Exists(SyntheticHome);
            if (Environment.GetEnvironmentVariable("CODEX_HOME") != (custom ? SyntheticHome : null)) return 95;
            if (custom)
            {
                string marker = args is ["--version"] ? "version" : "server";
                using var file = File.Open(Path.Combine(SyntheticHome, marker), FileMode.CreateNew, FileAccess.Write);
            }
        }
        if (Environment.GetEnvironmentVariable("CODEX94_SYNTHETIC_ENV") != null) return 90;
        Console.OutputEncoding = new UTF8Encoding(false);
        if (args is ["--version"])
        {
            if (!commandTest) File.WriteAllText("version-ok", "");
            if (name == "slow-version") await Task.Delay(30_000);
            Console.WriteLine(name == "wrong-version" ? Sentinel : name == "legacy-client"
                ? "codex-cli 0.179.0" : "codex-cli 0.180.0-alpha.5.1");
            return name == "version-exit" ? 1 : 0;
        }
        if (args is not ["-s", "read-only", "-a", "never", "app-server"] ||
            (!commandTest && !File.Exists("version-ok"))) return 91;
        if (!commandTest) File.WriteAllText("server-pid", Environment.ProcessId.ToString());
        if (name == "early-exit") return 0;
        if (name == "stderr") Console.Error.Write(new string('x', 250_000));
        if (!Request("initialize", 1)) return 92;
        if (name == "slow-init") await Task.Delay(30_000);
        Console.WriteLine("""{"id":1,"result":{}}""");
        if (!Request("initialized", null) || !Request("account/rateLimits/read", 2)) return 93;
        if (!commandTest) File.WriteAllText("handshake-ok", "");
        string ok = "{\"id\":2,\"result\":{\"accountId\":\"" + Sentinel +
                    "\",\"rateLimits\":{\"secondary\":" + Weekly + "}}}";
        switch (name)
        {
            case "network": Console.WriteLine(Rpc(-32603, "error sending request for url")); break;
            case "down": Console.WriteLine(Rpc(-32603, "HTTP 503")); break;
            case "auth-required": Console.WriteLine(Rpc(-32600, "authentication required")); break;
            case "throttle": Console.WriteLine(Rpc(429, "Too many requests")); break;
            case "invalid-params": Console.WriteLine(Rpc(-32602, "invalid params")); break;
            case "ambiguous": Console.WriteLine("""{"id":2,"error":{"code":-32603,"message":"timeout"},"result":{}}"""); break;
            case "slow": case "cancel": await Task.Delay(30_000); break;
            case "corrupt": Console.WriteLine("{" + Sentinel); break;
            case "missing": Console.WriteLine("""{"id":2,"result":null}"""); break;
            case "wrong-id": Console.WriteLine(ok.Replace("\"id\":2","\"id\":true")); break;
            case "duplicate-id": Console.WriteLine(ok.Replace("\"id\":2","\"id\":9,\"id\":2")); break;
            case "login": Console.WriteLine("{\"id\":2,\"error\":{\"message\":\"" + Sentinel + "\"}}"); break;
            case "approval": Console.WriteLine("""{"id":2,"method":"item/commandExecution/requestApproval"}"""); break;
            case "flood": for (int i=0; i<65; i++) Console.WriteLine("""{"method":"notice"}"""); break;
            case "oversize": Console.WriteLine(new string('x', 1_048_577)); break;
            case "notifications":
                Console.WriteLine("""{"method":"account/rateLimits/updated","params":{}}""");
                Console.WriteLine("""{"id":99,"result":{}}""");
                Console.WriteLine(ok); break;
            case "split":
                var message = Encoding.UTF8.GetBytes(ok.Replace(Sentinel, "合成")+"\r\n");
                var output = Console.OpenStandardOutput();
                foreach (var b in message) await output.WriteAsync(new byte[] { b });
                break;
            default: Console.WriteLine(ok); break;
        }
        if (name == "linger") await Task.Delay(30_000);
        if (Console.ReadLine() == null) return 0;
        if (!commandTest) File.WriteAllText("unexpected-input", "");
        return 94;

        static string Rpc(int code, string message) => JsonSerializer.Serialize(new {
            id = 2, error = new { code, message = message + " " + Sentinel, data = new { retryAfterSeconds = 90 } }
        });

        bool Request(string method, int? id)
        {
            using var doc = JsonDocument.Parse(Console.ReadLine() ?? "{}");
            var obj = doc.RootElement;
            if (obj.GetProperty("method").GetString() != method ||
                (id == null ? obj.TryGetProperty("id", out _) : obj.GetProperty("id").GetInt32() != id)) return false;
            if (id == 1) return obj.GetProperty("params").TryGetProperty("clientInfo", out _);
            if (id == 2 && name != "legacy-client")
                return obj.GetProperty("params").GetRawText() == """{"excludeResetCreditDetails":true}""";
            return !obj.TryGetProperty("params", out _);
        }
    }
}
