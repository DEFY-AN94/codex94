import SwiftUI

/// Same NSPopover, services and actions as Classic. Keep commands outside the
/// measured viewport so an extra model, status or warning cannot bury them.
struct ThemedPopover: View {
    @ObservedObject var store: AppStore
    let openDashboard: (DashboardSection?) -> Void
    let quit: () -> Void
    let referenceDate: Date?
    let timeZone: TimeZone
    let showFloatingWindow: (() -> Void)?

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var more = false
    @FocusState private var moreFocused: Bool

    private var style: InterfaceStyle {
        InterfaceStyle(store.preferences.resolvedPopoverTheme, scheme: scheme,
                       overrides: store.preferences.statusAccentOverrides, highContrast: contrast == .increased)
    }

    var body: some View {
        VStack(spacing: 0) {
            QuotaPopoverScrollViewport {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    let board = QuotaBoard.current(store: store, popover: true, now: referenceDate ?? context.date,
                                                   timeZone: timeZone, style: style)
                    ThemedPopoverContents(store: store, board: board, more: more, openDashboard: openDashboard,
                                          quit: quit, collapse: { more = false; moreFocused = true })
                }
            }
            .accessibilityIdentifier("provider-quota-sections")
            Divider()
            footer
        }
        .background {
            ZStack {
                ThemeBackdrop(style: style, panel: true)
                    .id(style.theme)
                    .transition(.opacity)
            }
            .animation(InterfaceTheme.transition(reduceMotion: reduceMotion), value: style.theme)
        }
        .foregroundStyle(style.ink)
        .tint(style.accent)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button { store.refreshAll(trigger: .manual) } label: {
                Label(store.preferences.enabledProviders.count > 1 ? "interface.refreshAll" : "command.refresh",
                      systemImage: "arrow.clockwise")
            }
            .disabled(store.preferences.enabledProviders.isEmpty)
            .keyboardShortcut("r", modifiers: .command)
            .help(store.preferences.claudeMonitoringEnabled && store.claudeStore.isCLIUsageEnabled
                  ? Text("claude.cliUsage.regularRefresh.help") : Text("command.refresh"))
            Spacer(minLength: 0)
            Button { openDashboard(nil) } label: {
                Label("command.dashboard", systemImage: "square.grid.2x2")
            }
            if let showFloatingWindow {
                Spacer(minLength: 0)
                Button(action: showFloatingWindow) {
                    Label("interface.floating", systemImage: "rectangle.on.rectangle")
                }
                .help(Text("floating.toggle"))
                .accessibilityIdentifier("popover-floating-toggle")
            }
            Spacer(minLength: 0)
            Button { more.toggle() } label: {
                Image(systemName: more ? "ellipsis.circle.fill" : "ellipsis.circle")
                    .font(.title2)
            }
            .focused($moreFocused)
            .accessibilityLabel(Text(more ? "interface.less" : "interface.more"))
            .accessibilityIdentifier("theme-more")
        }
        .font(.system(size: 14, weight: .medium))
        .buttonStyle(.plain)
        .lineLimit(1)
        .padding(.horizontal, 20)
        .frame(height: 50)
    }
}

struct ThemedPopoverContents: View {
    @ObservedObject var store: AppStore
    let board: QuotaBoard
    let more: Bool
    let openDashboard: (DashboardSection?) -> Void
    let quit: () -> Void
    let collapse: () -> Void

    @State private var focused: QuotaBoard.Reading.ID?
    @State private var showModels = false
    private var style: InterfaceStyle { board.style }

