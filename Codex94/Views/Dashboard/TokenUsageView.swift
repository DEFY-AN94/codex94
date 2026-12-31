import SwiftUI
import UniformTypeIdentifiers

struct TokenUsageView: View {
    @ObservedObject var store: TokenUsageStore
    @ObservedObject var preferences: PreferencesStore
    let language: LanguagePreference

    @State private var range: TokenUsageRange = .thirtyDays
    @State private var customRange: ClosedRange<Date>?
    @State private var isExporting = false
    @State private var exportDocument: TokenUsageCSVDocument?
    @State private var exportFilename = "Codex94-token-usage.csv"
    @State private var exportFailed = false
    @StateObject private var presentationCache = TokenUsagePresentationCache()

    var body: some View {
        let presentation = presentationCache.resolve(snapshot: store.snapshot, range: range, customRange: customRange)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                pageHeader

                if let issue = store.issue {
                    issueBanner(issue)
                }

                if let snapshot = store.snapshot {
                    snapshotContext(snapshot)
                    if preferences.interfaceTheme == .classic {
                        TokenUsageSummaryView(summary: snapshot.summary, language: language)
                    }

                    TokenUsageSurface {
                        VStack(alignment: .leading, spacing: 18) {
                            chartHeader(presentation)
                            if presentation.visibleDays.isEmpty {
                                emptyDailyData(snapshot)
                            } else {
                                TokenUsageChartView(
                                    presentation: presentation,
                                    language: language,
                                    style: preferences.tokenUsageChartStyle
                                )
                            }
                            TokenUsageRangeSummaryView(presentation: presentation, language: language)
                            TokenUsageCoverageView(presentation: presentation, language: language)
                            if !presentation.visibleDays.isEmpty {
                                TokenUsageImageExportControls(
                                    presentation: presentation, language: language,
                                    style: preferences.tokenUsageChartStyle,
                                    fetchedAt: snapshot.fetchedAt, isStale: store.issue != nil,
                                    isRefreshing: store.isRefreshing
                                )
                            }
                        }
                    }

                    if preferences.interfaceTheme != .classic {
                        TokenUsageSummaryView(summary: snapshot.summary, language: language)
                    }

                    if !presentation.visibleDays.isEmpty {
                        TokenUsageSurface {
                            VStack(alignment: .leading, spacing: 14) {
                                HStack {
                                    Text("usage.table.title").font(.headline)
                                    Spacer()
                                    Button {
                                        exportFailed = false
                                        exportDocument = TokenUsageCSVDocument(csv: presentation.csv)
                                        exportFilename = presentation.exportFilename
                                        isExporting = true
                                    } label: {
                                        Label("usage.export.button", systemImage: "square.and.arrow.up")
                                    }
                                    .controlSize(.small)
                                    .accessibilityIdentifier("token-usage-export")
                                    .fileExporter(
                                        isPresented: $isExporting,
                                        document: exportDocument,
                                        contentType: .commaSeparatedText,
                                        defaultFilename: exportFilename
                                    ) { result in
                                        exportFailed = TokenUsageExportCompletion(result) == .failed
                                    }
                                    .alert("usage.export.failed.title", isPresented: $exportFailed) {
                                        Button("usage.export.dismiss", role: .cancel) {}
                                    } message: {
                                        Text("usage.export.failed.detail")
                                    }
                                }
                                TokenUsageDailyTable(days: presentation.visibleDays, language: language)
                                Text("usage.export.scope")
                                    .font(.caption).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                } else if store.isRefreshing {
                    loadingState
                } else if store.issue == nil {
                    TokenUsageSurface {
                        Label("usage.state.notLoaded", systemImage: "chart.bar.xaxis")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 170)
                    }
                }
            }
            .frame(maxWidth: 1_080, alignment: .leading)
            .padding(28)
        }
        .environment(\.locale, language.locale)
        .environment(\.interfaceTheme, preferences.interfaceTheme)
        .accessibilityIdentifier("token-usage-page")
        .task { store.loadIfNeeded() }
    }

