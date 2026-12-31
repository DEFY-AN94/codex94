using System.Reflection.PortableExecutable;

namespace Codex94.QuotaReader;

public enum ReadFailure
{
    Executable, GraphicalApp, Home, Version, Rejected, NoQuota, Protocol, Transport,
    Network, Service, Throttled
}
public enum ExecutableKind { Invalid, GraphicalApp, Console }
public enum ReadStage { Version, Initialize, Quota }

public sealed class ProbeTimeoutException : TimeoutException
{
    public ReadStage Stage { get; }

    internal ProbeTimeoutException(ReadStage stage) : base(stage switch
    {
        ReadStage.Version => "CLI version check timed out.",
        ReadStage.Initialize => "CLI initialization timed out.",
        _ => "Quota request timed out."
    }) => Stage = stage;
}

// Messages are fixed by this assembly. Never forward a provider, filesystem or OS error.
public sealed class ProbeException : Exception
{
    public ReadFailure Failure { get; }
    public TimeSpan? RetryAfter { get; }

    internal ProbeException(string message, ReadFailure failure = ReadFailure.Protocol, TimeSpan? retryAfter = null) : base(message)
    {
        Failure = failure;
        RetryAfter = retryAfter;
    }
}

public static class QuotaClient
{
    // Both front ends pass through the same checks on EVERY read, including retries.
    public static async Task<Quota> ReadOnceAsync(string path, bool useCurrentHome, CancellationToken token)
    {
        token.ThrowIfCancellationRequested();
        var kind = InspectExecutable(path);
        if (kind == ExecutableKind.GraphicalApp)
            throw new ProbeException(@"This is a desktop application. Select the CLI under app\resources\codex.exe.",
                                     ReadFailure.GraphicalApp);
        if (kind != ExecutableKind.Console)
            throw new ProbeException("Choose a trusted, local codex.exe. Paths to scripts, directories and aliases are unsupported.",
                                     ReadFailure.Executable);
        if (!CurrentCodexHome.TrySelect(useCurrentHome, out var home))
            throw new ProbeException(useCurrentHome ? "A valid current local Codex home is required."
                                                   : "Custom Codex homes require explicit opt-in.", ReadFailure.Home);

        var scratch = Directory.CreateTempSubdirectory("Codex94-probe-");
        try
        {
            return await AppServer.ReadOnceAsync(path, scratch.FullName, token, home: home).ConfigureAwait(false);
        }
        finally
        {
            try { scratch.Delete(recursive: false); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
    }

    // The packaged GUI and CLI share a case-insensitive filename. Inspect the
    // PE header before launching either. This does not establish publisher trust.
    public static ExecutableKind InspectExecutable(string path)
    {
        if (!OperatingSystem.IsWindows() || !Path.IsPathFullyQualified(path) || path.Length < 4 ||
            !char.IsAsciiLetter(path[0]) || path[1] != ':' || path[2] != '\\' || path.AsSpan(2).Contains(':') ||
            !string.Equals(Path.GetFileName(path), "codex.exe", StringComparison.OrdinalIgnoreCase)) return ExecutableKind.Invalid;
        try
        {
            if (!string.Equals(Path.GetFullPath(path), path, StringComparison.OrdinalIgnoreCase) ||
                new DriveInfo(path[..3]).DriveType != DriveType.Fixed) return ExecutableKind.Invalid;

            // Inspect ancestors before the file, without traversing a directory junction.
            for (int end = 2; end >= 0; end = path.IndexOf('\\', end + 1))
            {
                var flags = File.GetAttributes(path[..Math.Max(3, end)]);
                if ((flags & (FileAttributes.ReparsePoint | FileAttributes.Directory)) != FileAttributes.Directory)
                    return ExecutableKind.Invalid;
            }
            if ((File.GetAttributes(path) & (FileAttributes.ReparsePoint | FileAttributes.Directory)) != 0)
                return ExecutableKind.Invalid;

            using var file = File.OpenRead(path);
            using var image = new PEReader(file);
            var headers = image.PEHeaders;
            if (headers.IsDll || !headers.IsExe) return ExecutableKind.Invalid;
            return headers.PEHeader?.Subsystem switch
            {
                Subsystem.WindowsCui => ExecutableKind.Console,
                Subsystem.WindowsGui => ExecutableKind.GraphicalApp,
                _ => ExecutableKind.Invalid
            };
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException
                                   or NotSupportedException or System.Security.SecurityException or BadImageFormatException)
        {
            return ExecutableKind.Invalid;
        }
    }
}
