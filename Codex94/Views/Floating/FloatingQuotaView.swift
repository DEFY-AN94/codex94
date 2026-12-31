import AppKit
import SwiftUI

struct FloatingQuotaView: View {
    @ObservedObject var store: AppStore
    @ObservedObject var state: FloatingWindowState
    let togglePin: () -> Void
    let toggleExpanded: () -> Void
    let hide: () -> Void
    let openDashboard: () -> Void
    let finishDrag: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if state.isVisible {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    content(now: context.date)
                }
            } else {
                // Removing the live content ends its timeline, spinner, and animations.
                Color.clear.frame(width: state.contentWidth, height: state.isExpanded
                    ? FloatingWindowSizing.expandedHeight : FloatingWindowSizing.collapsedHeight)
            }
        }
        .environment(\.interfaceTheme, store.preferences.interfaceTheme)
        .codex94Environment(store.preferences)
    }

    private func content(now: Date) -> some View {
        let provider = store.floatingProvider ?? .codex
        let bucket = store.floatingBucket
        let snapshot = store.providerSnapshot(for: provider)
        let name = bucket.flatMap { snapshot?.displayName(for: $0) } ?? provider.displayName
        return FloatingQuotaContent(
            bucketName: name, fiveHour: bucket?.window(.fiveHour), weekly: bucket?.window(.weekly),
            presentation: store.providerStatusPresentation(for: provider),
            resetCredits: provider == .codex ? snapshot?.resetCreditsAvailableCount : nil,
            hasFetchedLiveSnapshot: provider == .codex ? store.hasFetchedLiveSnapshot : snapshot != nil,
            language: store.preferences.language, theme: store.preferences.theme,
            accentOverrides: store.preferences.statusAccentOverrides,
            now: now, isPinned: store.preferences.floatingWindowPinned,
            isExpanded: state.isExpanded, width: state.contentWidth,
            reduceMotion: reduceMotion, reduceTransparency: reduceTransparency,
            provider: provider, availableProviders: store.preferences.enabledProviders,
            selectProvider: { store.preferences.floatingProvider = $0 },
            refresh: { store.refreshProvider(provider) }, togglePin: togglePin,
            toggleExpanded: toggleExpanded, hide: hide,
            openDashboard: openDashboard, finishDrag: finishDrag,
            historicalReport: store.providerHistoricalReport(for: provider)
        )
    }
}

/// Value-only content also supports synthetic rendering without starting AppStore.
struct FloatingQuotaContent: View {
    let bucketName: String
    let fiveHour: QuotaWindowSnapshot?
    let weekly: QuotaWindowSnapshot?
    let presentation: StatusPresentation
    let resetCredits: Int?
    let hasFetchedLiveSnapshot: Bool
    let language: LanguagePreference
    let theme: ThemePreference
    var accentOverrides = StatusAccentOverrides()
    let now: Date
    let isPinned: Bool
    let isExpanded: Bool
    var width: CGFloat? = nil
    var isActive = true
    var reduceMotion = false
    var reduceTransparency = false
    var provider: QuotaProviderID = .codex
    var availableProviders: [QuotaProviderID] = [.codex]
    var selectProvider: (QuotaProviderID) -> Void = { _ in }
    var refresh: () -> Void = {}
    var togglePin: () -> Void = {}
    var toggleExpanded: () -> Void = {}
    var hide: () -> Void = {}
    var openDashboard: () -> Void = {}
    var finishDrag: () -> Void = {}
    var historicalReport: ClaudeQuotaHistoryPresentation? = nil

