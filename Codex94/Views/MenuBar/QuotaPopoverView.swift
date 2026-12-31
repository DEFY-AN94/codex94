import AppKit
import SwiftUI

struct QuotaPopoverView: View {
    @ObservedObject var store: AppStore
    let openDashboard: (DashboardSection?) -> Void
    let quit: () -> Void
    var referenceDate: Date? = nil
    var resetTimeZone: TimeZone = .autoupdatingCurrent
    var showFloatingWindow: (() -> Void)? = nil
    @ObservedObject var session = QuotaPopoverSession()

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if store.preferences.resolvedPopoverTheme != .classic {
                ThemedPopover(store: store, openDashboard: openDashboard, quit: quit, referenceDate: referenceDate,
                              timeZone: resetTimeZone, showFloatingWindow: showFloatingWindow)
                    .id(session.presentation)
            } else if store.preferences.enabledProviders == [.codex] {
                if store.preferences.hasChosenIdentityMode {
                    quotaContent
                } else {
                    IdentityChoiceView(store: store) { openDashboard(.providers) }
                }
            } else {
                providerContent
            }
        }
        .frame(width: QuotaPopoverLayout.contentWidth, alignment: .top)
        .fixedSize(horizontal: true, vertical: true)
        .background(store.preferences.resolvedPopoverTheme == .classic ? palette.background : Color.clear)
        .codex94Environment(store.preferences)
    }

    private var palette: Codex94Palette {
        Codex94Palette.resolve(
            store.preferences.theme,
            scheme: colorScheme,
            overrides: store.preferences.statusAccentOverrides
        )
    }

    private var browsableBuckets: [QuotaBucketSnapshot] {
        (store.snapshot?.displayableBuckets ?? []).filter { !$0.windows.isEmpty }
    }

    private var quotaContent: some View {
        VStack(spacing: 0) {
            codexDataContent
            Divider()
            commandRows
        }
    }

    @ViewBuilder
    private var codexDataContent: some View {
        header
        if browsableBuckets.count > 1 {
            Divider()
            modelPicker()
        }
        Divider()
        quotaRows
        stateBanner
        ResetCreditsView(store: store, compact: true)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
    }

    private var providerContent: some View {
        VStack(spacing: 0) {
            if store.preferences.enabledProviders.isEmpty {
                ProvidersDisabledView { openDashboard(.providers) }
            } else if store.preferences.codexMonitoringEnabled {
                QuotaPopoverScrollViewport {
                    providerScrollContent
                }
                .accessibilityIdentifier("provider-quota-sections")
            } else {
                QuotaPopoverScrollViewport {
                    claudeSection
                }
            }
            Divider()
            commandRows
        }
    }

    /// Kept separate so layout tests can measure the same complete content,
    /// including browsing and recovery hints, independently of its viewport.
    var providerScrollContent: some View {
        VStack(spacing: 14) {
            ProviderQuotaSummaries(
                store: store, openDashboard: openDashboard,
                referenceDate: referenceDate, resetTimeZone: resetTimeZone
            )
            providerDetails
        }
        .padding(14)
    }

    private var providerDetails: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.preferences.hasChosenIdentityMode {
                if browsableBuckets.count > 1 { modelPicker(inset: 0) }
                stateBanner
                ResetCreditsView(store: store, compact: true).padding(.vertical, 4)
            } else {
                IdentityChoiceView(store: store) { openDashboard(.providers) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("provider-quota-details")
    }

    private var claudeSection: some View {
        ClaudePopoverQuotaSection(
            store: store, openSetup: { openDashboard(.providers) }, referenceDate: referenceDate
        )
        .padding(14)
    }

    private var header: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let presentation = store.viewedStatusPresentation
            let now = referenceDate ?? context.date

            HStack(spacing: 12) {
                RingGaugeView(
                    remainingPercent: store.viewedWindow?.remainingPercent,
                    color: palette.quotaColor(for: presentation.quotaLevel),
                    lineWidth: 3
                )
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 3) {
                    Text(QuotaFormatting.popoverTitle(
                        bucketName: viewedBucketName,
                        planType: store.viewedBucket?.planType,
                        remainingPercent: store.viewedWindow?.remainingPercent,
                        language: store.preferences.language
                    ))
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        ConnectionBadgeView(
                            badge: presentation.connectionBadge,
                            color: palette.connectionBadgeColor(for: presentation.connectionBadge),
                            size: 9
                        )
                        .accessibilityHidden(true)

                        StatusVisibleText.context(presentation, now: now)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                }

                Spacer()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(headerAccessibilityLabel(
                presentation: presentation,
                now: now
            ))
            .accessibilityIdentifier("quota-popover-header")
            .padding(.horizontal, 18)
            .padding(.vertical, 15)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var viewedBucketName: String {
        guard let snapshot = store.snapshot, let bucket = store.viewedBucket else {
            return "Codex"
        }
        return snapshot.displayName(for: bucket)
    }

    private func headerAccessibilityLabel(
        presentation: StatusPresentation,
        now: Date
    ) -> Text {
        Text(verbatim: StatusAccessibilityString.quotaSummary(
            bucketName: viewedBucketName,
            window: store.viewedWindow,
            presentation: presentation,
            now: now,
            language: store.preferences.language,
            timeZone: resetTimeZone
        ))
    }

    private func modelPicker(inset: CGFloat = 18) -> some View {
        CodexModelPicker(store: store, browsableBuckets: browsableBuckets, inset: inset)
    }

    private var quotaRows: some View {
        let trends = store.quotaTrends(for: store.viewedBucket)
        return VStack(spacing: 14) {
            if let fiveHour = store.viewedBucket?.window(.fiveHour) {
                QuotaWindowRow(
                    window: fiveHour,
                    palette: palette,
                    language: store.preferences.language,
                    referenceDate: referenceDate,
                    timeZone: resetTimeZone, trend: trends[.fiveHour], followingTrend: trends[.weekly]
                )
            }
            if let weekly = store.viewedBucket?.window(.weekly) {
                QuotaWindowRow(
                    window: weekly,
                    palette: palette,
                    language: store.preferences.language,
                    referenceDate: referenceDate,
                    timeZone: resetTimeZone, trend: trends[.weekly]
                )
            }
            if store.viewedBucket?.windows.isEmpty != false {
                HStack(spacing: 12) {
                    Text("--")
                        .frame(width: 58, alignment: .leading)
                    Text(String(repeating: "░", count: 20))
                        .foregroundStyle(.secondary.opacity(0.45))
                        .lineLimit(1)
                        // Fit all 20 segments like QuotaBarView without assigning
                        // a percentage or an accessibility value to missing data.
                        .minimumScaleFactor(0.75)
                        .frame(width: 170, alignment: .leading)
                    Text("--")
                        .frame(width: 54, alignment: .trailing)
                    Spacer()
                }
                .font(.system(size: 14, design: .monospaced))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
    }

    private var stateBanner: some View {
        CodexQuotaFeedback(store: store, resetTimeZone: resetTimeZone,
                           openDashboard: openDashboard)
    }

    var commandRows: some View {
        VStack(spacing: 2) {
            CommandRow(
                title: Text(store.preferences.enabledProviders.count > 1 ? "providers.refreshAll" : "command.refresh"),
                systemImage: "arrow.clockwise",
                shortcut: "⌘R",
                action: { store.refreshAll(trigger: .manual) }
            )
            .disabled(store.preferences.enabledProviders.isEmpty)
            .keyboardShortcut("r", modifiers: .command)

            if store.preferences.claudeMonitoringEnabled {
                ClaudeReadOnceActionView(store: store, compact: true)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
            }

            CommandRow(
                title: Text("command.dashboard"),
                systemImage: "slider.horizontal.3",
                shortcut: "⌘,",
                action: { openDashboard(nil) }
            )

            if let showFloatingWindow {
                CommandRow(
                    title: Text("floating.toggle"),
                    systemImage: "rectangle.on.rectangle",
                    shortcut: "",
                    action: showFloatingWindow
                )
                .accessibilityIdentifier("popover-floating-toggle")
            }

            Divider().padding(.vertical, 5)

            CommandRow(
                title: Text("command.quit"),
                systemImage: "power",
                shortcut: "⌘Q",
                action: quit
            )
            .keyboardShortcut("q", modifiers: .command)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }
}

/// Both popover paths share the same opt-in and leave Dashboard cards unchanged.
struct ClaudePopoverQuotaSection: View {
    @ObservedObject var store: AppStore
    let openSetup: () -> Void
    var referenceDate: Date? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ClaudeQuotaCard(
                store: store.claudeStore, language: store.preferences.language,
                openSetup: openSetup, referenceDate: referenceDate,
                accentOverrides: store.preferences.statusAccentOverrides, compact: true, style: .terminal,
                popoverFable: Binding(
                    get: { store.preferences.claudePopoverShowsFable },
                    set: { store.preferences.claudePopoverShowsFable = $0 }
                )
            )
            Button("claude.health.viewDetails", action: openSetup)
                .font(.caption)
                .controlSize(.small)
                .accessibilityIdentifier("claude-source-health-details")
        }
    }
}

/// The complete first block of the multi-service scroll view. Sharing this
/// view lets layout tests measure the same two summaries that users see.
struct ProviderQuotaSummaries: View {
    @ObservedObject var store: AppStore
    let openDashboard: (DashboardSection?) -> Void
    var referenceDate: Date? = nil
    var resetTimeZone: TimeZone = .autoupdatingCurrent
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 12) {
            codexSummary
            Divider()
            ClaudePopoverQuotaSection(
                store: store, openSetup: { openDashboard(.providers) }, referenceDate: referenceDate
            )
        }
        // Keep the group's identifier from replacing native child controls' identifiers.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("provider-quota-summaries")
    }

    private var palette: Codex94Palette {
        .resolve(store.preferences.theme, scheme: colorScheme,
                 overrides: store.preferences.statusAccentOverrides)
    }

    private var codexSummary: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = referenceDate ?? context.date
            let presentation = store.viewedStatusPresentation
            let issue = presentation.issue
            let bucketName = store.viewedBucket.flatMap { store.snapshot?.displayName(for: $0) } ?? "Codex"
            let title = bucketName == "Codex" ? "Codex" : "Codex · " + bucketName
            ProviderQuotaCardContent(
                provider: .codex, title: title, sourceTitle: "providers.codexSource",
                windows: store.viewedBucket?.windows ?? [], badge: presentation.connectionBadge,
                usesCachedData: presentation.usesCachedData,
                statusText: store.isRefreshing ? Text("status.refreshing") : issue.map { Text($0.localizedKey) },
                sourceTimeText: StatusAccessibilityString.statusContext(
                    presentation, now: now, language: store.preferences.language, bundle: .main
                ),
                emptyText: store.preferences.hasChosenIdentityMode ? "overview.noQuotaData" : "providers.codexNeedsSetup",
                refreshLabel: "providers.refreshCodex", detailsLabel: "providers.codexDetails",
                canRefresh: store.preferences.hasChosenIdentityMode && !store.isRefreshing, showsDetails: true,
                language: store.preferences.language, now: now, palette: palette,
                refresh: { store.refresh(trigger: .manual) }, openDetails: { openDashboard(.connection) },
                timeZone: resetTimeZone, compact: true, style: .terminal,
                trends: store.quotaTrends(for: store.viewedBucket)
            )
        }
    }

}

