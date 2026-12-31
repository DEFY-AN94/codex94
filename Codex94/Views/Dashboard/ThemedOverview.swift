import SwiftUI

struct ThemedOverview: View {
    @ObservedObject var store: AppStore
    let openSection: (DashboardSection) -> Void
    var referenceDate: Date? = nil
    var timeZone: TimeZone = .autoupdatingCurrent

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { geometry in
            let inset: CGFloat = geometry.size.width < 800 ? 20 : 36
            let width = min(1_150, max(1, geometry.size.width - 2 * inset))
            ScrollView {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    let style = InterfaceStyle(store.preferences.interfaceTheme, scheme: scheme,
                                               overrides: store.preferences.statusAccentOverrides,
                                               highContrast: contrast == .increased)
                    let board = QuotaBoard.current(store: store, popover: false,
                                                   now: referenceDate ?? context.date,
                                                   timeZone: timeZone, style: style)
                    VStack(alignment: .leading, spacing: 20) {
                        QuotaBoardLayout(board: board, width: width,
                                         refresh: { store.refreshProvider($0) },
                                         canRefresh: { provider in
                            provider == .codex ? !store.isRefreshing :
                                !store.claudeStore.isRefreshing && !store.claudeStore.isCheckingLocalReports
                        }, regularClaudeCLI: store.claudeStore.isCLIUsageEnabled)
                        BoardNotices(store: store, board: board, compact: false, openSection: openSection)
                        if !board.services.isEmpty {
                            ModelDisclosure(store: store, board: board)
                            QuotaDetails(store: store, board: board, compact: false, openSection: openSection)
                        }
                    }
                    .frame(width: width, alignment: .leading)
                    .padding(.vertical, 28)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityIdentifier("overview-page")
    }
}

/// Reuse the original error, identity and historical report decisions. These
/// messages must remain reachable even when the detail drawer is closed.
struct BoardNotices: View {
    @ObservedObject var store: AppStore
    let board: QuotaBoard
    let compact: Bool
    var summary = false
    let openSection: (DashboardSection) -> Void

    var body: some View {
        if store.preferences.enabledProviders.isEmpty {
            ProvidersDisabledView { openSection(.providers) }
        }
        if store.preferences.codexMonitoringEnabled {
            if store.preferences.hasChosenIdentityMode {
                if board.service(.codex) == nil {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: "Codex").font(.headline)
                        Text(store.snapshot == nil ? "overview.noSnapshot" : "overview.noQuotaData")
                        ResetCreditsView(store: store, compact: true)
                    }
                }
                if store.isRefreshing {
                    Label("status.refreshing", systemImage: "arrow.clockwise")
                        .font(.caption)
                }
                CodexQuotaFeedback(store: store, resetTimeZone: board.timeZone) {
                    openSection($0 ?? .overview)
                }
            } else if compact {
                IdentityChoiceView(store: store) { openSection(.providers) }
            } else {
                CodexSetupPrompt { openSection(.connection) }
            }
        }
        if store.preferences.claudeMonitoringEnabled {
            claudeMessages
        }
    }

    @ViewBuilder private var claudeMessages: some View {
        let card = ClaudeQuotaCard(
            store: store.claudeStore, language: board.language, openSetup: { openSection(.providers) },
            referenceDate: board.now, accentOverrides: board.style.overrides, compact: compact,
            style: compact ? .terminal : .card,
            popoverFable: compact ? Binding(get: { store.preferences.claudePopoverShowsFable },
                                             set: { store.preferences.claudePopoverShowsFable = $0 }) : nil
        ).content(at: board.now, palette: board.legacyPalette)
        if let history = card.displayedHistory {
            ThemedClaudeHistory(report: history, card: card, board: board, summary: summary)
        } else if board.service(.claude) == nil {
            card
            if compact {
                Button("claude.health.viewDetails") { openSection(.providers) }
                    .controlSize(.small)
            }
        } else {
            if !compact && board.style.theme != .grove, store.claudeStore.source == .statusline {
                Label(LocalizedStringKey(card.sourceTitleKey), systemImage: "info.circle")
                    .font(.callout).accessibilityIdentifier("claude-source-notice")
            }
            if let key = card.statusKey {
                Label(LocalizedStringKey(key), systemImage: card.badge == .refreshing ? "arrow.clockwise" : "clock")
                    .font(.caption).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("claude-issue")
            }
            if let note = card.reportAgeText, !compact {
                Text(verbatim: note).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// Named models remain inspectable without competing with the shared limits.
/// Use the model's own identifier so duplicate display names cannot swap rows.
private struct ModelDisclosure: View {
    @ObservedObject var store: AppStore
    let board: QuotaBoard

    private var models: [QuotaBoard.Service] {
        board.services.flatMap { service -> [QuotaBoard.Service] in
            guard let snapshot = store.providerSnapshot(for: service.id) else { return [] }
            return snapshot.displayableBuckets.compactMap { bucket in
                guard bucket.limitID != service.windows.first?.id.bucket else { return nil }
                return QuotaBoard.service(snapshot: snapshot, bucket: bucket, reportedAt: service.reportedAt,
                                          source: service.source, cached: service.cached,
                                          trends: service.id == .codex ? store.quotaTrends(for: bucket) : [:])
            }
        }
    }

    var body: some View {
        let rows = models
        let style = board.style
        let credits = board.service(.codex)
        if !rows.isEmpty || (style.theme == .glacier && credits != nil) {
            HStack(alignment: .top, spacing: 12) {
                if !rows.isEmpty {
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(rows, id: \.windows.first?.id) { service in
                                ServiceDetails(service: service, board: board, compact: false)
                            }
                        }
                        .padding(.top, 10)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(style.theme == .ledger ? "interface.byModel" : "interface.models")
                                .font(.headline)
                            if let low = QuotaBoard.modelWarning(in: rows) {
                                HStack(spacing: 5) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(style.meter(low.reading.remaining))
                                        .accessibilityHidden(true)
                                    Text(verbatim: low.name).lineLimit(1).truncationMode(.middle)
                                        .help(Text(verbatim: low.name))
                                    Text(low.reading.label).fixedSize()
                                    Text(verbatim: board.percent(low.reading)).monospacedDigit().fixedSize()
                                }
                                .font(.callout.weight(.medium))
                                .foregroundStyle(style.ink)
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("theme-low-model")
                            }
                        }
                    }
                    .accessibilityIdentifier("theme-model-limits")
                }
                if style.theme == .glacier, let credits {
                    Spacer(minLength: 0)
                    ThemedCredits(service: credits, showProvider: true)
                }
            }
            .padding(style.theme == .glacier ? 14 : 0)
            .background {
                if style.theme == .glacier {
                    RoundedRectangle(cornerRadius: 12).fill(style.surface.opacity(0.6))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(style.line) }
                }
            }
        }
    }
}

