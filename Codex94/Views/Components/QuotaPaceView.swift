import Charts
import SwiftUI

/// A read-only history of reported percentages. The menu shows just the
/// projection, while the Dashboard also shows the observed line and endpoints.
struct QuotaPaceView: View {
    let trend: QuotaTrend
    let kind: QuotaWindowKind
    let now: Date
    let language: LanguagePreference
    let palette: Codex94Palette
    let compact: Bool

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

    var body: some View {
        if trend.isVisible(at: now) {
            let estimate = trend.estimate(at: now)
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
                        Text("pace.collecting").foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.caption.monospacedDigit())
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(Text("pace.help"))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("quota-trend-" + kind.rawValue)
            }
        }
    }
}
