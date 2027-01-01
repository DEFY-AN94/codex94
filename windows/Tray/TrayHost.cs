using System;
using System.Drawing;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Threading;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

namespace Codex94.Tray;

// Native controls, all window lifetimes and the one dispatcher timer live here.
// A tray-only startup doesn't construct WPF controls until a window is requested.
internal sealed class TrayHost : IDisposable
{
    private readonly UsageSession session;
    private readonly TimeProvider clock;
    private readonly Labels systemLanguage;
    private readonly Func<TrayPanel> createPanel;
    private readonly Forms.NotifyIcon icon;
    private readonly Icon logo;
    private readonly DispatcherTimer timer = new();
    private readonly Dispatcher dispatcher = Dispatcher.CurrentDispatcher;
    private readonly Forms.ContextMenuStrip menu = new();
    private readonly Forms.ToolStripMenuItem open = new(), refresh = new(), floating = new(), settings = new();
    private readonly Forms.ToolStripMenuItem clear = new(), quit = new();
    private readonly Func<FloatingStrip> createStrip;
    private TrayPanel? panel;
    private FloatingStrip? strip;
    private Icon? customIcon;
    private TrayGlyph? shownGlyph;
    private Rectangle workArea;
    private bool flyout;
    private bool quitting;
    private bool registered;
    private long lastDismiss = -1000;
    private System.Drawing.Point dismissedAt;

    internal TrayHost(UsageSession session, TimeProvider clock, Labels labels, Func<TrayPanel> createPanel,
                      Func<FloatingStrip>? createStrip = null)
    {
        this.session = session;
        this.clock = clock;
        systemLanguage = labels;
        this.createPanel = createPanel;
        this.createStrip = createStrip ?? (() => new FloatingStrip(session));
        using var stream = typeof(TrayHost).Assembly.GetManifestResourceStream("Codex94.ico")!;
        logo = new Icon(stream, 32, 32);
        open.Click += (_, _) => ShowPanel(fromTray: true);
        refresh.Click += async (_, _) => await session.ReadOnceAsync().ConfigureAwait(true);
        floating.Click += (_, _) => ToggleStrip();
        settings.Click += (_, _) => ShowPanel(fromTray: false, options: true);
        clear.Click += (_, _) => { Panel.Forget(); Open(); };
        quit.Click += async (_, _) => await QuitAsync().ConfigureAwait(true);
        menu.Items.AddRange(new Forms.ToolStripItem[] { open, refresh, floating, settings,
            new Forms.ToolStripSeparator(), clear, quit });
        icon = new Forms.NotifyIcon { Icon = logo, ContextMenuStrip = menu };
        icon.MouseClick += OnIconClick;
        session.Changed += SessionChanged;
        timer.Tick += Tick;
        Update();
    }

    internal TrayHost(TrayPanel panel, UsageSession session, TimeProvider clock)
        : this(session, clock, panel.Text, () => panel) => Attach(panel);

    private TrayPanel Panel => panel ?? Attach(createPanel());
    private Labels Text => panel?.Text ?? new Labels(session.Settings.Chinese ?? systemLanguage.Chinese);
    internal bool StripVisible => strip?.IsVisible == true;
    internal bool PanelCreated => panel != null;

    private TrayPanel Attach(TrayPanel window)
    {
        panel = window;
        window.StripVisible = StripVisible;
        window.Deactivated += (_, _) =>
        {
            if (!flyout || window.IsChoosing || !window.IsVisible || quitting) return;
            dismissedAt = Forms.Cursor.Position;
            lastDismiss = Forms.Control.MouseButtons.HasFlag(Forms.MouseButtons.Left) ? Environment.TickCount64 : -1000;
            window.Hide();
        };
        window.SizeChanged += (_, _) => Position();
        window.DpiChanged += (_, _) => dispatcher.BeginInvoke(Position);
        window.Changed += Update;
        window.IsVisibleChanged += (_, _) => Update();
        window.QuitRequested += async () => await QuitAsync().ConfigureAwait(true);
        window.ToggleStrip += ToggleStrip;
        window.ResetStrip += () => strip?.Fit();
        return window;
    }

    internal void Start(bool trayOnly)
    {
        SystemEvents.PowerModeChanged += PowerChanged;
        SystemEvents.TimeChanged += TimeChanged;
        SystemEvents.DisplaySettingsChanged += DisplaysChanged;
        registered = true;
        icon.Visible = true;
        _ = session.RestoreAsync(DesktopCli.Find);
        if (session.Settings.ShowStripOnLaunch) ToggleStrip();
        if (!trayOnly) Open();
    }

    private void PowerChanged(object sender, PowerModeChangedEventArgs e)
    {
        if (e.Mode == PowerModes.Resume) dispatcher.BeginInvoke(() => Reconcile(Trigger.Wake));
    }
    private void TimeChanged(object? sender, EventArgs e) => dispatcher.BeginInvoke(() => Reconcile(Trigger.Timer));
    private void DisplaysChanged(object? sender, EventArgs e) => dispatcher.BeginInvoke(() =>
    {
        if (quitting) return;
        if (StripVisible) strip!.Fit();
        if (panel?.IsVisible == true)
        {
            workArea = Forms.Screen.FromPoint(Forms.Cursor.Position).WorkingArea;
            Position();
        }
    });