    var body: some View {
        VStack(alignment: .leading, spacing: board.style.theme == .nightfall ? 5 : 9) {
            if more {
                ForEach(board.services) { service in
                    summary(service)
                }
            } else {
                ForEach(board.services) { service in
                    if service.id != board.services.first?.id && !usesCards { Divider() }
                    serviceGroup(service)
                }
                if board.style.theme == .nightfall, let reading = board.focused(focused) {
                    QuotaTrendChart(board: board, reading: reading, compact: true)
                }
            }
            BoardNotices(store: store, board: board, compact: true, summary: more) { openDashboard($0) }
            if more {
                moreActions
            } else if !board.services.isEmpty {
                QuotaDetails(store: store, board: board, compact: true) { openDashboard($0) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, board.style.theme == .nightfall ? 8 : 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("theme-menu-" + board.style.theme.rawValue)
    }

    private var usesCards: Bool { style.theme == .grove || style.theme == .glacier }

    private var buckets: [QuotaBucketSnapshot] {
        (store.snapshot?.displayableBuckets ?? []).filter { !$0.windows.isEmpty }
    }

    private func serviceGroup(_ service: QuotaBoard.Service) -> some View {
        let spacing: CGFloat = style.theme == .nightfall ? 5 : (style.theme == .grove ? 7 : 9)
        return VStack(alignment: .leading, spacing: spacing) {
            header(service)
            if service.id == .claude { sourceCaption(service) }
            if service.id == .codex && buckets.count > 1 && (showModels || store.preferences.enabledProviders == [.codex]) {
                CodexModelPicker(store: store, browsableBuckets: buckets, inset: 0)
            }
            switch style.theme {
            case .grove:
                ReadingPair(board: board, service: service, diameter: 76, compact: true)
            case .nightfall:
                HStack(spacing: 14) {
                    ForEach(service.windows) { reading in
                        NightfallButton(board: board, reading: reading, compact: true, selection: $focused)
                    }
                }
            case .glacier, .ledger:
                LedgerRows(board: board, service: service, compact: true)
            case .orbit:
                OrbitReadings(board: board, service: service, diameter: 113, compact: true)
            case .classic:
                EmptyView()
            }
            if service.id == .codex && style.theme != .orbit {
                if style.theme != .ledger { Divider() }
                ThemedCredits(service: service)
            }
            if service.id == .claude {
                fableRows
                if style.theme == .glacier {
                    Divider()
                    Button { openDashboard(.providers) } label: {
                        HStack {
                            Text("claude.health.viewDetails")
                            Image(systemName: "chevron.right")
                        }.font(.callout)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("claude-source-health-details")
                }
            }
        }
        .padding(usesCards ? 11 : style.theme == .nightfall ? 0 : 4)
        .background {
            if usesCards {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(style.surface.opacity(style.theme == .glacier && !style.highContrast ? 0.86 : 1))
                    .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(style.line) }
            }
        }
    }

    private func header(_ service: QuotaBoard.Service) -> some View {
        HStack(spacing: 7) {
            ServiceMark(provider: service.id, style: style, size: 30)
            let name = Text(verbatim: service.name)
                .font(.system(size: 17, weight: .bold, design: style.theme == .ledger ? .serif : .default))
                .lineLimit(1).help(Text(verbatim: service.name))
            if service.id == .codex && buckets.count > 1 && store.preferences.claudeMonitoringEnabled {
                Button { showModels.toggle() } label: {
                    HStack(spacing: 4) {
                        name
                        Image(systemName: showModels ? "chevron.up" : "chevron.down").font(.caption)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("quota.model") + Text(verbatim: " " + service.name))
                .accessibilityIdentifier("theme-model-picker-toggle")
            } else {
                name
            }
            if service.id == .claude {
                Toggle("interface.fable", isOn: Binding(
                    get: { store.preferences.claudePopoverShowsFable },
                    set: { store.preferences.claudePopoverShowsFable = $0 }
                ))
                .toggleStyle(.switch).controlSize(.mini).fixedSize()
                .help(Text("claude.popoverShowsFable.help"))
                .accessibilityLabel(Text("claude.popoverShowsFable"))
                .accessibilityIdentifier("claude-popover-shows-fable")
            }
            Spacer(minLength: 2)
            ReportStamp(board: board, service: service).fixedSize(horizontal: false, vertical: true)
            Button { openDashboard(service.id == .codex ? .connection : .providers) } label: {
                Image(systemName: "info.circle").font(.title3)
            }
            .buttonStyle(.borderless)
            .help(Text(service.source))
            .accessibilityLabel(Text(service.id == .codex ? "providers.codexDetails" : "claude.health.viewDetails"))
        }
    }

    private func sourceCaption(_ service: QuotaBoard.Service) -> some View {
        let lastCheck = store.claudeStore.lastManualLocalCheckAt
        let age = ClaudeQuotaHistoryFormatting.relativeAge(since: service.reportedAt,
                                                            now: board.now, language: board.language)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(service.source).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(verbatim: board.text("claude.reportAge %@", [age]))
                    .accessibilityIdentifier("claude-source-age")
            }
            if let lastCheck, (0..<60).contains(board.now.timeIntervalSince(lastCheck)) {
                Text("quota.checkedLocal")
            }
        }
        .font(.caption)
        .foregroundStyle(style.muted)
    }

    private var fableRows: some View {
        let visibility = ClaudeModelLimitVisibility.popover(showFable: store.preferences.claudePopoverShowsFable)
        let rows = ProviderScopedLimit.limits(in: store.claudeStore.snapshot).filter { visibility.includes($0.id) }
        return ForEach(rows) { limit in
            let remaining = limit.window.preciseRemainingPercent
            let reset = QuotaResetPresentation(resetsAt: limit.window.resetsAt, now: board.now,
                                               language: board.language, timeZone: board.timeZone)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(verbatim: limit.name).lineLimit(1).help(Text(verbatim: limit.name))
                    QuotaRail(style: style, value: remaining, height: 7)
                    Text(verbatim: QuotaFormatting.percent(precise: remaining, language: board.language))
                        .fontWeight(.bold).monospacedDigit()
                    Text(verbatim: reset.countdown).font(.caption.monospacedDigit())
                }
                Text(verbatim: reset.absolute).font(.caption).foregroundStyle(style.muted)
            }
            .help(Text(verbatim: limit.name + " · " + reset.accessibilityLabel))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("claude-model-limit-" + limit.id)
        }
    }

