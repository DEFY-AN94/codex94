import SwiftUI

enum ProviderQuotaDisplayStyle: Equatable {
    case card, terminal
}

/// A presentation preference only; reports and quota selection retain every model.
enum ClaudeModelLimitVisibility: Equatable {
    case all
    case popover(showFable: Bool)

    func includes(_ limitID: String) -> Bool {
        switch self {
        case .all: return true
        case .popover(let showFable): return showFable && limitID == "claude.model.fable"
        }
    }
}

/// A model-scoped weekly limit shown beneath the shared windows.
struct ProviderScopedLimit: Identifiable, Equatable {
    let id: String
    let name: String
    let window: QuotaWindowSnapshot

    /// Every displayable bucket beside the default one carries exactly the
    /// weekly window of one model.
    static func limits(in snapshot: QuotaSnapshot?) -> [ProviderScopedLimit] {
        guard let snapshot else { return [] }
        return snapshot.displayableBuckets.compactMap { bucket in
            guard bucket.limitID != snapshot.defaultLimitID, let window = bucket.window(.weekly) else { return nil }
            return ProviderScopedLimit(id: bucket.limitID, name: snapshot.displayName(for: bucket), window: window)
        }
    }
}

/// Observes Claude's own state. Reading/rendering this view never refreshes it.
struct ClaudeQuotaCard: View {
    @ObservedObject var store: ClaudeQuotaStore
    let language: LanguagePreference
    let openSetup: () -> Void
    var referenceDate: Date? = nil
    var accentOverrides = StatusAccentOverrides()
    var compact = false
    var style: ProviderQuotaDisplayStyle = .card
    var popoverFable: Binding<Bool>? = nil
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(at: referenceDate ?? context.date,
                    palette: .resolve(.system, scheme: colorScheme, overrides: accentOverrides))
        }
    }

    func content(at now: Date, palette: Codex94Palette) -> ClaudeQuotaCardContent {
        ClaudeQuotaCardContent(
            snapshot: store.snapshot,
            source: store.source,
            reportedAt: store.reportedAt,
            issue: store.lastIssue,
            isRefreshing: store.isRefreshing,
            isEnabled: store.isEnabled,
            language: language,
            now: now,
            palette: palette,
            refresh: { store.refresh(trigger: .manual) },
            openSetup: openSetup,
            compact: compact,
            isCLIUsageEnabled: store.isCLIUsageEnabled,
            statuslineSetupState: store.statuslineSetupState,
            passiveReportNeedsConfirmation: store.passiveReportNeedsConfirmation,
            style: style,
            localCacheState: store.localCacheState,
            historicalReport: store.historicalReport,
            modelLimitVisibility: popoverFable.map { .popover(showFable: $0.wrappedValue) } ?? .all,
            trends: store.quotaTrends, popoverFable: popoverFable,
            awaitingAccountReport: store.awaitingAccountReport,
            checkingLocalReports: store.isCheckingLocalReports, lastManualCheckAt: store.lastManualLocalCheckAt
        )
    }
}

/// Value-only content keeps synthetic rendering independent of Claude files,
/// executable discovery, timers, or settings writes.
struct ClaudeQuotaCardContent: View {
    let snapshot: QuotaSnapshot?
    let source: ClaudeQuotaSource?
    let reportedAt: Date?
    let issue: ClaudeQuotaIssue?
    let isRefreshing: Bool
    let isEnabled: Bool
    let language: LanguagePreference
    let now: Date
    let palette: Codex94Palette
    let refresh: () -> Void
    let openSetup: () -> Void
    var timeZone: TimeZone = .autoupdatingCurrent

    var compact = false
    var isCLIUsageEnabled = false
    var statuslineSetupState: ClaudeStatuslineSetupState = .notInstalled
    var passiveReportNeedsConfirmation = false
    var style: ProviderQuotaDisplayStyle = .card
    var localCacheState: ClaudeLocalUsageCacheState = .absent
    var historicalReport: ClaudeQuotaHistoryPresentation? = nil
    var modelLimitVisibility: ClaudeModelLimitVisibility = .all
    var trends: [QuotaWindowKind: QuotaTrend] = [:]
    var popoverFable: Binding<Bool>? = nil
    var awaitingAccountReport = false
    var checkingLocalReports = false
    var lastManualCheckAt: Date? = nil

    /// History is a separate surface, never a replacement for an active window.
    var displayedHistory: ClaudeQuotaHistoryPresentation? {
        isEnabled && snapshot == nil ? historicalReport : nil
    }