    private void Tick(object? sender, EventArgs args)
    {
        timer.Stop();
        Reconcile(Trigger.Timer);
    }

    internal void Reconcile(Trigger reason)
    {
        if (quitting) return;
        if (panel?.IsExample != true) _ = session.RefreshAsync(reason);
        if (panel?.IsVisible == true) panel.RenderPanel();
        else Update();
    }

    private void SessionChanged()
    {
        // A constructed panel already observes the session and calls Update.
        if (panel == null) Update();
    }

    internal void ToggleStrip()
    {
        if (quitting) return;
        if (StripVisible) strip!.Hide();
        else
        {
            if (strip == null)
            {
                strip = createStrip();
                strip.OpenRequested += Open;
                strip.HideRequested += ToggleStrip;
            }
            strip.Render(Text, clock.GetUtcNow(), panel?.Example);
            strip.Fit();
            strip.Show();
            strip.Fit();
        }
        if (panel != null)
        {
            panel.StripVisible = StripVisible;
            panel.RenderPanel();
        }
        else Update();
    }

    internal void Open() => ShowPanel(fromTray: false);

    internal void OnIconClick(object? sender, Forms.MouseEventArgs e)
    {
        if (e.Button != Forms.MouseButtons.Left || quitting || panel?.IsChoosing == true) return;
        bool dismissed = Environment.TickCount64 - lastDismiss <= 500 && dismissedAt == Forms.Cursor.Position;
        lastDismiss = -1000;
        if (panel?.IsVisible == true) panel.Hide();
        else if (!dismissed) ShowPanel(fromTray: true);
    }

    private void ShowPanel(bool fromTray, bool options = false)
    {
        if (quitting || panel?.IsChoosing == true) return;
        var window = Panel;
        flyout = fromTray;
        window.Topmost = fromTray;
        workArea = Forms.Screen.FromPoint(Forms.Cursor.Position).WorkingArea;
        if (options) window.OpenSettings();
        else window.RenderPanel();
        window.Show();
        window.UpdateLayout();
        Position();
        if (window.ShowActivated) window.Activate();
        if (fromTray && window.ViewingQuota) _ = session.RefreshAsync(Trigger.Open);
    }

    private void Position()
    {
        if (panel?.IsVisible == true && !workArea.IsEmpty)
            PanelPlacement.Position(panel, workArea);
    }

    private void Update()
    {
        if (quitting) return;
        var text = Text;
        var now = clock.GetUtcNow();
        var glyph = TrayGlyph.Current(session, now);
        if (shownGlyph != glyph)
        {
            var next = glyph?.ToIcon();
            icon.Icon = next ?? logo;
            customIcon?.Dispose();
            customIcon = next;
            shownGlyph = glyph;
        }
        icon.Text = text.Tooltip(session, now);
        open.Text = text.Open;
        refresh.Text = session.IsBusy ? text.Reading : text.Refresh;
        refresh.Enabled = session.CanRead && panel?.IsExample != true;
        floating.Text = StripVisible ? text.HideStrip : text.ShowStrip;
        settings.Text = text.Display;
        clear.Text = text.Pick("清除连接和读数", "Clear connection and quota");
        clear.Enabled = !session.IsBusy && (session.Executable != null || session.Last != null || session.Settings.DesktopBinding != null);
        quit.Text = text.Exit;
        if (StripVisible) strip!.Render(text, now, panel?.Example);

        timer.Stop();
        var preview = panel?.IsVisible == true || StripVisible ? panel?.Example : null;
        var report = preview ?? session.Last;
        var delay = session.NextRefresh;
        if (report != null)
        {
            var repaint = report.NextDisplayChange(now, panel?.VisibleReport != null || StripVisible);
            if (delay == null || repaint < delay) delay = repaint;
        }
        if (delay != null)
        {
            timer.Interval = TimeSpan.FromMilliseconds(Math.Max(1, Math.Ceiling(delay.Value.TotalMilliseconds)));
            timer.Start();
        }
    }

    private async Task QuitAsync()
    {
        if (quitting) return;
        quitting = true;
        timer.Stop();
        icon.Visible = false;
        strip?.Hide();
        await (panel?.StopAsync() ?? session.StopAsync()).ConfigureAwait(true);
        strip?.Retire();
        strip = null;
        Application.Current.Shutdown();
    }

    public void Dispose()
    {
        quitting = true;
        if (registered)
        {
            SystemEvents.PowerModeChanged -= PowerChanged;
            SystemEvents.TimeChanged -= TimeChanged;
            SystemEvents.DisplaySettingsChanged -= DisplaysChanged;
        }
        timer.Stop();
        session.Changed -= SessionChanged;
        session.Cancel();
        strip?.Retire();
        icon.Dispose();
        customIcon?.Dispose();
        menu.Dispose();
        logo.Dispose();
    }
}
