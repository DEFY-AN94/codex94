using System;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using Codex94.QuotaReader;

namespace Codex94.Tray;

internal partial class QuotaLine : UserControl
{
    public QuotaLine() => InitializeComponent();

    internal int? Present(Labels labels, string name, QuotaWindow? window, DateTimeOffset now)
    {
        Visibility = window == null ? Visibility.Collapsed : Visibility.Visible;
        int? remaining = Report.Remaining(window, now);
        Label.Text = name;
        Value.Text = remaining is int percent ? percent + "%" : labels.Unknown;
        Value.FontSize = remaining == null ? 15 : 25;
        Value.Foreground = Dot.Fill = OrbitMeter.ColorFor(remaining);
        Reset.Text = window == null ? "" : labels.Reset(window, now);
        Reset.ToolTip = window == null ? null : labels.ResetDetail(window, now);
        Countdown.Text = window?.Reset is { } at ? labels.Countdown(at, now) : "";
        Countdown.Visibility = Countdown.Text.Length > 0 ? Visibility.Visible : Visibility.Collapsed;
        AutomationProperties.SetName(this, $"{name} {Value.Text}. {Reset.Text} {Countdown.Text}");
        return remaining;
    }
}
