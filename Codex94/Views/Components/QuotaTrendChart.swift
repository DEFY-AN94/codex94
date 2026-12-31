import Charts
import SwiftUI

/// The hero chart magnifies *observed* changes. Percentage meters above it
/// always use the full 0...100 scale. Forecast eligibility stays in QuotaTrend.
struct QuotaTrendChart: View {
    let board: QuotaBoard
    let reading: QuotaBoard.Reading
    var compact = false
    var height: CGFloat = 186

    static func domain(_ trend: QuotaTrend) -> ClosedRange<Double> {
        let low = trend.samples.map(\.remaining).min() ?? 0
        let high = trend.samples.map(\.remaining).max() ?? 100
        let bottom = max(0, min(90, (low / 5).rounded(.down) * 5))
        return bottom...min(100, max(bottom + 10, (high / 5).rounded(.up) * 5))
    }

    /// Minute labels need at least a minute between adjacent ticks.
    static func timeMarks(endingAt end: Date, span: TimeInterval) -> [Date] {
        let intervals = span >= 180 ? 3 : span >= 120 ? 2 : 1
        return (0...intervals).map { index in
            end.addingTimeInterval(-span * Double(intervals - index) / Double(intervals))
        }
    }

    private var title: Text {
        Text(verbatim: reading.id.provider.displayName + " · ") + Text(reading.label)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 15) {
            HStack(spacing: 8) {
                Image(systemName: reading.id.provider.systemImageName).foregroundStyle(board.style.accent)
                title.font(.system(size: compact ? 13 : 21, weight: .semibold))
                if !compact { Text("interface.trend").foregroundStyle(board.style.muted) }
                Spacer(minLength: 4)
                if let trend = reading.trend, trend.isVisible(at: board.now) {
                    Text(verbatim: board.text("interface.minutes %@", [String(Int(trend.span / 60))]))
                        .font(compact ? .caption : .callout).foregroundStyle(board.style.muted)
                }
            }

            if reading.cached {
                Label("status.cached.help", systemImage: "clock").foregroundStyle(board.style.muted)
            } else if let trend = reading.trend {
                if trend.isVisible(at: board.now), let last = trend.samples.last {
                    chart(trend, last: last)
                }
                let pace = QuotaPaceView(trend: trend, kind: reading.window.kind, now: board.now,
                                         language: board.language, palette: board.legacyPalette, compact: true)
                if !compact, let estimate = trend.estimate(at: board.now) {
                    HStack(spacing: 10) {
                        Image(systemName: estimate.exhaustion == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(estimate.exhaustion == nil ? board.style.meter(100) : board.style.meter(30))
                            .accessibilityHidden(true)
                        Text(verbatim: pace.outlook(estimate)).fontWeight(.semibold)
                        Spacer()
                        Text(verbatim: pace.rateText(estimate)).foregroundStyle(board.style.muted)
                    }
                    .font(.system(size: 15).monospacedDigit())
                    .help(Text("pace.help"))
                    .accessibilityElement(children: .combine)
                } else {
                    pace
                }
            } else if let reset = reading.window.resetsAt, reset > board.now {
                Text("pace.awaitingUpdate").foregroundStyle(board.style.muted)
            } else {
                MissingPaceReason(window: reading.window, now: board.now)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("theme-trend-" + reading.id.provider.rawValue + "-" + reading.window.kind.rawValue)
    }

    private func chart(_ trend: QuotaTrend, last: QuotaTrend.Sample) -> some View {
        let range = Self.domain(trend)
        let color = board.style.accent
        let marks = Self.timeMarks(endingAt: last.date, span: trend.span)
        let fill = LinearGradient(colors: [color.opacity(0.35), color.opacity(0.015)],
                                  startPoint: .top, endPoint: .bottom)
        return Chart {
            ForEach(trend.samples) { point in
                AreaMark(x: .value("Time", point.date),
                         yStart: .value("Remaining", range.lowerBound), yEnd: .value("Remaining", point.remaining))
                    .interpolationMethod(.stepEnd)
                    .foregroundStyle(fill)
                    .accessibilityHidden(true)
                LineMark(x: .value("Time", point.date), y: .value("Remaining", point.remaining))
                    .interpolationMethod(.stepEnd)
                    .lineStyle(StrokeStyle(lineWidth: compact ? 1.8 : 2.8))
                    .foregroundStyle(color)
                    .accessibilityLabel(Text(point.date, style: .time))
                    .accessibilityValue(Text(verbatim: QuotaFormatting.percent(precise: point.remaining,
                                                                               language: board.language)))
            }
            PointMark(x: .value("Time", last.date), y: .value("Remaining", last.remaining))
                .symbolSize(compact ? 28 : 52)
                .foregroundStyle(color)
                .annotation(position: .trailing, spacing: 5, overflowResolution: .init(y: .fit(to: .plot))) {
                    Text(verbatim: board.percent(reading)).font(.caption.bold().monospacedDigit())
                        .foregroundStyle(board.style.canvas)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(color, in: RoundedRectangle(cornerRadius: 5))
                }
                .accessibilityHidden(true)
        }
        .chartYScale(domain: range)
        .chartXScale(range: .plotDimension(startPadding: 4, endPadding: 64))
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: compact ? 3 : 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.7, dash: [2, 4]))
                if let percentage = value.as(Double.self) {
                    AxisValueLabel { Text(verbatim: QuotaFormatting.percent(precise: percentage, language: board.language)) }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: marks) { _ in
                AxisTick()
                AxisValueLabel(format: .dateTime.hour().minute())
            }
        }
        .environment(\.timeZone, board.timeZone)
        .frame(height: compact ? 68 : height)
        .padding(.vertical, compact ? 3 : 6)
    }
}

extension QuotaBoard {
    var legacyPalette: Codex94Palette {
        .resolve(.system, scheme: style.dark ? .dark : .light, overrides: style.overrides)
    }
}
