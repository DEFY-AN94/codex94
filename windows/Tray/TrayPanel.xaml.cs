using System;
using System.ComponentModel;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Input;
using System.Windows.Media;
using System.Threading.Tasks;
using Microsoft.Win32;

namespace Codex94.Tray;

internal partial class TrayPanel : Window
{
    private readonly UsageSession session;
    private readonly TimeProvider clock;
    private readonly Func<string?> desktopLookup;
    private readonly bool systemChinese;
    private Report? example;
    private bool weeklyOnly;
    private bool editing;
    private bool displayingOptions;
    private bool closing;
    private bool choosing;
    private DisplayOptions? options;

    internal Labels Text { get; private set; }
    internal event Action? Changed;
    internal event Action? QuitRequested;
    internal event Action? ToggleStrip;
    internal event Action? ResetStrip;
    internal bool StripVisible { get; set; }
    internal bool IsChoosing => choosing;
    internal bool IsExample => example != null;
    internal bool ViewingQuota => !displayingOptions && !editing && !IsExample;
    internal Report? Example => weeklyOnly && example != null
        ? example with { Quota = example.Quota with { FiveHour = null } } : example;
    internal Report? VisibleReport => IsVisible && !displayingOptions ? Example ?? (editing ? null : session.Last) : null;

    internal TrayPanel(UsageSession session, TimeProvider clock, Labels labels, string? home,
                       Func<string?>? desktopLookup = null)
    {
        this.session = session;
        this.clock = clock;
        this.desktopLookup = desktopLookup ?? DesktopCli.Find;
        systemChinese = labels.Chinese;
        Text = labels;
        InitializeComponent();
        HomeLocation.Text = home;
        HomeLocation.ToolTip = home;
        session.Changed += RenderPanel;
        Closed += (_, _) => session.Changed -= RenderPanel;
        RenderPanel();
    }

    private static Visibility ShowIf(bool condition) => condition ? Visibility.Visible : Visibility.Collapsed;