struct QuotaDetails: View {
    @ObservedObject var store: AppStore
    let board: QuotaBoard
    let compact: Bool
    let openSection: (DashboardSection) -> Void

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(board.services) { service in
                    ServiceDetails(service: service, board: board, compact: compact)
                    HStack {
                        let isCodex = service.id == .codex
                        let refresh: LocalizedStringKey = isCodex ? "providers.refreshCodex" :
                            (store.claudeStore.isCLIUsageEnabled ? "claude.refresh" : "claude.passive.reread")
                        Button(refresh) { store.refreshProvider(service.id) }
                            .help(Text(isCodex ? "providers.refreshCodex" :
                                (store.claudeStore.isCLIUsageEnabled ? "claude.cliUsage.regularRefresh.help" :
                                 "claude.passive.reread.help")))
                            .disabled(isCodex ? store.isRefreshing :
                                store.claudeStore.isRefreshing || store.claudeStore.isCheckingLocalReports)
                        Button(isCodex ? "providers.codexDetails" : "claude.health.viewDetails") {
                            openSection(isCodex ? .connection : .providers)
                        }
                    }
                    .controlSize(.small)
                }
            }
            .padding(.vertical, 8)
        } label: {
            Text("interface.details").font(compact ? .callout : .headline)
        }
        .accessibilityIdentifier("theme-quota-details")
    }
}

private struct ServiceDetails: View {
    let service: QuotaBoard.Service
    let board: QuotaBoard
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(verbatim: service.name).font(.headline).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text(service.source)
                if let plan = service.plan { Text(verbatim: plan) }
                ReportStamp(board: board, service: service)
            }
            .font(.caption)
            ForEach(service.windows) { reading in
                HStack(spacing: 8) {
                    Text(reading.label)
                    Text(verbatim: board.percent(reading)).monospacedDigit().bold()
                    QuotaRail(style: board.style, value: reading.remaining, height: 6)
                    if !compact || service.id != .claude || reading.window.kind != .fiveHour {
                        Text(verbatim: board.reset(reading).countdown).monospacedDigit()
                    }
                }
                .modifier(ReadingAccessibility(board: board, reading: reading, compact: compact))
                Text(verbatim: board.reset(reading).absolute)
                    .fixedSize(horizontal: false, vertical: true)
                    .font(.caption).foregroundStyle(board.style.muted)
                if !reading.cached, let trend = reading.trend {
                    QuotaPaceView(trend: trend, kind: reading.window.kind, now: board.now, language: board.language,
                                  palette: board.legacyPalette, compact: compact)
                } else if !reading.cached {
                    MissingPaceReason(window: reading.window, now: board.now)
                }
            }
        }
    }
}
