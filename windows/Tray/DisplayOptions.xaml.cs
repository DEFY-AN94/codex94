using System;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;

namespace Codex94.Tray;

internal partial class DisplayOptions : UserControl
{
    private static readonly int[] Rates = [0, 1, 5, 15, 30];
    private static readonly Brush Mint = new SolidColorBrush(Color.FromRgb(0x64, 0xe9, 0xb2));
    private static readonly Brush Selected = new SolidColorBrush(Color.FromRgb(0x2b, 0x45, 0x41));
    private readonly UsageSession session;
    internal event Action? ToggleStrip;
    internal event Action? ResetStrip;

    internal DisplayOptions(UsageSession session)
    {
        this.session = session;
        InitializeComponent();
        Build(Frequency, Rates.Length, (p, i) => p with { Minutes = Rates[i] });
        Build(Source, 3, (p, i) => p with { Window = (TrayWindow)i });
        Build(Appearance, 3, (p, i) => p with { Style = (TrayStyle)i });
    }

    private void Build(UniformGrid row, int count, Func<Preferences, int, Preferences> update)
    {
        for (int i = 0; i < count; i++)
        {
            int index = i;
            var button = new Button { FontSize = 13, Padding = new Thickness(3, 6, 3, 6) };
            button.Click += (_, _) => session.Change(update(session.Settings, index));
            row.Children.Add(button);
        }
    }

    private static void Row(UniformGrid row, int selected, params string[] labels)
    {
        for (int i = 0; i < labels.Length; i++)
        {
            var button = (Button)row.Children[i];
            button.Content = labels[i];
            button.Background = i == selected ? Selected : Brushes.Transparent;
            button.Foreground = i == selected ? Mint : Brushes.Gainsboro;
            AutomationProperties.SetItemStatus(button, i == selected ? "✓" : "");
        }
    }

    internal void Render(Labels text, bool showing)
    {
        var p = session.Settings;
        string L(string zh, string en) => text.Pick(zh, en);
        Heading.Text = text.Display;
        FrequencyTitle.Text = L("自动刷新", "Automatic refresh");
        string M(int value) => value + L(" 分", " min");
        Row(Frequency, Array.IndexOf(Rates, p.Minutes), L("手动", "Off"), M(1), M(5), M(15), M(30));
        FrequencyHelp.Text = p.Minutes == 0
            ? L("仅在你点击刷新时查询。", "Only refresh when you ask.")
            : L("成功连接后生效。打开面板时复用最近 60 秒的读数。", "Starts once connected. Reuses readings under one minute old.");
        TrayTitle.Text = L("托盘图标", "Tray icon");
        Row(Source, (int)p.Window, L("自动 · 最低", "Lowest"), text.Five, text.Week);
        Row(Appearance, (int)p.Style, L("数字", "Number"), L("圆环", "Ring"), L("双环", "Dual ring"));
        Source.IsEnabled = p.Style != TrayStyle.DualRing;
        TrayHelp.Text = p.Style == TrayStyle.DualRing
            ? L("外环为 5 小时，内环为每周。仅有一个窗口时显示单环。", "Five hours outside, weekly inside. A single window uses one ring.")
            : L("绿色 50% 以上，黄色 20–49%，红色低于 20%。横线表示未知。", "Green ≥ 50%, amber 20–49%, red < 20%. A dash means unknown.");
        StripTitle.Text = L("悬浮窗", "Floating strip");
        Toggle.Content = showing ? text.HideStrip : text.ShowStrip;
        Pin.Content = text.Pinned;
        Pin.IsChecked = p.Pinned;
        AtLaunch.Content = L("启动 Codex94 时显示悬浮窗", "Show strip when Codex94 starts");
        AtLaunch.IsChecked = p.ShowStripOnLaunch;
        ResetPosition.Content = L("重置悬浮窗位置", "Reset strip position");
        Saved.Text = session.SettingsUnavailable ? "" : L("更改自动保存", "Changes save automatically");
    }

    private void OnPin(object sender, RoutedEventArgs e) => session.Change(session.Settings with { Pinned = Pin.IsChecked == true });
    private void OnAtLaunch(object sender, RoutedEventArgs e) =>
        session.Change(session.Settings with { ShowStripOnLaunch = AtLaunch.IsChecked == true });
    private void OnToggle(object sender, RoutedEventArgs e) => ToggleStrip?.Invoke();
    private void OnResetPosition(object sender, RoutedEventArgs e)
    {
        session.Change(session.Settings with { Position = null });
        ResetStrip?.Invoke();
    }
}