    private var pageHeader: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 7) {
                Text("usage.title")
                    .font(.system(size: 28, weight: .semibold))
                Text("usage.subtitle")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button { store.refresh() } label: {
                HStack(spacing: 6) {
                    if store.isRefreshing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                    Text("usage.refresh")
                }
            }
            .disabled(store.isRefreshing)
            .accessibilityIdentifier("token-usage-refresh")
        }
    }

    private func snapshotContext(_ snapshot: TokenUsageSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(verbatim: TokenUsageFormatting.localized(
                    "usage.updated %@", language: language,
                    arguments: [snapshot.fetchedAt.formatted(.dateTime
                        .year().month(.abbreviated).day().hour().minute().locale(language.locale))]
                ))
            } icon: {
                Image(systemName: store.issue == nil ? "checkmark.circle" : "clock")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("token-usage-freshness")
            if isPartial(snapshot) {
                Label("usage.state.partial", systemImage: "circle.lefthalf.filled")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("token-usage-partial")
            }
        }
    }

    private func chartHeader(_ presentation: TokenUsagePresentation) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 12) {
                Text("usage.chart.title").font(.headline)
                Spacer(minLength: 0)
                Picker("usage.range.label", selection: rangeSelection(presentation)) {
                    ForEach(TokenUsageRange.allCases) { range in
                        Text(LocalizedStringKey(range.titleKey)).tag(range)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 350)
                .disabled(presentation.allDays.isEmpty)
                .accessibilityIdentifier("token-usage-range")
            }
            if range == .custom, let customRange {
                TokenUsageRangeControls(selection: Binding(
                    get: { self.customRange ?? customRange }, set: { self.customRange = $0 }
                ))
            }
            HStack(spacing: 10) {
                Text("usage.chartStyle.label")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker("usage.chartStyle.label", selection: $preferences.tokenUsageChartStyle) {
                    ForEach(TokenUsageChartStyle.allCases) { style in
                        Text(LocalizedStringKey(style.titleKey)).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 210)
                .accessibilityIdentifier("token-usage-chart-style")
                Spacer(minLength: 0)
            }
            Text(LocalizedStringKey(range == .custom ? "usage.custom.sourceDates" : "usage.range.anchor"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func rangeSelection(_ presentation: TokenUsagePresentation) -> Binding<TokenUsageRange> {
        Binding(get: { range }, set: { newRange in
            if newRange == .custom, customRange == nil,
               let start = presentation.startDate, let end = presentation.endDate {
                customRange = start...end
            }
            range = newRange
        })
    }

    private func emptyDailyData(_ snapshot: TokenUsageSnapshot) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(preferences.interfaceTheme == .classic ? Color.blue.opacity(0.65) : Color.secondary)
            Text(LocalizedStringKey(snapshot.dailyUsageBuckets == nil ? "usage.empty.notProvided" :
                (snapshot.dailyUsageBuckets?.isEmpty == false ? "usage.empty.range" : "usage.empty.noRecords")))
                .font(.callout)
            Text("usage.empty.explanation")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 190)
        .accessibilityIdentifier("token-usage-empty-days")
    }

    private var loadingState: some View {
        TokenUsageSurface {
            VStack(spacing: 14) {
                ProgressView().controlSize(.regular)
                Text("usage.state.loading").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 230)
        }
        .accessibilityIdentifier("token-usage-loading")
    }

    private func issueBanner(_ issue: TokenUsageIssue) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(LocalizedStringKey(issueKey(issue)), systemImage: "exclamationmark.circle")
                .font(.callout)
                .accessibilityIdentifier("token-usage-error-" + issueID(issue))
            if store.snapshot != nil {
                Text("usage.state.cached").font(.caption).foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("token-usage-error")
    }

    private func issueKey(_ issue: TokenUsageIssue) -> String {
        "usage.error." + issueID(issue)
    }

    private func issueID(_ issue: TokenUsageIssue) -> String {
        switch issue {
        case .unsupported: "unsupported"
        case .notLoggedIn: "notLoggedIn"
        case .unavailable: "unavailable"
        case .invalidData: "invalidData"
        }
    }

    private func isPartial(_ snapshot: TokenUsageSnapshot) -> Bool {
        let summary = snapshot.summary
        return [summary.lifetimeTokens, summary.peakDailyTokens, summary.longestRunningTurnSec,
                summary.currentStreakDays, summary.longestStreakDays].contains(where: { $0 == nil })
            || snapshot.dailyUsageBuckets == nil
    }
}
