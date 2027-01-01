using System;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using Codex94.QuotaReader;

namespace Codex94.Tray;

internal partial class FloatingMeter : UserControl
{
    public FloatingMeter() => InitializeComponent();

    internal void Render(Labels labels, string name, QuotaWindow? window, DateTimeOffset now, bool weekly)
    {
        int? value = Report.Remaining(window, now);
        Title.Text = name;
        Amount.Text = value is int n ? n + "%" : "—";
        Suffix.Text = value == null ? labels.Unknown : labels.Pick("剩余", "remaining");
        Amount.Foreground = Fill.Background = weekly && value >= 50 ? Brushes.DeepSkyBlue : OrbitMeter.ColorFor(value);
        Progress.ScaleX = value.GetValueOrDefault() / 100.0;
        if (window == null) Reset.Text = labels.Pick("等待首次读取", "Waiting for data");
        else if (window.Reset is { } at && at > now)
        {
            string delay = labels.Countdown(at, now);
            Reset.Text = labels.Chinese ? delay + "重置" : "Resets " + delay.ToLowerInvariant();
        }
        else Reset.Text = labels.Reset(window, now);
        ToolTip = window == null ? null : labels.ResetDetail(window, now);
        AutomationProperties.SetName(this, $"{name} {Amount.Text} {Suffix.Text}. {ToolTip ?? Reset.Text}");
    }
}