    internal void RenderPanel()
    {
        if (closing) return;
        var now = clock.GetUtcNow();
        var prefs = session.Settings;
        bool chinese = prefs.Chinese ?? systemChinese;
        if (Text.Chinese != chinese) Text = new Labels(chinese);
        var report = Example ?? (editing ? null : session.Last);
        bool busy = session.IsBusy;
        string L(string zh, string en) => Text.Pick(zh, en);
        PreviewLabel.Text = Text.Preview;
        LanguageButton.Content = L("EN", "中文");
        LanguageButton.ToolTip = L("Switch to English", "切换到简体中文");
        LabelButton(HideButton, Text.Hide);
        LabelButton(SettingsButton, Text.Display);
        LabelButton(StripButton, StripVisible ? Text.HideStrip : Text.ShowStrip);
        SettingsButton.Foreground = (Brush)FindResource(displayingOptions ? "Mint" : "Dim");
        StripButton.Foreground = (Brush)FindResource(StripVisible ? "Mint" : "Dim");
        Setup.Visibility = ShowIf(!displayingOptions && report == null);
        Summary.Visibility = ShowIf(!displayingOptions && report != null);
        SettingsPage.Visibility = ShowIf(displayingOptions);
        if (displayingOptions) options!.Render(Text, StripVisible);

        ConnectTitle.Text = busy ? Text.Reading : session.Retrying ? L("等待自动重试", "Waiting to retry") :
            L("连接 Codex", "Connect to Codex");
        ConnectHelp.Text = L("选择可信的官方命令行程序。它将使用当前登录查询共享额度，可能需要联网。",
                             "Choose a trusted official CLI. It may go online using your current login to read shared quota.");
        BrowseButton.Visibility = ShowIf(session.Executable == null);
        BrowseButton.Content = L("浏览…", "Browse…");
        BrowseButton.ToolTip = Text.Browse;
        ChooseButton.IsEnabled = !busy;
        ChooseLabel.Text = session.Executable == null ? L("查找桌面版 CLI", "Find desktop CLI") : L("codex.exe  ·  更换", "codex.exe  ·  Change");
        AutomationProperties.SetName(ChooseButton, ChooseLabel.Text);
        SelectedPath.Visibility = ShowIf(session.Executable != null);
        SelectedPath.Text = session.Executable;
        ChooseButton.ToolTip = session.Executable ?? L("只定位桌面版附带的程序，不会启动它", "Locate the bundled CLI without running it.");
        HomeSection.Visibility = ShowIf(session.CustomHome);
        HomeCheck.IsChecked = session.UseCurrentHome;
        HomeCheck.IsEnabled = !busy && session.Executable != null;
        HomeLabel.Text = L("使用当前 CODEX_HOME", "Use current CODEX_HOME");
        RememberCheck.Visibility = ShowIf(session.DesktopSelected);
        RememberCheck.IsChecked = session.RememberDesktop;
        RememberCheck.Content = L("记住桌面版连接", "Remember desktop connection");
        RememberCheck.IsEnabled = session.CanRead;
        MemoryNote.Text = session.RememberDesktop
            ? L("成功后记住连接。下次启动时仅在登录目录相同的情况下恢复。", "After a successful read, reconnect at startup only if the Codex home matches.")
            : session.Executable != null && !session.DesktopSelected
                ? L("手选的程序仅本次有效。显示和刷新设置会保存。", "Manually chosen files are session-only. Display and refresh settings are saved.")
                : L("设置会自动保存。登录凭据和额度不会写入设置。", "Preferences are saved without credentials or quota.");
        CadenceButton.Content = (prefs.Minutes == 0 ? Text.Manual :
            L("连接后自动刷新 · ", "Auto-refresh · ") + Text.Interval(prefs.Minutes)) + "  ›";

        string note = IsExample || displayingOptions ? "" : Text.Explain(session.Error);
        if (report != null && !displayingOptions)
        {
            var quota = report.Quota;
            var five = quota.FiveHour;
            var week = quota.Weekly;
            bool both = five != null && week != null;
            int? first = FiveLine.Present(Text, Text.Five, five, now);
            int? second = WeekLine.Present(Text, Text.Week, week, now);
            Meter.Set(five == null ? second : first, second, both);
            BetweenRows.Visibility = ShowIf(both);
            SummaryTitle.Text = L("Codex 剩余额度", "Codex remaining");
            Badge.Visibility = ShowIf(IsExample || busy || session.Cached(now));
            BadgeLabel.Text = IsExample ? Text.Example : busy ? L("刷新中", "Refreshing") :
                session.Error != Issue.None ? Text.Cached : Text.Old;
            BadgeLabel.Foreground = busy && !IsExample ? Brushes.LightSkyBlue : Brushes.NavajoWhite;
            ReadStamp.Text = IsExample
                ? L("示例仅供预览，未访问你的账号。", "Sample values only. No account was accessed.")
                : L("上次读取  ", "Last read  ") + Text.Clock(report.ReadAt, now) + L("  ·  本地时间", "  ·  local time");
            NextTime.Visibility = ShowIf(!IsExample);
            NextTime.Text = Text.Status(session, now);
            if (quota.Allowed == false)
                note = (note + " " + L("套餐内用量受限。", "Included usage is restricted.")).Trim();
            if (quota.OtherWindow)
                note = (note + " " + L("另有暂不支持的额度窗口。", "An unsupported window was omitted.")).Trim();
        }
        else if (session.Paused && !displayingOptions) note = (note + " " + Text.Status(session, now)).Trim();
        else if (session.Retrying && !displayingOptions) note = (note + " " + Text.Status(session, now)).Trim();
        Feedback.Text = note;
        Feedback.Visibility = ShowIf(note.Length != 0 && !busy);
        SaveError.Text = L("无法读取或保存偏好。请检查本地设置目录。", "Could not load or save preferences. Check the local settings folder.");
        SaveError.Visibility = ShowIf(session.SettingsUnavailable);
        Secondary.Visibility = ShowIf(displayingOptions || (!busy && (session.Last != null || session.NextRefresh == null)));
        Secondary.Content = displayingOptions ? Text.Connection : IsExample
            ? weeklyOnly ? L("查看双环", "Both windows") : L("仅看每周", "Weekly only")
            : report != null ? Text.Connection
            : session.Last != null ? L("返回额度", "Back to quota") : L("查看演示", "View demo");
        PrimaryLabel.Text = displayingOptions ? L("完成", "Done") : IsExample ? L("返回连接", "Back to setup")
            : busy ? Text.Cancel : report != null || session.Retrying ? Text.Refresh :
            prefs.Minutes == 0 ? Text.Read : L("连接并刷新", "Connect");
        AutomationProperties.SetName(Primary, PrimaryLabel.Text);
        Primary.IsEnabled = displayingOptions || IsExample || busy || session.CanRead;
        RefreshGlyph.Visibility = ShowIf(!displayingOptions && !IsExample && !busy);
        Changed?.Invoke();
    }

