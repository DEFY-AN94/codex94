using System.Diagnostics;

namespace Codex94.QuotaReader;

// Only a successfully checked process value can reach either CLI invocation.
internal sealed class CurrentCodexHome
{
    private readonly string path;
    private CurrentCodexHome(string path) => this.path = path;

    internal static bool TrySelect(bool useCurrent, out CurrentCodexHome? home)
    {
        home = null;
        string? value = Environment.GetEnvironmentVariable("CODEX_HOME");
        if (!useCurrent) return string.IsNullOrEmpty(value);
        if (string.IsNullOrEmpty(value) || !OperatingSystem.IsWindows()) return false;
        try
        {
            if (value.Length < 4 || !char.IsAsciiLetter(value[0]) ||
                value[1] != ':' || value[2] != '\\' || value.AsSpan(2).Contains(':') ||
                value.Contains('/') || !Path.IsPathFullyQualified(value)) return false;

            string[] parts = Path.TrimEndingDirectorySeparator(value)[3..].Split('\\');
            char[] invalid = Path.GetInvalidFileNameChars();
            foreach (string part in parts)
            {
                if (part.Length == 0 || part.EndsWith('.') || part.EndsWith(' ') ||
                    part.IndexOfAny(invalid) >= 0 || IsDevice(part)) return false;
            }

            string current = value[..3];
            if (!string.Equals(Path.GetFullPath(value), value, StringComparison.Ordinal) ||
                new DriveInfo(current).DriveType != DriveType.Fixed || !PlainDirectory(current)) return false;
            // Check ancestors first. Never enumerate the directory or read its contents.
            foreach (string part in parts)
            {
                current = Path.Combine(current, part);
                if (!PlainDirectory(current)) return false;
            }
            home = new CurrentCodexHome(value);
            return true;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException
                                   or NotSupportedException or System.Security.SecurityException)
        {
            return false;
        }
    }

    private static bool PlainDirectory(string directory)
    {
        var flags = File.GetAttributes(directory);
        return (flags & (FileAttributes.Directory | FileAttributes.ReparsePoint)) == FileAttributes.Directory;
    }

    private static bool IsDevice(string part)
    {
        string stem = part.Split('.', 2)[0].TrimEnd(' ').ToUpperInvariant();
        return stem is "CON" or "PRN" or "AUX" or "NUL" or "CONIN$" or "CONOUT$" ||
               (stem.Length == 4 && (stem[..3] is "COM" or "LPT") && "0123456789¹²³".Contains(stem[3]));
    }

    internal void ApplyTo(ProcessStartInfo start) => start.Environment["CODEX_HOME"] = path;
}