    private var displayedSource: ClaudeQuotaSource? { displayedHistory?.source ?? source }

    var badge: ConnectionBadge {
        guard isEnabled else { return .none }
        if isRefreshing { return .refreshing }
        if displayedHistory != nil || needsSourceConfirmation || hasStaleReport || passiveWindowsExpired { return .stale }
        if visibleIssue != nil { return snapshot == nil ? .unavailable : .stale }
        return .none
    }

    /// Confirmation concerns the card only while the pending statusline report
    /// is what would be shown; another selected source keeps presenting its data.
    private var needsSourceConfirmation: Bool {
        issue == .sourceChanged || (passiveReportNeedsConfirmation && (source == nil || source == .statusline))
    }

    private var isPassiveSource: Bool {
        source == .localCache || source == .statusline
    }

    private var passiveWindowsExpired: Bool {
        isPassiveSource && reportedAt != nil && snapshot == nil && issue == .noData
    }

    private var hasStaleReport: Bool {
        issue == .staleData && (snapshot != nil || displayedHistory != nil || reportedAt != nil)
    }

    private var visibleIssue: ClaudeQuotaIssue? {
        guard isEnabled, let issue else { return nil }
        // An expired, unaccepted candidate does not establish a previous report.
        if issue == .staleData && !hasStaleReport { return nil }
        if !isCLIUsageEnabled {
            switch issue {
            case .setupRequired, .noData, .cliUnavailable, .loginRequired, .timedOut:
                // Waiting for a local report is not a login or network failure.
                // A failed one-time CLI read is reported beside its button instead.
                return nil
            default: break
            }
        }
        // With the option on, the store projects a CLI failure onto passive data
        // only while that data is out of date; it is shown as the reason.
        return issue
    }

    var statusKey: String? {
        guard isEnabled else { return nil }
        if isRefreshing { return "claude.refreshing" }
        if checkingLocalReports { return "quota.checkingLocal" }
        if needsSourceConfirmation { return "claude.issue.sourceChanged" }
        if displayedHistory != nil && (issue == .staleData || issue == .noData) { return nil }
        if let issue = visibleIssue {
            // The empty-state line already describes a missing or unreadable report.
            return issue == .noData || (issue == .localCacheUnreadable && displayedHistory == nil)
                ? nil : issue.localizationKey
        }
        return nil
    }

    var sourceTitleKey: String {
        if let displayedSource { return displayedSource.localizationKey }
        return isCLIUsageEnabled ? "claude.source.waiting" : "claude.source.passive"
    }

    var refreshTitleKey: String {
        isCLIUsageEnabled ? "claude.refresh" : "claude.passive.reread"
    }

    var refreshHelpKey: String {
        isCLIUsageEnabled ? "claude.cliUsage.regularRefresh.help" : "claude.passive.reread.help"
    }

    var sourceTimeHelpKey: String? {
        displayedSource == .localCache ? "claude.localCacheTime.help" : nil
    }

    var emptyStateKey: String {
        guard isEnabled else { return "claude.monitoring.off" }
        if needsSourceConfirmation { return "claude.passive.confirmationRequired" }
        if awaitingAccountReport { return "accountChange.waiting" }
        if hasStaleReport || passiveWindowsExpired { return "claude.passive.expiredEmpty" }
        if localCacheState == .unreadable { return "claude.localCache.unreadable" }
        if isCLIUsageEnabled, source == nil { return "claude.quota.empty" }
        if style == .terminal { return "claude.passive.waitingShort" }
        // A state file without usage data needs the same /usage instruction as a missing file.
        if localCacheState == .absent || localCacheState == .invalid, statuslineSetupState == .notInstalled {
            return "claude.localCache.absent"
        }
        return "claude.passive.waiting"
    }

    private var statusText: Text? {
        statusKey.map { Text(LocalizedStringKey($0)) }
    }

    var body: some View {
        ProviderQuotaCardContent(
            provider: .claude, title: "Claude", sourceTitle: LocalizedStringKey(sourceTitleKey),
            windows: snapshot?.defaultBucket?.windows ?? [], badge: badge,
            usesCachedData: snapshot != nil && badge == .stale,
            statusText: statusText, sourceTimeText: sourceTimeText,
            emptyText: LocalizedStringKey(emptyStateKey),
            refreshLabel: LocalizedStringKey(refreshTitleKey), detailsLabel: "claude.openSetup",
            canRefresh: isEnabled && !isRefreshing && !checkingLocalReports, showsDetails: snapshot == nil || issue != nil,
            language: language, now: now, palette: palette,
            refresh: refresh, openDetails: openSetup, timeZone: timeZone, compact: compact,
            style: style, explainsPassiveSource: displayedSource != .cliUsage,
            scopedLimits: ProviderScopedLimit.limits(in: snapshot),
            refreshHelp: LocalizedStringKey(refreshHelpKey),
            sourceTimeHelp: sourceTimeHelpKey.map { LocalizedStringKey($0) },
            historicalReport: displayedHistory,
            sourceAgeText: reportAgeText,
            modelLimitVisibility: modelLimitVisibility, trends: trends, popoverFable: popoverFable
        )
    }