    private static void LabelButton(System.Windows.Controls.Button button, string label)
    {
        AutomationProperties.SetName(button, label);
        button.ToolTip = label;
    }

    internal void OpenSettings()
    {
        if (options == null)
        {
            options = new DisplayOptions(session);
            options.ToggleStrip += () => ToggleStrip?.Invoke();
            options.ResetStrip += () => ResetStrip?.Invoke();
            SettingsPage.Content = options;
        }
        displayingOptions = true;
        Body.ScrollToTop();
        RenderPanel();
    }

    private void ToggleSettings(object sender, RoutedEventArgs e)
    {
        if (!displayingOptions) { OpenSettings(); return; }
        displayingOptions = false;
        Body.ScrollToTop();
        RenderPanel();
    }

    private void OnStrip(object sender, RoutedEventArgs e) => ToggleStrip?.Invoke();

    private void ChooseExecutable(object sender, RoutedEventArgs e)
    {
        if (session.Executable != null) Browse(sender, e);
        else session.FindDesktop(desktopLookup);
    }

    private void Browse(object sender, RoutedEventArgs e)
    {
        if (session.IsBusy || choosing) return;
        var picker = new OpenFileDialog
        {
            Title = Text.Browse,
            Filter = "Codex CLI (codex.exe)|codex.exe",
            DereferenceLinks = false, CheckFileExists = true, AddToRecent = false,
            Multiselect = false, RestoreDirectory = true
        };
        choosing = true;
        try
        {
            if (picker.ShowDialog(this) == true) session.Select(picker.FileName);
        }
        finally { choosing = false; }
    }

    private void HomeChanged(object sender, RoutedEventArgs e) => session.ConfirmHome(HomeCheck.IsChecked == true);
    private void RememberChanged(object sender, RoutedEventArgs e) => session.Remember(RememberCheck.IsChecked == true);
    private void ToggleLanguage(object sender, RoutedEventArgs e) =>
        session.Change(session.Settings with { Chinese = !Text.Chinese });

    private void SecondaryAction(object sender, RoutedEventArgs e)
    {
        if (displayingOptions)
        {
            displayingOptions = false;
            editing = true;
            example = null;
        }
        else if (session.IsBusy) return;
        else if (IsExample) weeklyOnly = !weeklyOnly;
        else if (session.Last != null) editing = !editing;
        else
        {
            example = Report.Example(clock.GetUtcNow());
            weeklyOnly = false;
        }
        Body.ScrollToTop();
        RenderPanel();
    }

    private async void PrimaryAction(object sender, RoutedEventArgs e)
    {
        if (closing) return;
        if (displayingOptions) { ToggleSettings(sender, e); return; }
        if (IsExample)
        {
            example = null;
            RenderPanel();
            return;
        }
        if (session.IsBusy)
        {
            session.Cancel();
            Primary.IsEnabled = false;
            return;
        }
        if (!session.CanRead) return;
        editing = false;
        await session.ReadOnceAsync().ConfigureAwait(true);
        if (!closing) Body.ScrollToTop();
    }

    internal void Forget()
    {
        if (session.IsBusy) return;
        example = null;
        editing = displayingOptions = false;
        session.Select(null);
    }

    internal Task StopAsync()
    {
        closing = true;
        Hide();
        return session.StopAsync();
    }

    private void OnKey(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Escape)
        {
            e.Handled = true;
            if (displayingOptions) ToggleSettings(sender, e);
            else Hide();
        }
        if (e.Key == Key.Q && Keyboard.Modifiers == ModifierKeys.Control)
        {
            e.Handled = true;
            QuitRequested?.Invoke();
        }
    }

    private void HidePanel(object sender, RoutedEventArgs e) => Hide();

    private void OnClosing(object? sender, CancelEventArgs e)
    {
        if (!closing) { e.Cancel = true; Hide(); }
    }
}