    @Environment(\.interfaceTheme) private var interfaceTheme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                brand
                    .frame(width: isCompact ? 132 : 156, alignment: .leading)
                if let fiveHour {
                    separator
                    quotaColumn(.fiveHour, window: fiveHour)
                }
                if provider == .codex || weekly != nil || fiveHour == nil {
                    separator
                    quotaColumn(.weekly, window: weekly)
                }
                separator
                controls.padding(.leading, 10)
            }
            .padding(.horizontal, 14)
            .frame(height: FloatingWindowSizing.collapsedHeight)

            if isExpanded {
                VStack(spacing: 0) {
                    Divider().overlay(Color.primary.opacity(0.035))
                    expandedRow.frame(height: 41)
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(width: resolvedWidth)
        .background {
            if interfaceTheme != .classic {
                let style = InterfaceStyle(interfaceTheme, scheme: isDark ? .dark : .light)
                RoundedRectangle(cornerRadius: 22).fill(.regularMaterial)
                RoundedRectangle(cornerRadius: 22).fill(style.canvas.opacity(reduceTransparency ? 1 : 0.83))
            } else if reduceTransparency {
                RoundedRectangle(cornerRadius: 22).fill(isDark
                    ? Color(red: 0.11, green: 0.13, blue: 0.16)
                    : Color(red: 0.94, green: 0.95, blue: 0.97))
            } else {
                RoundedRectangle(cornerRadius: 22).fill(.regularMaterial)
                RoundedRectangle(cornerRadius: 22)
                    .fill(LinearGradient(
                        colors: [Color.blue.opacity(isDark ? 0.10 : 0.035), Color.black.opacity(isDark ? 0.18 : 0.015)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(LinearGradient(
                    colors: [Color.white.opacity(isDark ? 0.30 : 0.70), Color.primary.opacity(isDark ? 0.09 : 0.10)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .overlay {
            VStack(spacing: 0) {
                FloatingDragRegion(onDragEnded: finishDrag).frame(height: 7)
                Spacer(minLength: 0)
                FloatingDragRegion(onDragEnded: finishDrag).frame(height: 7)
            }
            .padding(.horizontal, 22)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .environment(\.locale, language.locale)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("floating-quota-content")
    }

    private var isDark: Bool { theme == .terminalDark || (theme == .system && colorScheme == .dark) }

    private var layout: FloatingQuotaLayout {
        provider == .claude && weekly == nil ? .weeklyOnly : FloatingQuotaLayout(fiveHour: fiveHour)
    }
    private var resolvedWidth: CGFloat { width ?? layout.preferredWidth }
    private var isCompact: Bool { layout.usesCompactMetrics(at: resolvedWidth) }

    var historyForDisplay: ClaudeQuotaHistoryPresentation? {
        guard provider == .claude, fiveHour == nil, weekly == nil else { return nil }
        return historicalReport
    }

    var historicalSummary: String? {
        historyForDisplay.map { ClaudeQuotaHistoryFormatting.compactSummary($0, language: language) }
    }

    var historicalDetail: String? {
        historyForDisplay.map { ClaudeQuotaHistoryFormatting.summary($0, now: now, language: language) }
    }

    private var palette: Codex94Palette {
        .resolve(theme, scheme: colorScheme, overrides: accentOverrides)
    }

    private var brand: some View {
        HStack(spacing: 10) {
            Group {
                if provider == .codex { Text(verbatim: ">_") }
                else { Image(systemName: provider.systemImageName) }
            }
                .font(.system(size: 22, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.terminalGreen)
                .frame(width: 38, height: 40)
                .background(Color.black.opacity(isDark ? 0.27 : 0.075), in: RoundedRectangle(cornerRadius: 11))
                .overlay {
                    RoundedRectangle(cornerRadius: 11).strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
                }
                .overlay {
                    FloatingDragRegion(accessibilityID: "floating-drag-area", onDragEnded: finishDrag)
                }

            VStack(alignment: .leading, spacing: 3) {
                if availableProviders.count > 1 {
                    Menu {
                        ForEach(availableProviders) { option in
                            Button(option.displayName) { selectProvider(option) }
                        }
                    } label: {
                        Text(verbatim: provider.displayName).font(.system(size: 15, weight: .semibold))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .accessibilityIdentifier("floating-provider-picker")
                } else {
                    Text(verbatim: provider == .codex ? "Codex94" : provider.displayName)
                        .font(.system(size: 15, weight: .semibold))
                        .overlay { FloatingDragRegion(onDragEnded: finishDrag) }
                }
                if bucketName != provider.displayName {
                    Text(verbatim: QuotaFormatting.shortBucketName(bucketName, limit: 18))
                        .font(.system(size: 8))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .help(Text(verbatim: bucketName))
                        .overlay { FloatingDragRegion(onDragEnded: finishDrag) }
                }
                FloatingRefreshButton(
                    presentation: presentation, language: language, now: now,
                    isActive: isActive, reduceMotion: reduceMotion, refresh: refresh,
                    historicalReport: historyForDisplay
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 10)
        }
    }

    private var separator: some View {
        Rectangle().fill(Color.primary.opacity(0.12)).frame(width: 1, height: 54)
    }

    private func quotaColumn(_ kind: QuotaWindowKind, window: QuotaWindowSnapshot?) -> some View {
        let reset = QuotaResetPresentation(resetsAt: window?.resetsAt, now: now, language: language)
        return FloatingQuotaColumn(
            kind: kind, window: window, reset: reset, color: quotaColor(kind: kind, window: window),
            compact: isCompact, isActive: isActive, reduceMotion: reduceMotion
        )
        .padding(.horizontal, isCompact ? 10 : 18)
        .frame(maxWidth: .infinity)
        .overlay { FloatingDragRegion(onDragEnded: finishDrag) }
    }

    private func quotaColor(kind: QuotaWindowKind, window: QuotaWindowSnapshot?) -> Color {
        let level = QuotaLevel(preciseRemainingPercent: window?.preciseRemainingPercent)
        if level == .healthy, kind == .weekly, accentOverrides[.healthy] == nil {
            return palette.connectionAccent
        }
        return palette.quotaColor(for: level)
    }

    private var controls: some View {
        HStack(spacing: 2) {
            FloatingControlButton(
                symbol: isPinned ? "pin.fill" : "pin", label: isPinned ? "floating.unpin" : "floating.pin",
                identifier: "floating-pin", isActive: isActive, reduceMotion: reduceMotion,
                tint: isPinned ? palette.connectionAccent : .secondary, action: togglePin
            )
            FloatingControlButton(
                symbol: isExpanded ? "chevron.up" : "chevron.down",
                label: isExpanded ? "floating.collapse" : "floating.expand",
                identifier: "floating-expand", isActive: isActive, reduceMotion: reduceMotion, action: toggleExpanded
            )
            FloatingControlButton(
                symbol: "eye.slash", label: "floating.hide", identifier: "floating-hide",
                isActive: isActive, reduceMotion: reduceMotion, action: hide
            )
        }
    }

    private var expandedRow: some View {
        HStack(spacing: 12) {
            HStack(spacing: 7) {
                if provider == .codex {
                Text("floating.resetCredits")
                if let resetCredits {
                    Text(verbatim: String(resetCredits))
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                    if presentation.usesCachedData {
                        Text("status.cached").foregroundStyle(.secondary)
                    }
                } else {
                    Text(hasFetchedLiveSnapshot ? LocalizedStringKey("resetCredits.unavailable") : "resetCredits.notFetched")
                        .foregroundStyle(.secondary)
                }
                } else if let history = historyForDisplay {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: ClaudeQuotaHistoryFormatting.compactSummary(history, language: language))
                            .font(.system(size: 10))
                        Text(verbatim: ClaudeQuotaHistoryFormatting.reportTime(history, now: now, language: language))
                            .font(.system(size: 8)).foregroundStyle(.secondary)
                    }
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help(Text(verbatim: historicalDetail ?? ""))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: historicalDetail ?? ""))
                    .accessibilityIdentifier("floating-claude-history")
                } else {
                    Label("Claude Code", systemImage: provider.systemImageName)
                    if presentation.usesCachedData { Text("status.cached").foregroundStyle(.secondary) }
                }
            }
            .font(.system(size: 11))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(provider == .codex ? "floating-reset-credits" : "floating-claude-source")
            .overlay { FloatingDragRegion(onDragEnded: finishDrag) }
            Spacer(minLength: 4)
            Button(action: openDashboard) {
                HStack(spacing: 6) {
                    Text("floating.openDashboard")
                    Image(systemName: "arrow.right")
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.connectionAccent)
                .padding(.vertical, 7)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("floating-open-dashboard")
        }
        .padding(.horizontal, 18)
    }
}

private struct FloatingQuotaColumn: View {
    let kind: QuotaWindowKind
    let window: QuotaWindowSnapshot?
    let reset: QuotaResetPresentation
    let color: Color
    let compact: Bool
    let isActive: Bool
    let reduceMotion: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(kind == .fiveHour ? LocalizedStringKey("floating.fiveHour") : "floating.weekly")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: QuotaFormatting.percent(precise: window?.preciseRemainingPercent))
                    .font(.system(size: compact ? 22 : 25, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .contentTransition(reduceMotion ? .identity : .numericText())
                if !compact {
                    Text("floating.remaining").font(.system(size: 9)).foregroundStyle(.secondary)
                }
            }
            FloatingProgressBar(remaining: window?.preciseRemainingPercent, color: color,
                                isActive: isActive, reduceMotion: reduceMotion)
                .frame(height: 6)
            (window?.resetsAt == nil
                ? Text("floating.resetUnknown")
                : Text("floating.resets \(reset.countdown)"))
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .animation(isActive && !reduceMotion ? .easeInOut(duration: 0.3) : nil, value: window?.preciseRemainingPercent)
        .help(Text(verbatim: reset.absolute))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            StatusAccessibilityText.quotaWindow(kind)
                + Text(verbatim: ", ")
                + StatusAccessibilityText.remainingPercent(QuotaFormatting.percent(precise: window?.preciseRemainingPercent))
                + Text(verbatim: ", " + reset.accessibilityLabel)
        )
        .accessibilityIdentifier("floating-quota-" + kind.rawValue)
    }
}

private struct FloatingProgressBar: View {
    let remaining: Double?
    let color: Color
    let isActive: Bool
    let reduceMotion: Bool

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.13))
                if let remaining {
                    Capsule()
                        .fill(LinearGradient(colors: [color.opacity(0.82), color], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geometry.size.width * CGFloat(min(100, max(0, remaining))) / 100)
                }
            }
        }
        .animation(isActive && !reduceMotion ? .easeInOut(duration: 0.3) : nil, value: remaining)
        .accessibilityHidden(true)
    }
}

private struct FloatingRefreshButton: View {
    let presentation: StatusPresentation
    let language: LanguagePreference
    let now: Date
    let isActive: Bool
    let reduceMotion: Bool
    let refresh: () -> Void
    var historicalReport: ClaudeQuotaHistoryPresentation? = nil
    @State private var hovering = false
    @FocusState private var focused: Bool
    @AccessibilityFocusState private var accessibilityFocused: Bool

    var body: some View {
        let label = FloatingRefreshText(presentation: presentation, language: language, now: now,
                                        historicalReport: historicalReport)
        Button(action: refresh) {
            HStack(spacing: 4) {
                Group {
                    if presentation.connectionBadge == .refreshing, isActive, !reduceMotion {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.clockwise").font(.system(size: 9, weight: .medium))
                    }
                }
                .frame(width: 11, height: 11)
                .opacity(highlighted || presentation.connectionBadge == .refreshing ? 1 : 0)
                .accessibilityHidden(true)
                Text(verbatim: label.title)
                    .font(.system(size: 9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityIdentifier("floating-refresh-status")
            }
            .foregroundStyle(presentation.usesCachedData || presentation.connectionBadge == .unavailable
                ? Color.orange : Color.secondary)
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(highlighted ? 0.065 : 0), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(presentation.connectionBadge == .refreshing)
        .onHover { hovering = $0 }
        .focused($focused)
        .accessibilityFocused($accessibilityFocused)
        .animation(isActive && !reduceMotion ? .easeInOut(duration: 0.15) : nil, value: highlighted)
        .help(Text(verbatim: label.detail))
        .accessibilityLabel(Text("floating.refresh"))
        .accessibilityValue(Text(verbatim: label.title + ", " + label.detail))
        .accessibilityIdentifier("floating-refresh")
    }

    private var highlighted: Bool { hovering || focused || accessibilityFocused }
}

struct FloatingRefreshText: Equatable {
    let title: String
    let detail: String

    init(presentation: StatusPresentation, language: LanguagePreference, now: Date,
         historicalReport: ClaudeQuotaHistoryPresentation? = nil) {
        func localized(_ key: String, arguments: [String] = []) -> String {
            StatusAccessibilityString.localized(key, arguments: arguments.map { $0 as CVarArg },
                                                language: language, bundle: .main)
        }
        if presentation.connectionBadge != .refreshing, let historicalReport {
            title = localized("floating.history")
            detail = ClaudeQuotaHistoryFormatting.summary(historicalReport, now: now, language: language)
            return
        }
        detail = StatusAccessibilityString.statusContext(presentation, now: now, language: language, bundle: .main)
        if presentation.connectionBadge == .refreshing {
            title = localized("floating.refreshing")
        } else if let lastSuccess = presentation.lastSuccess {
            let age: String
            switch QuotaFormatting.relativeAge(since: lastSuccess, now: now) {
            case .justNow: age = localized("floating.age.justNow")
            case let .minutes(value): age = localized("floating.age.minutes %@", arguments: [String(value)])
            case let .hours(value): age = localized("floating.age.hours %@", arguments: [String(value)])
            case let .days(value): age = localized("floating.age.days %@", arguments: [String(value)])
            }
            if presentation.usesCachedData {
                title = localized(presentation.issue == .unknown ? "floating.cachedAge %@" : "floating.failedAge %@",
                                  arguments: [age])
            } else {
                title = localized("floating.updatedAge %@", arguments: [age])
            }
        } else {
            title = localized(presentation.connectionBadge == .unavailable ? "floating.failed" : "floating.noData")
        }
    }
}

private struct FloatingControlButton: View {
    let symbol: String
    let label: LocalizedStringKey
    let identifier: String
    let isActive: Bool
    let reduceMotion: Bool
    var tint: Color = .secondary
    let action: () -> Void
    @State private var hovering = false
    @FocusState private var focused: Bool
    @AccessibilityFocusState private var accessibilityFocused: Bool

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 24, height: 30)
                .background(Color.primary.opacity(highlighted ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .focused($focused)
        .accessibilityFocused($accessibilityFocused)
        .animation(isActive && !reduceMotion ? .easeInOut(duration: 0.15) : nil, value: highlighted)
        .help(Text(label))
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(identifier)
    }

    private var highlighted: Bool { hovering || focused || accessibilityFocused }
}

/// Only passive regions receive this view; controls never sit beneath a drag overlay.
private struct FloatingDragRegion: NSViewRepresentable {
    var accessibilityID: String? = nil
    let onDragEnded: () -> Void

    func makeNSView(context: Context) -> DragView {
        let view = DragView()
        view.setAccessibilityElement(accessibilityID != nil)
        if let accessibilityID {
            view.setAccessibilityIdentifier(accessibilityID)
            view.setAccessibilityRole(.group)
            view.setAccessibilityLabel("Codex94")
        }
        return view
    }

    func updateNSView(_ view: DragView, context: Context) { view.onDragEnded = onDragEnded }

    final class DragView: NSView {
        var onDragEnded: () -> Void = {}
        override var needsPanelToBecomeKey: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
            onDragEnded()
        }
    }
}
