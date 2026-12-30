namespace Codex94.QuotaProbe;

internal static class Program
{
    public static async Task<int> Main(string[] args)
    {
        Console.OutputEncoding = new System.Text.UTF8Encoding(false);
        bool useCurrent = args is ["--read-once", _, "--use-current-codex-home"];
        if (!useCurrent && args is not ["--read-once", _])
        {
            Console.WriteLine("Codex94 Windows probe · no automatic reads");
            Console.WriteLine("Usage: Codex94.QuotaProbe.exe --read-once <absolute path to a trusted codex.exe> [--use-current-codex-home]");
            Console.WriteLine("By default a nonempty CODEX_HOME blocks the read. The option requires the current");
            Console.WriteLine("process's existing local directory on a fixed drive, without links. No path argument");
            Console.WriteLine("or fallback is allowed. Only the CLI version check and app-server receive it.");
            Console.WriteLine("Uses the CLI's current login. Keep the resulting quota output private.");
            return args is [] or ["--help"] ? 0 : 2;
        }
        if (!OperatingSystem.IsWindows()) return Fail("Windows required.", 2);
        using var stop = new CancellationTokenSource();
        ConsoleCancelEventHandler cancel = (_, e) => { e.Cancel = true; stop.Cancel(); };
        Console.CancelKeyPress += cancel;
        DirectoryInfo? scratch = null;
        try
        {
            string path = args[1];
            if (!IsNativeCodex(path))
                return Fail("Choose a trusted, local codex.exe. Paths to scripts, directories and aliases are unsupported.", 2);
            if (!CurrentCodexHome.TrySelect(useCurrent, out var home))
                return Fail(useCurrent ? "A valid current local Codex home is required."
                                       : "Custom Codex homes require explicit opt-in.", 2);

            scratch = Directory.CreateTempSubdirectory("Codex94-probe-");
            var quota = await AppServer.ReadOnceAsync(path, scratch.FullName, stop.Token, home: home);
            Console.WriteLine(quota.Display(DateTimeOffset.UtcNow));
            return 0;
        }
        catch (OperationCanceledException) { return Fail("Cancelled.", 130); }
        catch (TimeoutException) { return Fail("The CLI did not respond in time.", 3); }
        catch (ProbeException e) { return Fail(e.Message, 4); }
        // Never print process, OS, JSON or provider exceptions. They can contain
        // paths, account data or the original response.
        catch (Exception) { return Fail("Unable to complete the local CLI check.", 5); }
        finally
        {
            Console.CancelKeyPress -= cancel;
            try { scratch?.Delete(recursive: false); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
    }

    internal static bool IsNativeCodex(string path)
    {
        if (!Path.IsPathFullyQualified(path) || path.Length < 4 ||
            !char.IsAsciiLetter(path[0]) || path[1] != ':' || path.AsSpan(2).Contains(':') ||
            !string.Equals(Path.GetFileName(path), "codex.exe", StringComparison.OrdinalIgnoreCase) ||
            !string.Equals(Path.GetFullPath(path), path, StringComparison.OrdinalIgnoreCase)) return false;
        if (new DriveInfo(path[..3]).DriveType != DriveType.Fixed || !File.Exists(path)) return false;
        for (FileSystemInfo? f = new FileInfo(path); f != null;
             f = f is FileInfo file ? file.Directory : ((DirectoryInfo)f).Parent)
        {
            if ((f.Attributes & FileAttributes.ReparsePoint) != 0) return false;
        }
        return true;
    }

    private static int Fail(string message, int code)
    {
        Console.Error.WriteLine(message);
        return code;
    }
}

internal sealed class ProbeException(string message) : Exception(message);
