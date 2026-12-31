using System;
using System.IO;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Codex94.Tray;

internal enum TrayWindow { Auto, FiveHour, Weekly }
internal enum TrayStyle { Number, Ring, DualRing }
internal readonly record struct Anchor(int X, int Y);

internal sealed record Preferences
{
    public int Schema { get; init; } = 1;
    public int Minutes { get; init; } = 5;
    public bool? Chinese { get; init; }
    public TrayWindow Window { get; init; }
    public TrayStyle Style { get; init; }
    public bool Pinned { get; init; } = true;
    public Anchor? Position { get; init; }
    public bool ShowStripOnLaunch { get; init; }
    public string? DesktopBinding { get; init; }

    internal bool Valid() => Schema == 1 && Minutes is 0 or 1 or 5 or 15 or 30 &&
        Enum.IsDefined(Window) && Enum.IsDefined(Style) &&
        (Position is not { } p || (p.X is >= -1000000 and <= 1000000 && p.Y is >= -1000000 and <= 1000000)) &&
        (DesktopBinding == null || (DesktopBinding.Length == 96 && Array.TrueForAll(DesktopBinding.ToCharArray(), char.IsAsciiHexDigit)));

    // A salted comparison tag detects a changed launch environment. It is not
    // a credential, an account identifier, a trust decision or a restorable path.
    internal static string Bind(string? home, string? salt = null)
    {
        salt ??= Convert.ToHexString(RandomNumberGenerator.GetBytes(16));
        string choice = string.IsNullOrEmpty(home) ? "default" : "custom:" + home;
        return salt + Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(salt + "\n" + choice)));
    }

    internal bool Matches(string? home) => DesktopBinding is { Length: 96 } value &&
        string.Equals(value, Bind(home, value[..32]), StringComparison.Ordinal);
}

// Only the production entry point chooses the local application directory.
// Tests inject an isolated directory or use an in-memory session.
internal sealed class PreferencesStore(string directory)
{
    private const int MaxBytes = 4096;
    private static readonly JsonSerializerOptions Format = new()
    {
        AllowDuplicateProperties = false, MaxDepth = 4, UnmappedMemberHandling = JsonUnmappedMemberHandling.Disallow
    };
    private readonly string path = Path.Combine(directory, "windows.v1.json");
    internal bool Unavailable { get; private set; }

    private void CheckDirectory(bool create)
    {
        if (!Path.IsPathFullyQualified(directory)) throw new IOException();
        if (create) Directory.CreateDirectory(directory);
        if (Directory.Exists(directory) && (File.GetAttributes(directory) & FileAttributes.ReparsePoint) != 0)
            throw new IOException();
        if (File.Exists(path) && (File.GetAttributes(path) & (FileAttributes.ReparsePoint | FileAttributes.Directory)) != 0)
            throw new IOException();
    }

    internal Preferences Load()
    {
        try
        {
            CheckDirectory(false);
            if (!File.Exists(path)) return new();
            using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read);
            if (stream.Length is 0 or > MaxBytes) throw new InvalidDataException();
            var prefs = JsonSerializer.Deserialize<Preferences>(stream, Format);
            if (prefs == null || !prefs.Valid()) throw new InvalidDataException();
            return prefs;
        }
        catch (Exception ex) when (ex is IOException or InvalidDataException or UnauthorizedAccessException or
                                   JsonException or NotSupportedException or ArgumentException or System.Security.SecurityException)
        {
            Unavailable = true;
            return new();
        }
    }

    internal void Save(Preferences prefs)
    {
        string? temporary = null;
        try
        {
            if (!prefs.Valid()) throw new InvalidDataException();
            CheckDirectory(true);
            string candidate = Path.Combine(directory, Guid.NewGuid().ToString("N") + ".tmp");
            using (var stream = new FileStream(candidate, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            {
                temporary = candidate;
                JsonSerializer.Serialize(stream, prefs, Format);
                stream.Flush(true);
            }
            File.Move(temporary, path, overwrite: true);
            temporary = null;
            Unavailable = false;
        }
        catch (Exception ex) when (ex is IOException or InvalidDataException or UnauthorizedAccessException or
                                   JsonException or NotSupportedException or ArgumentException or System.Security.SecurityException)
        {
            Unavailable = true;
        }
        finally
        {
            if (temporary != null)
            {
                try { File.Delete(temporary); }
                catch (IOException) { }
                catch (UnauthorizedAccessException) { }
            }
        }
    }
}
