import Charts
import SwiftUI

struct TokenUsageChartView: View {
    let presentation: TokenUsagePresentation
    let language: LanguagePreference
    let style: TokenUsageChartStyle
    let isInteractive: Bool

    @Environment(\.interfaceTheme) private var interfaceTheme
    @Environment(\.colorScheme) private var scheme
    private var colors: InterfaceStyle { InterfaceStyle(interfaceTheme, scheme: scheme) }

    @State private var hoveredDate: Date?
    @State private var pinnedDate: Date?

    init(
        presentation: TokenUsagePresentation,
        language: LanguagePreference,
        style: TokenUsageChartStyle = .bar,
        initialSelectedDate: Date? = nil,
        isInteractive: Bool = true
    ) {
        self.presentation = presentation
        self.language = language
        self.style = style
        self.isInteractive = isInteractive
        _pinnedDate = State(initialValue: initialSelectedDate.map {
            TokenUsagePresentation.calendar.startOfDay(for: $0)
        })
    }

    var body: some View {
        let dateLabel = TokenUsageFormatting.localized("usage.table.date", language: language)
        let tokenLabel = TokenUsageFormatting.localized("usage.table.tokens", language: language)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("usage.chart.reportedTotal")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(verbatim: TokenUsageFormatting.number(presentation.reportedTotal, language: language))
                        .font(.system(size: 27, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .accessibilityIdentifier("token-usage-range-total")
                }
                Spacer(minLength: 8)
                Text("usage.tokens.unit")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if isInteractive { selectionDetails }

            if let domain = presentation.plotDomain {
                Chart {
                    if style == .bar {
                        ForEach(presentation.visibleDays) { day in
                            RectangleMark(
                                xStart: .value(dateLabel, day.barStartDate),
                                xEnd: .value(dateLabel, day.barEndDate),
                                yStart: .value(tokenLabel, 0),
                                yEnd: .value(tokenLabel, day.tokens)
                            )
                            .foregroundStyle(chartGradient)
                            .cornerRadius(3)
                            .opacity(activeDate == nil || isActive(day.date) ? 1 : 0.40)
                            .accessibilityLabel(Text(verbatim: TokenUsageFormatting.date(day.date, language: language)))
                            .accessibilityValue(Text(verbatim: TokenUsageFormatting.number(day.tokens, language: language)))

                            if day.tokens == 0 {
                                PointMark(x: .value(dateLabel, day.plotDate), y: .value(tokenLabel, 0))
                                    .symbolSize(16)
                                    .foregroundStyle(colors.chartInk.opacity(0.7))
                                    .accessibilityHidden(true)
                            }
                        }
                    } else {
                        ForEach(presentation.lineSegments) { segment in
                            ForEach(segment.days) { day in
                                LineMark(
                                    x: .value(dateLabel, day.plotDate),
                                    y: .value(tokenLabel, day.tokens),
                                    series: .value(dateLabel, segment.id)
                                )
                                .interpolationMethod(.linear)
                                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                                .foregroundStyle(chartGradient)
                                .accessibilityHidden(true)
                            }
                        }
                        ForEach(presentation.visibleDays) { day in
                            PointMark(x: .value(dateLabel, day.plotDate), y: .value(tokenLabel, day.tokens))
                                .symbolSize(isActive(day.date) ? 56 : 22)
                                .foregroundStyle(colors.chartHighlight)
                                .opacity(activeDate == nil || isActive(day.date) ? 1 : 0.55)
                                .accessibilityLabel(Text(verbatim: TokenUsageFormatting.date(day.date, language: language)))
                                .accessibilityValue(Text(verbatim: TokenUsageFormatting.number(day.tokens, language: language)))
                        }
                    }
                    if let activeDate {
                        RuleMark(x: .value(dateLabel, TokenUsagePresentation.plotDate(for: activeDate)))
                            .foregroundStyle(colors.chartInk.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .accessibilityHidden(true)
                    }
                }
                .chartXScale(domain: domain)
                .chartYScale(domain: 0...presentation.maximumY)
                .chartXAxis {
                    AxisMarks(values: presentation.axisPlotDates(
                        maximumCount: presentation.range == .sevenDays ? 7 : 6
                    )) { value in
                        AxisTick(centered: false, length: 4).foregroundStyle(Color.secondary.opacity(0.2))
                        AxisValueLabel(centered: false, anchor: .top) {
                            if let date = value.as(Date.self) {
                                Text(verbatim: TokenUsageFormatting.date(date, language: language, includeYear: false))
                                    .font(.system(size: 10))
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine().foregroundStyle(Color.primary.opacity(0.07))
                        AxisValueLabel {
                            if let number = value.as(Double.self) {
                                Text(verbatim: TokenUsageFormatting.compactNumber(number, language: language))
                                    .font(.system(size: 10))
                            }
                        }
                    }
                }
                .chartOverlay { proxy in
                    if isInteractive {
                        GeometryReader { geometry in
                            Rectangle()
                                .fill(.clear)
                                .contentShape(Rectangle())
                                .onContinuousHover { phase in
                                    switch phase {
                                    case let .active(location):
                                        hoveredDate = date(at: location, proxy: proxy, geometry: geometry)
                                    case .ended:
                                        hoveredDate = nil
                                    }
                                }
                                .gesture(SpatialTapGesture().onEnded { event in
                                    pinnedDate = date(at: event.location, proxy: proxy, geometry: geometry)
                                })
                        }
                    }
                }
                .environment(\.calendar, TokenUsagePresentation.calendar)
                .environment(\.timeZone, TokenUsagePresentation.calendar.timeZone)
                .frame(height: 245)
                .accessibilityIdentifier("token-usage-chart")
                .accessibilityLabel(Text("usage.chart.title"))
                .accessibilityValue(Text(LocalizedStringKey(style.titleKey)))
            }

            Text(LocalizedStringKey(style == .bar ? "usage.chart.missingNote" : "usage.chart.lineMissingNote"))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: presentation.range) { _, _ in
            hoveredDate = nil
            pinnedDate = nil
        }
        .onChange(of: presentation.customRange) { _, _ in
            hoveredDate = nil
            pinnedDate = nil
        }
    }

    private var activeDate: Date? {
        guard isInteractive, let date = hoveredDate ?? pinnedDate,
              let start = presentation.startDate, let end = presentation.endDate,
              date >= start, date <= end else { return nil }
        return date
    }

    private var chartGradient: LinearGradient {
        LinearGradient(colors: [colors.chartHighlight, colors.chartInk], startPoint: .top, endPoint: .bottom)
    }

    private var selectionDetails: some View {
        HStack(spacing: 8) {
            if let activeDate {
                Text(verbatim: TokenUsageFormatting.date(activeDate, language: language))
                    .foregroundStyle(.secondary)
                if let day = presentation.day(on: activeDate) {
                    Text(verbatim: TokenUsageFormatting.number(day.tokens, language: language))
                        .fontWeight(.semibold)
                        .monospacedDigit()
                    Text("usage.tokens.unit").foregroundStyle(.secondary)
                } else {
                    Text("usage.chart.noRecord").foregroundStyle(.secondary)
                }
            } else {
                Image(systemName: "cursorarrow.rays").foregroundStyle(colors.chartInk)
                    .accessibilityHidden(true)
                Text("usage.chart.inspect").foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if pinnedDate != nil {
                Button {
                    hoveredDate = nil
                    pinnedDate = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("usage.chart.clearSelection")
                .accessibilityLabel(Text("usage.chart.clearSelection"))
            }
        }
        .font(.system(size: 11))
        .frame(minHeight: 19)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("token-usage-chart-selection")
    }

    private func isActive(_ date: Date) -> Bool {
        // Both values are already normalized source-day midnights.
        activeDate == date
    }

    private func date(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) -> Date? {
        guard let anchor = proxy.plotFrame else { return nil }
        let frame = geometry[anchor]
        guard frame.contains(location),
              let date = proxy.value(atX: location.x - frame.minX, as: Date.self) else { return nil }
        let day = TokenUsagePresentation.calendar.startOfDay(for: date)
        guard let start = presentation.startDate, let end = presentation.endDate,
              day >= start, day <= end else { return nil }
        return day
    }
}
