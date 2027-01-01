using System;
using System.Globalization;
using Codex94.QuotaReader;

namespace Codex94.Tray;

// Keep the compact panel, the icon tooltip and the native context menu in sync.
internal sealed record Labels(bool Chinese)
{
    internal string Pick(string zh, string en) => Chinese ? zh : en;
    internal string Open => Pick("打开 Codex94", "Open Codex94");
    internal string Exit => Pick("退出 Codex94", "Quit Codex94");
    internal string Five => Pick("5 小时", "5 hours");
    internal string Week => Pick("每周", "Weekly");
    internal string Preview => "0.2";
    internal string Example => Pick("演示数据", "Demo data");
    internal string Read => Pick("读取一次", "Read once");
    internal string Cancel => Pick("取消读取", "Cancel");
    internal string Reading => Pick("正在读取额度…", "Reading quota…");
    internal string Browse => Pick("选择 codex.exe", "Choose codex.exe");
    internal string Hide => Pick("隐藏到托盘 (Esc)", "Hide to tray (Esc)");
    internal string Connection => Pick("连接设置", "Connection");
    internal string Unknown => Pick("当前未知", "Unknown");
    internal string Old => Pick("上次读数", "Last reading");
    internal string Refresh => Pick("立即刷新", "Refresh");
    internal string Display => Pick("显示与刷新", "Display & refresh");
    internal string ShowStrip => Pick("显示悬浮窗", "Show floating strip");
    internal string HideStrip => Pick("隐藏悬浮窗", "Hide floating strip");
    internal string Pinned => Pick("悬浮窗置顶", "Keep strip on top");
    internal string Manual => Pick("仅手动", "Manual");
    internal string Auto => Pick("自动", "Auto");
    internal string Cached => Pick("缓存", "Cached");
    internal string Interval(int minutes) => minutes == 0 ? Manual : Pick($"每 {minutes} 分钟", $"Every {minutes} min");
    internal string Status(UsageSession session, DateTimeOffset now)
    {
        if (session.IsBusy) return Reading;
        if (session.Settings.Minutes == 0) return Manual;
        if (session.Paused) return Pick("自动刷新已暂停", "Auto-refresh paused");
        if (session.NextRefresh is not { } delay) return Interval(session.Settings.Minutes);
        string time = now.Add(delay).ToLocalTime().ToString("HH:mm:ss", CultureInfo.InvariantCulture);
        return (session.Retrying ? Pick("自动重试 ", "Retry ") : Pick("下次刷新 ", "Next ")) + time;
    }

    internal string Explain(Issue issue) => issue switch
    {
        Issue.Desktop => Pick("未找到可用的桌面版 CLI。可点“浏览”手动选择本机的 codex.exe。",
                              "No usable desktop CLI found. Browse to a trusted local codex.exe."),
        Issue.GraphicalApp => Pick(@"选中的是桌面程序。请点“查找桌面版 CLI”，或选择 app\resources\codex.exe。",
                                   @"This is a desktop app. Use Find desktop CLI or choose app\resources\codex.exe."),
        Issue.Executable => Pick("请选择本机固定磁盘上的 codex.exe。不能使用脚本、别名或链接。",
                                 "Choose a local codex.exe on a fixed drive. Scripts, aliases and links are unsupported."),
        Issue.Home => Pick("请核实当前 CODEX_HOME 目录。它必须在本机固定磁盘上，且不能经过链接。",
                           "Verify CODEX_HOME. It must be a local directory on a fixed drive without links."),
        Issue.HomeChanged => Pick("登录目录已改变。请重新选择并确认连接。", "The Codex home changed. Reconnect to confirm it."),
        Issue.Transport => Pick("本地 CLI 意外退出或连接中断。", "The local CLI exited or the connection was interrupted."),
        Issue.Version => Pick("无法验证 CLI 版本。请确认选择的是官方命令行程序。", "Unexpected CLI version. Check the selected executable."),
        Issue.Rejected => Pick("登录或访问权限需要确认。请在官方客户端检查后重试。", "Check sign-in or access in the official client before retrying."),
        Issue.Network => Pick("CLI 暂时无法连接到服务。", "The CLI could not reach the service."),
        Issue.Service => Pick("服务暂时未能返回额度。", "The service could not return quota this time."),
        Issue.Throttled => Pick("服务要求降低查询频率。", "The service requested fewer reads."),
        Issue.NoQuota => Pick("未返回可显示的 5 小时或每周共享额度。", "No supported five-hour or weekly shared quota was returned."),
        Issue.Protocol => Pick("无法识别 CLI 响应。请检查版本后重试。", "Unexpected CLI response. Check the CLI version and try again."),
        Issue.VersionTimeout => Pick("检查 CLI 版本时超时。", "CLI version check timed out."),
        Issue.InitializeTimeout => Pick("CLI 初始化超时。", "CLI initialization timed out."),
        Issue.Timeout => Pick("额度读取超时。", "The quota check timed out."),
        Issue.Cancelled => Pick("已取消读取。", "Read cancelled."),
        Issue.Local => Pick("无法运行本地 CLI，请检查所选文件和访问权限。", "Could not run the local CLI. Check the file and its permissions."),
        _ => string.Empty
    };

