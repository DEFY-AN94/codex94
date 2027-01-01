using Codex94.QuotaReader;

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
        try
        {
            var quota = await QuotaClient.ReadOnceAsync(args[1], useCurrent, stop.Token).ConfigureAwait(false);
            Console.WriteLine(quota.Display(DateTimeOffset.UtcNow));
            return 0;
        }
        catch (OperationCanceledException) { return Fail("Cancelled.", 130); }
        catch (ProbeTimeoutException e) { return Fail(e.Message, 3); }
        catch (TimeoutException) { return Fail("The CLI did not respond in time.", 3); }
        catch (ProbeException e)
        {
            return Fail(e.Message, e.Failure is ReadFailure.Executable or ReadFailure.GraphicalApp or ReadFailure.Home ? 2 : 4);
        }
        // Never print process, OS, JSON or provider exceptions. They can contain
        // paths, account data or the original response.
        catch (Exception) { return Fail("Unable to complete the local CLI check.", 5); }
        finally
        {
            Console.CancelKeyPress -= cancel;
        }
    }

    private static int Fail(string message, int code)
    {
        Console.Error.WriteLine(message);
        return code;
    }
}
