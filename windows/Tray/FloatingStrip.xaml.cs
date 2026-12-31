using System;
using System.ComponentModel;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Codex94.Tray;

internal partial class FloatingStrip : Window
{
    private readonly UsageSession session;
    private bool expanded, closing, dragging;
    private bool demo;
    private Labels labels = new(false);
    internal event Action? OpenRequested;
    internal event Action? HideRequested;
    internal bool Expanded => expanded;

    internal FloatingStrip(UsageSession session)
    {
        this.session = session;
        InitializeComponent();
        SourceInitialized += (_, _) => Fit();
        DpiChanged += (_, _) => Dispatcher.BeginInvoke(Fit);
    }

    internal void Render(Labels text, DateTimeOffset now, Report? example)
    {
        labels = text;
        var report = example ?? session.Last;
        demo = example != null;
        bool cached = !demo && session.Cached(now);
        string L(string zh, string en) => text.Pick(zh, en);
        var q = report?.Quota;
        Brand.Text = demo ? text.Example : "Codex94";
        Age.Text = demo ? L("离线示例", "Offline") : session.IsBusy ? L("刷新中", "Refreshing")
            : report == null ? session.Retrying ? L("等待重试", "Retrying") : L("未连接", "Connect")
            : (cached ? text.Cached + " " : "") + text.Clock(report.ReadAt, now);
        RefreshButton.Foreground = cached ? Brushes.NavajoWhite : session.IsBusy ? Brushes.LightSkyBlue : Brushes.LightGray;
        RefreshButton.IsEnabled = !demo && !session.IsBusy;
        RefreshIcon.Visibility = demo ? Visibility.Collapsed : Visibility.Visible;
        SetLabel(RefreshButton, session.CanRead && report != null ? text.Refresh : text.Connection);
        bool both = q is { FiveHour: not null, Weekly: not null };
        Five.Visibility = q?.FiveHour == null ? Visibility.Collapsed : Visibility.Visible;
        Week.Visibility = q?.Weekly != null || q?.FiveHour == null ? Visibility.Visible : Visibility.Collapsed;
        Five.Render(text, text.Five, q?.FiveHour, now, false);
        Week.Render(text, q == null ? L("共享额度", "Shared quota") : text.Week, q?.Weekly, now, true);
        bool pinned = session.Settings.Pinned;
        Topmost = pinned;
        PinButton.Foreground = pinned ? Brushes.Aquamarine : Brushes.LightSlateGray;
        SetLabel(PinButton, pinned ? L("取消置顶", "Unpin") : text.Pinned);
        SetLabel(HideButton, text.HideStrip);
        UpdateExpansion();
        OpenButton.Content = L("打开面板  →", "Open panel  →");
        string credits = L("可用重置次数 ", "Available resets ") + (q?.ResetCredits?.ToString() ?? "—");
        string status = demo ? text.Example : session.Retrying || session.IsBusy ? text.Status(session, now) :
            session.Error != Issue.None ? text.Explain(session.Error) :
            q?.Allowed == false ? L("套餐内用量受限", "Included usage restricted") : text.Status(session, now);
        DetailText.Text = credits + "   ·   " + status;
        DetailText.ToolTip = DetailText.Text;
        double width = both ? 680 : 480;
        if (Card.Width != width)
        {
            Card.Width = width;
            Fit();
        }
    }

    internal void Fit()
    {
        if (!dragging && !closing) PanelPlacement.PlaceStrip(this, session.Settings.Position, Card.Width, expanded ? 132 : 90);
    }

    private static void SetLabel(Button button, string text)
    {
        button.ToolTip = text;
        AutomationProperties.SetName(button, text);
    }

    private void DragStrip(object sender, MouseButtonEventArgs e)
    {
        if (e.ChangedButton != MouseButton.Left || e.LeftButton != MouseButtonState.Pressed) return;
        e.Handled = true;
        if (e.ClickCount == 2) { OpenRequested?.Invoke(); return; }
        dragging = true;
        try { DragMove(); }
        catch (InvalidOperationException) { return; }
        finally { dragging = false; }
        if (!IsVisible || closing) return;
        var location = PointToScreen(new Point(0, 0));
        var anchor = new Anchor((int)Math.Round(location.X), (int)Math.Round(location.Y));
        session.Change(session.Settings with { Position = anchor });
        Fit();
    }

    private async void Refresh(object sender, RoutedEventArgs e)
    {
        if (demo || session.IsBusy) return;
        if (!session.CanRead || session.Last == null) { OpenRequested?.Invoke(); return; }
        await session.ReadOnceAsync().ConfigureAwait(true);
    }

    private void Pin(object sender, RoutedEventArgs e) =>
        session.Change(session.Settings with { Pinned = !session.Settings.Pinned });

    private void Expand(object sender, RoutedEventArgs e)
    {
        expanded = !expanded;
        UpdateExpansion();
        Fit();
    }

    private void UpdateExpansion()
    {
        Details.Visibility = expanded ? Visibility.Visible : Visibility.Collapsed;
        SetLabel(ExpandButton, expanded ? labels.Pick("收起", "Collapse") : labels.Pick("展开", "Expand"));
        if (expanded != (Chevron.RenderTransform is RotateTransform))
            Chevron.RenderTransform = expanded ? new RotateTransform(180) : Transform.Identity;
    }

    private void Dismiss(object sender, RoutedEventArgs e) => HideRequested?.Invoke();
    private void OpenPanel(object sender, RoutedEventArgs e) => OpenRequested?.Invoke();

    private void KeyPressed(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Escape) { e.Handled = true; HideRequested?.Invoke(); }
    }

    internal void Retire()
    {
        closing = true;
        Close();
    }

    private void OnClosing(object? sender, CancelEventArgs e)
    {
        if (!closing) { e.Cancel = true; HideRequested?.Invoke(); }
    }
}
