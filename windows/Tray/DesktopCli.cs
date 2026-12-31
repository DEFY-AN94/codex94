using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

namespace Codex94.Tray;

// Only called by the Find button. Query one package family, never enumerate
// installations or search PATH. Selection and every read still check the file.
internal static class DesktopCli
{
    private const string Family = "OpenAI.Codex_2p2nqsd0c76g0";
    private const int InsufficientBuffer = 122;

    [DllImport("kernel32.dll", ExactSpelling = true, CharSet = CharSet.Unicode)]
    private static extern int GetPackagesByPackageFamily(string family, ref uint count,
        [Out] IntPtr[]? names, ref uint length, [Out] StringBuilder? buffer);

    [DllImport("kernel32.dll", ExactSpelling = true, CharSet = CharSet.Unicode)]
    private static extern int GetPackagePathByFullName(string name, ref uint length, [Out] StringBuilder? path);

    internal static string? Find()
    {
        uint count = 0, length = 0;
        if (GetPackagesByPackageFamily(Family, ref count, null, ref length, null) != InsufficientBuffer ||
            count != 1 || length is 0 or > 256) return null;
        var name = new StringBuilder((int)length);
        if (GetPackagesByPackageFamily(Family, ref count, new IntPtr[1], ref length, name) != 0 ||
            count != 1 || name.Length == 0) return null;

        length = 0;
        if (GetPackagePathByFullName(name.ToString(), ref length, null) != InsufficientBuffer ||
            length is 0 or > 32768) return null;
        var root = new StringBuilder((int)length);
        if (GetPackagePathByFullName(name.ToString(), ref length, root) != 0 || root.Length == 0) return null;
        return Path.Combine(root.ToString(), "app", "resources", "codex.exe");
    }
}