    private func summary(_ service: QuotaBoard.Service) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                ServiceMark(provider: service.id, style: style, size: 24)
                Text(verbatim: service.name).font(.headline).lineLimit(1)
                Spacer()
                ReportStamp(board: board, service: service)
            }
            if service.id == .claude { sourceCaption(service) }
            HStack(spacing: 10) {
                if style.theme == .orbit { OrbitMeter(style: style, service: service, diameter: 54) }
                ForEach(service.windows) { reading in
                    HStack {
                        Circle().fill(style.meter(reading.remaining)).frame(width: 8, height: 8)
                        Text(reading.label)
                        Text(verbatim: board.percent(reading)).font(.title3.bold().monospacedDigit())
                            .foregroundStyle(style.numeral(reading.remaining))
                    }
                    .modifier(ReadingAccessibility(board: board, reading: reading, compact: true))
                    Spacer(minLength: 0)
                }
            }
            Divider()
        }
    }

    private var moreActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("interface.more").font(.title3.bold())
                Spacer()
                Button("interface.less", action: collapse)
                    .buttonStyle(.borderless)
            }
            if store.preferences.claudeMonitoringEnabled {
                ClaudeReadOnceActionView(store: store, compact: true)
            }
            Divider()
            Button { openDashboard(.display) } label: {
                Label("interface.display", systemImage: "slider.horizontal.3")
            }
            Divider()
            Button(action: quit) {
                HStack {
                    Label("command.quit", systemImage: "power")
                    Spacer()
                    Text(verbatim: "⌘Q").foregroundStyle(.secondary)
                }
            }
            .keyboardShortcut("q", modifiers: .command)
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
    }
}