    internal string Clock(DateTimeOffset at, DateTimeOffset now)
    {
        var local = at.ToLocalTime();
        string format = local.Date == now.ToLocalTime().Date ? "HH:mm" :
            local.Year == now.ToLocalTime().Year ? Pick("M月d日 HH:mm", "MMM d, HH:mm") : "yyyy-MM-dd HH:mm";
        return local.ToString(format, CultureInfo.InvariantCulture);
    }

    internal string Reset(QuotaWindow window, DateTimeOffset now)
    {
        if (window.Reset is not { } reset) return Pick("重置时间未知", "Reset time unknown");
        if (reset <= now) return Pick("已到重置时间，请重新读取", "Reset reached. Read again.");
        return Pick("重置时间  ", "Resets  ") + Clock(reset, now);
    }

    internal string Countdown(DateTimeOffset at, DateTimeOffset now)
    {
        int minutes = (int)Math.Min(int.MaxValue, Math.Ceiling((at - now).TotalMinutes));
        if (minutes <= 0) return string.Empty;
        if (minutes < 60) return Pick($"约 {minutes} 分钟后", $"In {minutes}m");
        if (minutes < 1440 && minutes % 60 == 0) return Pick($"约 {minutes / 60} 小时后", $"In {minutes / 60}h");
        if (minutes < 1440) return Pick($"约 {minutes / 60} 小时 {minutes % 60} 分钟后", $"In {minutes / 60}h {minutes % 60}m");
        if (minutes / 60 % 24 == 0) return Pick($"约 {minutes / 1440} 天后", $"In {minutes / 1440}d");
        return Pick($"约 {minutes / 1440} 天 {minutes / 60 % 24} 小时后", $"In {minutes / 1440}d {minutes / 60 % 24}h");
    }

    internal string ResetDetail(QuotaWindow window, DateTimeOffset now)
    {
        if (window.Reset is not { } at || at <= now) return Reset(window, now);
        return Pick("重置时间  ", "Resets  ") + at.ToLocalTime().ToString("yyyy-MM-dd HH:mm:ss 'UTC'zzz", CultureInfo.InvariantCulture);
    }

    internal string Tooltip(UsageSession session, DateTimeOffset now)
    {
        if (session.Last is not { } report)
            return "Codex94 · " + (session.IsBusy ? Reading : session.Retrying ? Status(session, now) :
                session.Error == Issue.None ? Connection : Pick("查看读取状态", "Check read status"));
        string title = "Codex94 · " + (session.Cached(now) ? Cached + " " : "") + Clock(report.ReadAt, now);
        var choice = report.Select(session.Settings.Window, now);
        string Value(QuotaWindow? window, string name) => window == null ? "" :
            "\n" + name + "  " + (Report.Remaining(window, now) is int n ? n + "%" : Unknown);
        var result = title + Value(report.Quota.FiveHour, Five) + Value(report.Quota.Weekly, Week);
        if (choice.Percent != null && session.Settings.Style != TrayStyle.DualRing)
            result += "\n" + Pick("托盘 · ", "Tray · ") + (choice.Window == TrayWindow.Weekly ? Week : Five);
        if (report.Quota.Allowed == false) result += Pick(" · 套餐受限", " · Restricted");
        result += "\n" + Status(session, now);
        return result.Length <= 127 ? result : result[..127];
    }
}
