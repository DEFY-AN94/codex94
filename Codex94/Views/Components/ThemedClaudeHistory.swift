import SwiftUI

/// A separate, read-only projection. An expired observation has no countdown,
/// live status color, forecast, quota selection or notification eligibility.
struct ThemedClaudeHistory: View {
    let report: ClaudeQuotaHistoryPresentation
    let card: ClaudeQuotaCardContent
    let board: QuotaBoard
    let summary: Bool

    private var compact: Bool { card.compact }
    private var style: InterfaceStyle { board.style }
    private var tiled: Bool { style.theme == .grove || style.theme == .glacier }
    private var windows: [ClaudeQuotaWindow] {
        report.windows.sorted { $0.kind.sortOrder < $1.kind.sortOrder }
    }
    private var models: [ClaudeQuotaModelLimit] {
        report.modelLimits.filter { card.modelLimitVisibility.includes($0.limitID) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 12) {
            header
            HStack(spacing: 8) {
                Text("claude.history.currentUnknown").fontWeight(.semibold)
                    .accessibilityIdentifier("claude-history-current-unknown")
                Spacer(minLength: 0)
                Text(verbatim: age).foregroundStyle(style.muted)
                    .accessibilityIdentifier("claude-source-age")
            }
            .font(compact ? .caption : .callout)
            .fixedSize(horizontal: false, vertical: true)

            if !summary {
                history
                ForEach(models, id: \.limitID) { model in
                    let name = model.modelName + " · " + board.text("quota.weeklyShort")
                    row(name, used: model.usedPercentage, model: true)
                        .accessibilityIdentifier("claude-history-model-" + model.limitID)
                }
            }
            if let key = card.statusKey {
                Text(LocalizedStringKey(key)).font(.caption).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("claude-issue")
            }
            metadata
        }
        .foregroundStyle(style.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(summary ? 0 : compact ? (tiled ? 10 : 0) : 18)
        .padding(.horizontal, compact && !summary && style.theme == .ledger ? 4 : 0)
        .background {
            if !summary && (tiled || !compact) {
                let shape = RoundedRectangle(cornerRadius: style.theme == .ledger ? 5 : 16, style: .continuous)
                shape.fill(style.surface.opacity(style.theme == .glacier && !style.highContrast ? 0.86 : 1))
                    .overlay(shape.strokeBorder(style.line))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("claude-quota-history")
    }

    private var age: String {
        card.reportAgeText ?? ClaudeQuotaHistoryFormatting.relativeAge(
            since: report.reportedAt, now: board.now, language: board.language
        )
    }

    private var header: some View {
        HStack(spacing: 8) {
            ServiceMark(provider: .claude, style: style, size: compact ? 24 : 32)
            Text(verbatim: "Claude")
                .font(.system(size: compact ? 16 : 20, weight: .bold,
                              design: style.theme == .ledger ? .serif : .default))
            Label("claude.history.title", systemImage: "clock.arrow.circlepath")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(style.track, in: Capsule())
                .accessibilityIdentifier("claude-history-title")
            Spacer(minLength: 0)
            if let fable = card.popoverFable, !summary {
                Toggle("interface.fable", isOn: fable)
                    .toggleStyle(.switch).controlSize(.mini).fixedSize()
                    .help(Text("claude.popoverShowsFable.help"))
                    .accessibilityLabel(Text("claude.popoverShowsFable"))
                    .accessibilityIdentifier("claude-popover-shows-fable")
            }
            if !summary {
                Button(action: card.refresh) {
                    Image(systemName: "arrow.clockwise").frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .disabled(!card.isEnabled || card.isRefreshing || card.checkingLocalReports)
                .help(Text(LocalizedStringKey(card.refreshHelpKey)))
                .accessibilityLabel(Text(LocalizedStringKey(card.refreshTitleKey)))
                .accessibilityIdentifier("claude-refresh")
            }
        }
    }

    @ViewBuilder private var history: some View {
        Group {
            switch style.theme {
            case .grove, .nightfall:
                HStack(spacing: compact ? 14 : 24) {
                    ForEach(windows, id: \.kind) { window in
                        tile(window)
                    }
                }
            case .ledger, .glacier:
                rows
            case .orbit:
                HStack(spacing: 16) {
                    let diameter: CGFloat = compact ? 57 : 90
                    ZStack {
                        ForEach(windows, id: \.kind) { window in
                            let inner = windows.count > 1 && window.kind == .weekly
                            arc(window, diameter: inner ? diameter * 0.71 : diameter)
                        }
                        Image(systemName: "clock").foregroundStyle(style.muted)
                            .font(.system(size: diameter * 0.28))
                    }
                    .accessibilityHidden(true)
                    rows
                }
            case .classic:
                EmptyView()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("theme-history-" + style.theme.rawValue)
    }

    private func arc(_ window: ClaudeQuotaWindow, diameter: CGFloat) -> some View {
        QuotaArc(style: style, value: 100 - window.usedPercentage, thickness: diameter * 0.09,
                 tint: style.muted)
            .frame(width: diameter, height: diameter)
    }

    private func label(_ window: ClaudeQuotaWindow) -> String {
        board.text(window.kind == .fiveHour ? "interface.fiveHours" : "quota.weeklyShort")
    }

    private func tile(_ window: ClaudeQuotaWindow) -> some View {
        HStack(spacing: compact ? 10 : 16) {
            if style.theme == .grove { arc(window, diameter: compact ? 43 : 72) }
            VStack(alignment: .leading, spacing: compact ? 3 : 6) {
                Text(verbatim: label(window)).font(compact ? .caption.bold() : .headline)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    amount(window.usedPercentage)
                    Text("claude.history.remaining").font(.caption).foregroundStyle(style.muted)
                }
                if style.theme == .nightfall {
                    QuotaRail(style: style, value: 100 - window.usedPercentage,
                              height: compact ? 4 : 6, tint: style.muted)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(HistoryLabel(name: label(window), used: window.usedPercentage, language: board.language))
        .accessibilityIdentifier("claude-history-" + window.kind.rawValue)
    }

    private var rows: some View {
        VStack(spacing: compact ? 5 : 10) {
            ForEach(windows, id: \.kind) { window in
                if style.theme == .ledger, window.kind != windows.first?.kind { Divider() }
                row(label(window), used: window.usedPercentage, model: false)
                    .accessibilityIdentifier("claude-history-" + window.kind.rawValue)
            }
        }
    }

    private func row(_ name: String, used: Double, model: Bool) -> some View {
        HStack(spacing: compact ? (style.theme == .ledger ? 12 : 10) : 18) {
            Text(verbatim: name).lineLimit(1).truncationMode(.middle)
                .frame(width: model ? (compact ? 148 : 215) : (compact ? 70 : 100), alignment: .leading)
                .help(Text(verbatim: name))
            if style.theme == .ledger {
                amount(used).frame(width: compact ? 68 : 84, alignment: .leading)
            }
            if style.theme != .orbit || model {
                QuotaRail(style: style, value: 100 - used, height: compact ? 7 : 10, tint: style.muted)
            } else {
                Spacer(minLength: 0)
            }
            if style.theme != .ledger {
                amount(used).frame(width: compact ? 63 : 84, alignment: .trailing)
            }
            Text("claude.history.remaining").font(.caption).foregroundStyle(style.muted)
        }
        .font(compact ? .callout : .body)
        .modifier(HistoryLabel(name: name, used: used, language: board.language))
    }

    private func amount(_ used: Double) -> some View {
        Text(verbatim: QuotaFormatting.percent(precise: 100 - used, language: board.language))
            .font(.system(size: compact ? 15 : 20, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(style.muted)
            .lineLimit(1).fixedSize()
    }

    private var metadata: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(verbatim: ClaudeQuotaHistoryFormatting.sourceTime(
                source: report.source, reportedAt: report.reportedAt,
                language: board.language, timeZone: board.timeZone
            ))
            .foregroundStyle(style.muted).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("claude-source-time")
            HStack(spacing: 12) {
                Text(report.source.localizedKey).foregroundStyle(style.muted)
                Spacer(minLength: 0)
                if !summary {
                    Link("claude.officialUsage", destination: ProviderQuotaCardContent.officialClaudeUsageURL)
                        .foregroundStyle(style.accent)
                        .accessibilityIdentifier("claude-official-usage")
                }
                Button("claude.health.viewDetails", action: card.openSetup)
                    .buttonStyle(.borderless)
                    .foregroundStyle(style.accent)
                    .accessibilityIdentifier("claude-source-health-details")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .font(compact ? .caption : .callout)
    }

    private struct HistoryLabel: ViewModifier {
        let name: String
        let used: Double
        let language: LanguagePreference

        func body(content: Content) -> some View {
            let text = name + ", " + ClaudeQuotaHistoryFormatting.quotaText(usedPercentage: used, language: language)
            content.accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: text))
                .help(Text(verbatim: text))
        }
    }
}
