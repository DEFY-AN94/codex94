using System;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using Codex94.QuotaReader;
using Forms = System.Windows.Forms;

[assembly: DefaultDllImportSearchPaths(DllImportSearchPath.System32)]

namespace Codex94.Tray;

internal static class Program
{
    [STAThread]
    private static void Main(string[] args)
    {
        // Keep the original preview's event name so opening either binary
        // reveals the active instance without starting a second monitor.
        using var signal = new EventWaitHandle(false, EventResetMode.AutoReset,
            @"Local\Codex94.WindowsPreview.Open", out bool first);
        bool trayOnly = args is ["--tray"];
        if (!first) { if (!trayOnly) signal.Set(); return; }

        Forms.Application.EnableVisualStyles();
        System.Windows.Media.RenderOptions.ProcessRenderMode = System.Windows.Interop.RenderMode.SoftwareOnly;
        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        var home = Environment.GetEnvironmentVariable("CODEX_HOME");
        var clock = TimeProvider.System;
        var directory = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Codex94");
        var session = new UsageSession((path, useHome, token) =>
            Task.Run(() => QuotaClient.ReadOnceAsync(path, useHome, token), token), clock,
            !string.IsNullOrEmpty(home), new PreferencesStore(directory), home);
        var labels = new Labels(CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "zh");
        using var host = new TrayHost(session, clock, labels, () => new TrayPanel(session, clock, labels, home));
        var listener = ThreadPool.RegisterWaitForSingleObject(signal, (_, _) =>
            app.Dispatcher.BeginInvoke(host.Open), null, Timeout.Infinite, false);
        app.Startup += (_, _) => host.Start(trayOnly);
        app.SessionEnding += (_, _) => session.Cancel();
        try { app.Run(); }
        finally { listener.Unregister(null); }
    }
}