    var sourceTimeText: String {
        if style != .terminal, let displayedHistory {
            return ClaudeQuotaHistoryFormatting.reportTime(
                displayedHistory, now: now, language: language, timeZone: timeZone
            )
        }
        return ClaudeQuotaHistoryFormatting.sourceTime(
            source: displayedSource, reportedAt: displayedHistory?.reportedAt ?? reportedAt,
            language: language, timeZone: timeZone
        )
    }

    var reportAgeText: String? {
        var parts: [String] = []
        if let lastManualCheckAt, (0..<60).contains(now.timeIntervalSince(lastManualCheckAt)) {
            parts.append(StatusAccessibilityString.localized("quota.checkedLocal", language: language, bundle: .main))
        }
        if let date = displayedHistory?.reportedAt ?? reportedAt, style == .terminal || !parts.isEmpty {
            parts.append(StatusAccessibilityString.localized(
                "claude.reportAge %@", arguments: [ClaudeQuotaHistoryFormatting.relativeAge(
                    since: date, now: now, language: language
                )], language: language, bundle: .main
            ))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

}

/// Shared metadata and actions with roomy Dashboard cards or terminal rows in
/// the menu popover. Changing presentation never changes a provider's source.
struct ProviderQuotaCardContent: View {
    let provider: QuotaProviderID
    let title: String
    let sourceTitle: LocalizedStringKey
    let windows: [QuotaWindowSnapshot]
    let badge: ConnectionBadge
    let usesCachedData: Bool
    let statusText: Text?
    let sourceTimeText: String
    let emptyText: LocalizedStringKey
    let refreshLabel: LocalizedStringKey
    let detailsLabel: LocalizedStringKey
    let canRefresh: Bool
    let showsDetails: Bool
    let language: LanguagePreference
    let now: Date
    let palette: Codex94Palette
    let refresh: () -> Void
    let openDetails: () -> Void
    var timeZone: TimeZone = .autoupdatingCurrent
    var compact = false
    var style: ProviderQuotaDisplayStyle = .card
    var explainsPassiveSource = false
    var detailSubtitle: String? = nil
    var windowIdentifierPrefix: String? = nil
    var resetLocale: Locale? = nil
    var resetCalendar = Calendar(identifier: .gregorian)
    var scopedLimits: [ProviderScopedLimit] = []
    var refreshHelp: LocalizedStringKey? = nil
    var sourceTimeHelp: LocalizedStringKey? = nil
    var historicalReport: ClaudeQuotaHistoryPresentation? = nil
    var sourceAgeText: String? = nil
    var modelLimitVisibility: ClaudeModelLimitVisibility = .all
    var trends: [QuotaWindowKind: QuotaTrend] = [:]
    var popoverFable: Binding<Bool>? = nil

    var displayedScopedLimits: [ProviderScopedLimit] {
        scopedLimits.filter { modelLimitVisibility.includes($0.id) }
    }

    private var isTerminal: Bool { style == .terminal }

    var body: some View {
        VStack(alignment: .leading, spacing: isTerminal ? 8 : compact ? 9 : 14) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: provider.systemImageName)
                    .font(.system(size: isTerminal ? 14 : compact ? 19 : 21, weight: .medium))
                    .foregroundStyle(provider == .claude ? Color.orange : palette.connectionAccent)
                    .frame(width: isTerminal ? 18 : 26, height: isTerminal ? 20 : 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(isTerminal ? .system(size: 13, weight: .semibold, design: .monospaced) : .headline)
                        .lineLimit(1).help(Text(verbatim: title))
                    Text(sourceTitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        .help(Text(sourceTitle))
                    if let detailSubtitle {
                        Text(verbatim: detailSubtitle).font(.caption).foregroundStyle(.secondary)
                            .lineLimit(1).help(Text(verbatim: detailSubtitle))
                    }
                }
                Spacer(minLength: 8)
                // Keep the switch above the rows it expands. Extra trend
                // lines and model limits must not push it under the footer.
                if isTerminal, provider == .claude, let popoverFable {
                    Toggle("claude.popoverShowsFable", isOn: popoverFable)
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .font(.caption)
                        .fixedSize()
                        .help(Text("claude.popoverShowsFable.help"))
                        .accessibilityIdentifier("claude-popover-shows-fable")
                }
                if badge != .none {
                    ConnectionBadgeView(badge: badge, color: palette.connectionBadgeColor(for: badge), size: 11)
                        .accessibilityHidden(true)
                }
                if compact || isTerminal {
                    Button(action: openDetails) { Image(systemName: "info.circle") }
                        .buttonStyle(.borderless)
                        .help(Text(detailsLabel)).accessibilityLabel(Text(detailsLabel))
                        .accessibilityIdentifier(provider == .claude ? "claude-open-setup" : "provider-codex-open-details")
                }
                Button(action: refresh) { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless).disabled(!canRefresh)
                    .help(Text(refreshHelp ?? refreshLabel)).accessibilityLabel(Text(refreshLabel))
                    .accessibilityIdentifier(provider == .claude ? "claude-refresh" : "provider-codex-refresh")
            }

            if provider == .claude, windows.isEmpty, let historicalReport {
                ClaudeQuotaHistoryView(
                    report: historicalReport, language: language, palette: palette, style: style,
                    modelLimitVisibility: modelLimitVisibility
                )
            } else if windows.isEmpty {
                Text(emptyText).font(.callout).foregroundStyle(.secondary)
                    .lineLimit(isTerminal || compact ? 2 : nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(provider.rawValue + "-quota-empty")
            } else if isTerminal {
                VStack(spacing: 11) {
                    ForEach(windows.sorted { $0.kind.sortOrder < $1.kind.sortOrder }) { window in
                        VStack(alignment: .leading, spacing: 4) {
                            QuotaWindowRowContent(
                                window: window, palette: palette, reset: resetPresentation(window),
                                accessibilityIdentifier: windowIdentifier(window), language: language,
                                showsResetCountdown: !(provider == .claude && window.kind == .fiveHour)
                            )
                            pace(for: window)
                        }
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 18) {
                    ForEach(windows.sorted { $0.kind.sortOrder < $1.kind.sortOrder }) { window in
                        VStack(alignment: .leading, spacing: 8) {
                            windowContent(window)
                            pace(for: window)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }

            if !windows.isEmpty, !displayedScopedLimits.isEmpty {
                VStack(alignment: .leading, spacing: isTerminal ? 4 : 6) {
                    Text("claude.modelLimits.title")
                        .font(isTerminal ? .system(size: 11, design: .monospaced) : .caption)
                        .foregroundStyle(.secondary)
                    ForEach(displayedScopedLimits) { limit in
                        scopedLimitRow(limit)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(provider.rawValue + "-model-limits")
            }

            if provider == .claude && windows.isEmpty {
                if explainsPassiveSource && !isTerminal && historicalReport == nil {
                    Text("claude.passive.codeRequired")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Link("claude.officialUsage", destination: Self.officialClaudeUsageURL)
                    .font(.caption)
                    .accessibilityIdentifier("claude-official-usage")
            }

            VStack(alignment: .leading, spacing: compact ? 3 : 5) {
                if let statusText {
                    (usesCachedData ? Text("status.cached") + Text(verbatim: " · ") + statusText : statusText)
                        .foregroundStyle(badge == .refreshing ? palette.connectionAccent
                            : badge == .unavailable ? palette.errorColor : palette.staleAccent)
                        .lineLimit(isTerminal || compact ? 1 : nil)
                        .help(statusText)
                        .accessibilityIdentifier(provider.rawValue + "-issue")
                } else if usesCachedData {
                    Text("status.cached").foregroundStyle(palette.staleAccent)
                }
                Text(verbatim: sourceTimeText).foregroundStyle(.secondary)
                    .lineLimit(historicalReport != nil ? nil : isTerminal || compact ? 1 : nil)
                    .help(sourceTimeTooltip)
                    .accessibilityIdentifier(provider.rawValue + "-source-time")
                if let sourceAgeText {
                    Text(verbatim: sourceAgeText).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier(provider.rawValue + "-source-age")
                }
            }
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)

            if !compact && !isTerminal && showsDetails {
                Button(detailsLabel, action: openDetails).controlSize(.small)
                    .accessibilityIdentifier(provider == .claude ? "claude-open-setup" : "provider-codex-open-details")
            }
        }
        .padding(isTerminal ? 0 : compact ? 14 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if !isTerminal { RoundedRectangle(cornerRadius: 12).fill(palette.elevated) }
        }
        .overlay {
            if !isTerminal { RoundedRectangle(cornerRadius: 12).stroke(palette.border, lineWidth: 1) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(provider == .claude ? "claude-quota-section" : "codex-quota-section")
    }

    static let officialClaudeUsageURL = URL(string: "https://claude.ai/settings/usage")!

    private var sourceTimeTooltip: Text {
        let time = Text(verbatim: sourceTimeText)
        guard let sourceTimeHelp else { return time }
        return time + Text(verbatim: "\n") + Text(sourceTimeHelp)
    }

    private func windowIdentifier(_ window: QuotaWindowSnapshot) -> String {
        (windowIdentifierPrefix ?? (provider == .claude ? "claude-quota" : "provider-codex-quota"))
            + "-" + window.kind.rawValue
    }

    private func resetPresentation(_ window: QuotaWindowSnapshot) -> QuotaResetPresentation {
        QuotaResetPresentation(resetsAt: window.resetsAt, now: now, language: language,
                               locale: resetLocale, calendar: resetCalendar, timeZone: timeZone)
    }

    @ViewBuilder
    private func pace(for window: QuotaWindowSnapshot) -> some View {
        if !usesCachedData, let trend = trends[window.kind] {
            QuotaPaceView(trend: trend, kind: window.kind, now: now, language: language,
                          palette: palette, compact: compact || isTerminal,
                          followingTrend: window.kind == .fiveHour ? trends[.weekly] : nil)
        } else if !usesCachedData {
            MissingPaceReason(window: window, now: now)
        }
    }

    private func windowContent(_ window: QuotaWindowSnapshot) -> some View {
        let percent = QuotaFormatting.percent(precise: window.preciseRemainingPercent, language: language)
        let color = palette.quotaColor(for: QuotaLevel(preciseRemainingPercent: window.preciseRemainingPercent))
        let reset = resetPresentation(window)
        return VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            Text(window.kind.localizedKey).font(.caption).foregroundStyle(.secondary)
            QuotaCardMeter(remainingPercent: window.preciseRemainingPercent,
                           percentageText: percent, color: color, compact: compact)
            (Text("quota.resets") + Text(verbatim: " " + reset.countdown))
                .font(.caption2).foregroundStyle(.secondary)
                .lineLimit(1).help(Text(verbatim: reset.absolute))
            Text(verbatim: reset.absolute)
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            StatusAccessibilityText.quotaWindow(window.kind)
                + Text(verbatim: ", ") + StatusAccessibilityText.remainingPercent(percent)
                + Text(verbatim: ", " + reset.accessibilityLabel)
        )
        .accessibilityIdentifier(windowIdentifier(window))
    }

    /// Model limits use the same meters as shared windows in each surface.
    private func scopedLimitRow(_ limit: ProviderScopedLimit) -> some View {
        let percent = QuotaFormatting.percent(precise: limit.window.preciseRemainingPercent, language: language)
        let color = palette.quotaColor(for: QuotaLevel(preciseRemainingPercent: limit.window.preciseRemainingPercent))
        let reset = resetPresentation(limit.window)
        return VStack(alignment: .leading, spacing: isTerminal ? 7 : 6) {
            if isTerminal {
                QuotaMeterRow(
                    title: Text(verbatim: limit.name), remainingPercent: limit.window.remainingPercent,
                    percentageText: percent, color: color,
                    trailing: (Text("quota.resets") + Text(verbatim: " " + reset.countdown))
                        .foregroundStyle(.secondary),
                    titleLineLimit: 1
                )
                QuotaAbsoluteResetLine(text: reset.absolute)
            } else {
                Text(verbatim: limit.name).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                QuotaCardMeter(remainingPercent: limit.window.preciseRemainingPercent,
                               percentageText: percent, color: color, compact: compact)
                (Text("quota.resets") + Text(verbatim: " " + reset.countdown))
                    .font(.caption2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: reset.absolute)
                    .font(.caption2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .help(Text(verbatim: limit.name + ", " + reset.absolute))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Text(verbatim: limit.name + ", ")
                + StatusAccessibilityText.remainingPercent(percent)
                + Text(verbatim: ", " + reset.accessibilityLabel)
        )
        .accessibilityIdentifier(provider.rawValue + "-model-limit-" + limit.id)
    }
}