struct QuotaWindowRow: View {
    let window: QuotaWindowSnapshot
    let palette: Codex94Palette
    let language: LanguagePreference
    var referenceDate: Date? = nil
    var locale: Locale? = nil
    var calendar = Calendar(identifier: .gregorian)
    var timeZone: TimeZone = .autoupdatingCurrent
    var accessibilityIdentifier: String? = nil
    var trend: QuotaTrend? = nil
    var followingTrend: QuotaTrend? = nil

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let reset = QuotaResetPresentation(
                resetsAt: window.resetsAt,
                now: referenceDate ?? context.date,
                language: language,
                locale: locale,
                calendar: calendar,
                timeZone: timeZone
            )
            VStack(alignment: .leading, spacing: 4) {
                QuotaWindowRowContent(
                    window: window,
                    palette: palette,
                    reset: reset,
                    accessibilityIdentifier: accessibilityIdentifier,
                    language: language
                )
                if let trend {
                    QuotaPaceView(trend: trend, kind: window.kind, now: referenceDate ?? context.date,
                                  language: language, palette: palette, compact: true, followingTrend: followingTrend)
                } else {
                    MissingPaceReason(window: window, now: referenceDate ?? context.date)
                }
            }
        }
    }
}

struct QuotaWindowRowContent: View {
    let window: QuotaWindowSnapshot
    let palette: Codex94Palette
    let reset: QuotaResetPresentation
    var accessibilityIdentifier: String? = nil
    var language: LanguagePreference = .english
    var showsResetCountdown = true

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            QuotaWindowMainRow(window: window, palette: palette, countdown: reset.countdown,
                               language: language, showsResetCountdown: showsResetCountdown)
            QuotaAbsoluteResetLine(text: reset.absolute)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(
            accessibilityIdentifier ?? "quota-window-" + window.kind.rawValue
        )
    }

    private var accessibilityLabel: Text {
        StatusAccessibilityText.quotaWindow(window.kind)
            + Text(verbatim: ", ")
            + StatusAccessibilityText.remainingPercent(
                QuotaFormatting.percent(precise: window.preciseRemainingPercent, language: language)
            )
            + Text(verbatim: ", " + reset.accessibilityLabel)
    }
}

