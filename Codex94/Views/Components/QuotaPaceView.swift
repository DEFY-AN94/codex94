import Charts
import SwiftUI

struct MissingPaceReason: View {
    let window: QuotaWindowSnapshot
    let now: Date

    var body: some View {
        Group {
            if window.resetsAt == nil {
                Text("pace.noReset")
            } else if let reset = window.resetsAt, reset <= now {
                Text("pace.afterReset")
            }
        }
        .font(.caption).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct CodexReadFeedback: View {
    @ObservedObject var store: AppStore

    var body: some View {
        if store.connectionState == .connected,
           store.accountCheckPending || store.snapshot?.unsupportedWindowMinutes != nil {
            VStack(alignment: .leading, spacing: 4) {
                if store.accountCheckPending {
                    Text("pace.accountPending")
                        .accessibilityIdentifier("codex-account-pending")
                }
                if let minutes = store.snapshot?.unsupportedWindowMinutes {
                    Text(verbatim: StatusAccessibilityString.localized(
                        "quota.otherWindow %@", arguments: [String(minutes)],
                        language: store.preferences.language, bundle: .main
                    ))
                    .accessibilityIdentifier("codex-other-window")
                }
            }
            .font(.caption).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct PaceIntervalNote: View {
    let interval: RefreshInterval

    var body: some View {
        if interval == .thirtyMinutes || interval == .fifteenMinutes {
            Text(LocalizedStringKey(interval == .thirtyMinutes ? "pace.interval30" : "pace.interval15"))
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("pace-interval-hint")
        }
    }
}

/// Only presentation depends on the compact layout. Sample eligibility is shared.
struct QuotaPaceView: View {
    let trend: QuotaTrend
    let kind: QuotaWindowKind
    let now: Date
    let language: LanguagePreference
    let palette: Codex94Palette
    let compact: Bool
    var followingTrend: QuotaTrend? = nil

    private func localized(_ key: String, _ arguments: [CVarArg] = []) -> String {
        StatusAccessibilityString.localized(key, arguments: arguments, language: language, bundle: .main)
    }

    func rateText(_ estimate: QuotaTrend.Estimate) -> String {
        let rate = estimate.pointsPerHour.formatted(.number.locale(language.locale).precision(.fractionLength(0...1)))
        return localized("pace.hourly %@", [rate])
    }

    func outlook(_ estimate: QuotaTrend.Estimate) -> String {
        guard let exhaustion = estimate.exhaustion else { return localized("pace.throughReset") }
        if exhaustion.timeIntervalSince(now) < 60 { return localized("pace.underMinute") }
        let duration = QuotaLocalizedString.accessibilityResetCountdown(
            QuotaFormatting.resetCountdown(to: exhaustion, now: now), language: language
        )
        return localized("pace.beforeReset %@", [duration ?? "–"])
    }

    func explanation(for assessment: QuotaTrend.Assessment) -> String? {
        switch assessment {
        case let .collecting(count, minutes):
            // In a two-window popover, collapse identical sampling hints
            // into one line without suppressing either window's forecast.
            if compact, followingTrend?.assessment(at: now) == assessment { nil }
            else if count == 1 { localized(compact ? "pace.firstShort" : "pace.first") }
            else {
                localized(compact ? "pace.progressShort %@ %@" : "pace.progress %@ %@",
                          [String(count), String(minutes)])
            }
        case .noDecline: localized("pace.flat")
        case .oneDecline: localized("pace.oneDrop")
        case .smallDecline: localized("pace.smallDrop")
        case .stale: localized("pace.stale")
        case .waitingForResetReport: localized("pace.afterReset")
        case .waitingForUpdate: localized("pace.awaitingUpdate")
        case .empty: localized("pace.empty")
        case .clockMismatch: localized("pace.clock")
        case .ready: nil
        }
    }

    @ViewBuilder
    private func explanationLine(_ assessment: QuotaTrend.Assessment) -> some View {
        if let text = explanation(for: assessment) {
            Text(verbatim: text)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .help(Text("pace.requirements"))
                .accessibilityIdentifier("quota-pace-reason-" + kind.rawValue)
        }
    }

    var body: some View {
        let assessment = trend.assessment(at: now)
        if trend.isVisible(at: now) {
            let estimate = assessment.estimate
            let color = estimate?.exhaustion == nil ? palette.connectionAccent : palette.terminalAmber
            if compact {
                if let estimate {
                    HStack(spacing: 6) {
                        Image(systemName: estimate.exhaustion == nil ? "chart.xyaxis.line" : "exclamationmark.triangle")
                            .foregroundStyle(color).accessibilityHidden(true)
                        Text(verbatim: rateText(estimate) + " · " + outlook(estimate))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.caption.monospacedDigit())
                    .help(Text("pace.help"))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("quota-pace-compact-" + kind.rawValue)
                } else {
                    explanationLine(assessment)
                }
            } else if let first = trend.samples.first, let last = trend.samples.last {
                let start = QuotaFormatting.percent(precise: first.remaining, language: language)
                let end = QuotaFormatting.percent(precise: last.remaining, language: language)
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: localized("pace.history %@ %@ %@", [String(Int(trend.span / 60)), start, end]))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Chart(trend.samples) { sample in
                        LineMark(x: .value("Time", sample.date), y: .value("Remaining", sample.remaining))
                            .interpolationMethod(.linear)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .foregroundStyle(color)
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .chartYScale(domain: 0.0...100.0)
                    .frame(height: 36)
                    .accessibilityHidden(true)
                    if let estimate {
                        Text(verbatim: rateText(estimate))
                            .fontWeight(.medium)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            if estimate.exhaustion != nil {
                                Image(systemName: "exclamationmark.triangle")
                                    .foregroundStyle(color).accessibilityHidden(true)
                            }
                            Text(verbatim: outlook(estimate))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        explanationLine(assessment)
                    }
                }
                .font(.caption.monospacedDigit())
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(Text("pace.help"))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("quota-trend-" + kind.rawValue)
            }
        } else {
            explanationLine(assessment)
        }
    }
}