struct QuotaWindowMainRow: View {
    let window: QuotaWindowSnapshot
    let palette: Codex94Palette
    let countdown: String
    var language: LanguagePreference = .english
    var showsResetCountdown = true

    var remainingPercentText: String {
        QuotaFormatting.percent(precise: window.preciseRemainingPercent, language: language)
    }

    var body: some View {
        QuotaMeterRow(
            title: Text(window.kind.localizedKey), remainingPercent: window.remainingPercent,
            percentageText: remainingPercentText, color: quotaColor,
            trailing: Group {
                if showsResetCountdown {
                    (Text("quota.resets") + Text(verbatim: " " + countdown)).foregroundStyle(.secondary)
                }
            }
        )
    }

    private var quotaColor: Color {
        palette.quotaColor(for: QuotaLevel(preciseRemainingPercent: window.preciseRemainingPercent))
    }
}

struct QuotaAbsoluteResetLine: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.secondary)
            .lineLimit(nil)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct CodexModelPicker: View {
    @ObservedObject var store: AppStore
    let browsableBuckets: [QuotaBucketSnapshot]
    let inset: CGFloat

    var body: some View {
        let names = store.snapshot.map { QuotaFormatting.bucketMenuNames(in: $0) } ?? [:]
        return HStack(spacing: 12) {
            Text("quota.model")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Picker("quota.model", selection: Binding(
                get: { store.viewedBucket?.limitID ?? store.snapshot?.defaultLimitID ?? "" },
                set: { store.setViewedBucket($0) }
            )) {
                ForEach(browsableBuckets) { bucket in
                    Text(verbatim: names[bucket.limitID] ?? "Codex")
                    .help(Text(verbatim: store.snapshot?.displayName(for: bucket) ?? "Codex"))
                    .accessibilityLabel(Text(verbatim: store.snapshot?.displayName(for: bucket) ?? "Codex"))
                    .tag(bucket.limitID)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: 300)
            Spacer()
        }
        .padding(.horizontal, inset)
        .padding(.vertical, 11)
    }
}

struct CodexQuotaFeedback: View {
    @ObservedObject var store: AppStore
    @Environment(\.colorScheme) private var scheme
    let resetTimeZone: TimeZone
    let openDashboard: (DashboardSection?) -> Void

    var body: some View {
        let presentation = store.viewedStatusPresentation
        let palette = Codex94Palette.resolve(store.preferences.theme, scheme: scheme,
                                             overrides: store.preferences.statusAccentOverrides)

        CodexReadFeedback(store: store)
            .padding(.horizontal, 16)

        if presentation.usesCachedData {
            Divider()
            StatusBanner(
                badge: .stale,
                color: palette.connectionBadgeColor(for: .stale),
                text: cachedBannerText(presentation: presentation),
                accessibilityText: cachedBannerText(presentation: presentation),
                recoveryDestination: presentation.issue?.recoveryDestination,
                openDashboard: openDashboard,
                nextAutomaticAttempt: nextAutomaticAttempt
            )
        } else if presentation.connectionBadge == .unavailable {
            Divider()
            StatusBanner(
                badge: .unavailable,
                color: palette.errorColor,
                text: issueText(for: presentation),
                accessibilityText: issueText(for: presentation),
                recoveryDestination: presentation.issue?.recoveryDestination,
                openDashboard: openDashboard,
                nextAutomaticAttempt: nextAutomaticAttempt
            )
        }
    }

    private var nextAutomaticAttempt: String? {
        ConnectionRecoveryText.nextAttempt(
            at: store.nextAutomaticRefreshAt,
            language: store.preferences.language,
            timeZone: resetTimeZone
        )
    }

    private func issueText(for presentation: StatusPresentation) -> Text {
        Text(presentation.issue?.localizedKey ?? "error.connectionFailed")
    }

    private func cachedBannerText(
        presentation: StatusPresentation
    ) -> Text {
        let issue = presentation.issue?.localizedKey ?? "error.connectionFailed"
        return Text("status.cached")
            + Text(verbatim: " · ")
            + Text(issue)
    }
}

struct StatusBanner: View {
    let badge: ConnectionBadge
    let color: Color
    let text: Text
    let accessibilityText: Text
    let recoveryDestination: ConnectionRecoveryDestination?
    let openDashboard: (DashboardSection?) -> Void
    var nextAutomaticAttempt: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                ConnectionBadgeView(badge: badge, color: color, size: 11)
                    .accessibilityHidden(true)
                text
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
            .accessibilityIdentifier("quota-failure-reason")

            if let nextAutomaticAttempt {
                Text(verbatim: nextAutomaticAttempt)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("quota-next-automatic-refresh")
            }

            if let recoveryDestination {
                Button {
                    openDashboard(recoveryDestination.dashboardSection)
                } label: {
                    Text(recoveryDestination.localizedKey)
                }
                .controlSize(.small)
                .help(Text(recoveryDestination.helpKey))
                .accessibilityLabel(Text(recoveryDestination.localizedKey))
                .accessibilityHint(Text(recoveryDestination.helpKey))
                .accessibilityIdentifier("quota-recovery-button")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .accessibilityElement(children: .contain)
    }
}

private struct CommandRow: View {
    let title: Text
    let systemImage: String
    let shortcut: String
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .frame(width: 18)
                title
                Spacer()
                Text(shortcut)
                    .foregroundStyle(.tertiary)
            }
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 9)
            .frame(height: 34)
            .contentShape(Rectangle())
            .background(hovering ? Color.accentColor.opacity(0.13) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct IdentityChoiceView: View {
    @ObservedObject var store: AppStore
    let openServices: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                Image(systemName: "circle.dotted.circle")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 3) {
                    Text("identity.title")
                        .font(.system(size: 16, weight: .semibold, design: .monospaced))
                    Text("identity.subtitle")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(18)

            Divider()

            CodexIdentityChoices(store: store)

            VStack(alignment: .leading, spacing: 6) {
                Label("identity.getStarted", systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("identity.openServices", action: openServices)
                    .buttonStyle(.link)
                    .font(.caption)
                    .accessibilityIdentifier("onboarding-open-services")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
        .padding(.bottom, 10)
    }
}

/// The popover and Connection page both require an explicit first choice.
/// A segmented picker would make the stored default look like consent.
struct CodexIdentityChoices: View {
    let store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            IdentityOption(
                icon: "person.crop.circle.badge.checkmark",
                title: Text("identity.account"),
                detail: Text("identity.account.detail"),
                highlighted: true,
                action: { store.chooseIdentityMode(.quotaAndAccount) }
            )
            IdentityOption(
                icon: "gauge.with.dots.needle.50percent",
                title: Text("identity.quotaOnly"),
                detail: Text("identity.quotaOnly.detail"),
                highlighted: false,
                action: { store.chooseIdentityMode(.quotaOnly) }
            )
        }
    }
}

private struct IdentityOption: View {
    let icon: String
    let title: Text
    let detail: Text
    let highlighted: Bool
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(highlighted ? Color.accentColor : Color.secondary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 3) {
                    title.font(.system(size: 13, weight: .semibold))
                    detail
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .frame(height: 56)
            .contentShape(Rectangle())
            .background(
                hovering || highlighted
                    ? Color.accentColor.opacity(highlighted ? 0.12 : 0.08)
                    : .clear
            )
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .padding(.horizontal, 10)
        .padding(.top, 8)
    }
}
