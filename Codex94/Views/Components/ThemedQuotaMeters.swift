import SwiftUI

struct ServiceMark: View {
    let provider: QuotaProviderID
    let style: InterfaceStyle
    let size: CGFloat

    var body: some View {
        let tiled = style.theme == .glacier || style.theme == .grove
        let claude = provider == .claude
        let color: Color = claude ? .orange : style.theme == .grove ? style.accent : .blue
        let whiteTile = style.theme == .grove && claude
        Image(systemName: claude && tiled ? "asterisk" : provider.systemImageName)
            .font(.system(size: size * (tiled ? 0.53 : 0.75), weight: tiled ? .bold : .medium))
            .foregroundStyle(tiled ? (whiteTile ? color : .white) :
                                (style.theme == .nightfall ? style.accent : claude ? .orange : style.ink))
            .frame(width: size, height: size)
            .background {
                if tiled {
                    let shape = RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    if whiteTile { shape.fill(.white).overlay(shape.strokeBorder(style.line)) }
                    else { shape.fill(color.gradient) }
                }
            }
            .accessibilityHidden(true)
    }
}

struct QuotaArc: View {
    let style: InterfaceStyle
    let value: Double
    let thickness: CGFloat
    var tint: Color? = nil

    var body: some View {
        ZStack {
            Circle().stroke(style.track, lineWidth: thickness)
            if value > 0 {
                Circle().trim(from: 0, to: value / 100)
                    .stroke(tint.map { AnyShapeStyle($0) } ?? style.fill(value),
                            style: StrokeStyle(lineWidth: thickness, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(thickness / 2)
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The five-hour track stays outside and the weekly track inside. With just
/// one reported window, give it the full diameter instead of inventing a zero.
struct OrbitMeter: View {
    let style: InterfaceStyle
    let service: QuotaBoard.Service
    let diameter: CGFloat

    var body: some View {
        let stroke = diameter * 0.08
        ZStack {
            ForEach(service.windows) { reading in
                let inner = service.windows.count > 1 && reading.window.kind == .weekly
                QuotaArc(style: style, value: reading.remaining, thickness: stroke)
                    .padding(inner ? diameter * 0.112 : 0)
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}

struct QuotaRail: View {
    let style: InterfaceStyle
    let value: Double
    let height: CGFloat
    var tint: Color? = nil

    var body: some View {
        GeometryReader { size in
            let shape = RoundedRectangle(cornerRadius: style.theme == .ledger ? 0 : height / 2)
            shape.fill(style.track)
            shape.fill(tint.map { AnyShapeStyle($0) } ?? style.fill(value))
                .frame(width: size.size.width * value / 100)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

struct ReadingAccessibility: ViewModifier {
    let board: QuotaBoard
    let reading: QuotaBoard.Reading
    let compact: Bool

    func body(content: Content) -> some View {
        let reset = board.reset(reading)
        let hideCountdown = compact && reading.id.provider == .claude && reading.window.kind == .fiveHour
        let label = Text(verbatim: reading.id.provider.displayName + ", ") + Text(reading.label)
            + Text(verbatim: ", ") + StatusAccessibilityText.remainingPercent(board.percent(reading))
            + Text(verbatim: ", " + (hideCountdown ? reset.absolute : reset.accessibilityLabel))
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(reading.cached ? Text("status.cached") + Text(verbatim: ", ") + label : label)
            .help(Text(verbatim: hideCountdown ? reset.absolute : reset.accessibilityLabel))
    }
}

/// Shared measurements for Grove, Glacier, Nightfall and the compact panel.
struct ReadingTile: View {
    let board: QuotaBoard
    let reading: QuotaBoard.Reading
    let compact: Bool
    var diameter: CGFloat = 150
    var roomy = false
    private var style: InterfaceStyle { board.style }
    private var night: Bool { style.theme == .nightfall }

    var body: some View {
        VStack(alignment: style.theme == .grove ? .center : .leading, spacing: compact ? 4 : roomy ? 13 : 10) {
            if night && !compact {
                HStack(spacing: 6) {
                    Image(systemName: reading.cached ? "clock" : reading.id.provider.systemImageName)
                        .foregroundStyle(style.accent)
                    (Text(verbatim: reading.id.provider.displayName + " · ") + Text(reading.label))
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
                .font(.system(size: 16, weight: .semibold))
            } else if !night {
                Text(reading.label)
                    .font(.system(size: compact ? 13 : roomy ? 20 : 17, weight: .semibold))
                    .foregroundStyle(style.theme == .grove ? style.ink : style.muted)
            }
            if reading.cached && night && !compact {
                Text("status.cached").font(.caption.bold()).foregroundStyle(style.muted)
            }
            if style.theme == .grove {
                ZStack {
                    QuotaArc(style: style, value: reading.remaining, thickness: diameter * 0.068)
                    VStack(spacing: 2) {
                        number(diameter * 0.22)
                        Text("floating.remaining").font(.system(size: compact ? 10 : 14)).foregroundStyle(style.muted)
                    }
                    .frame(width: diameter * 0.79)
                }
                .frame(width: diameter, height: diameter)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    // The compact Nightfall group already names the service.
                    // Keep both window labels with their numbers on one line.
                    if night && compact {
                        Text(reading.label).font(.headline).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    number(compact ? 25 : night ? 38 : roomy ? 48 : 42)
                    Text("floating.remaining").font(.system(size: compact ? 11 : 14))
                        .foregroundStyle(style.muted).lineLimit(1)
                }
                QuotaRail(style: style, value: reading.remaining, height: night ? 5 : roomy ? 17 : 14)
            }
            Text(verbatim: board.shortReset(reading, labelled: true))
                .font(.system(size: compact ? 12 : roomy ? 16 : 14, weight: .medium).monospacedDigit())
                .lineLimit(2).minimumScaleFactor(0.85).foregroundStyle(style.muted)
                .multilineTextAlignment(style.theme == .grove ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: style.theme == .grove ? .center : .leading)
        .modifier(ReadingAccessibility(board: board, reading: reading, compact: compact))
    }

    private func number(_ size: CGFloat) -> some View {
        Text(verbatim: board.percent(reading))
            .font(.system(size: size, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(style.numeral(reading.remaining))
            .lineLimit(1).minimumScaleFactor(0.64)
    }
}

/// The read-only reset count belongs to Codex, never to another service.
struct ThemedCredits: View {
    let service: QuotaBoard.Service
    var showProvider = false

    var body: some View {
        if service.id == .codex {
            HStack(spacing: 6) {
                Image(systemName: "arrow.counterclockwise").accessibilityHidden(true)
                if showProvider { Text(verbatim: "Codex") }
                Text("interface.credits")
                if service.cached && service.credits != nil { Text("status.cached") }
                Text(verbatim: service.credits.map(String.init) ?? "—")
                    .fontWeight(.bold).monospacedDigit().foregroundStyle(.primary)
            }
            .font(.callout)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("reset-credits")
            .help(service.cached ? Text("resetCredits.cachedDetail") : Text("resetCredits.detail"))
        }
    }
}

struct ReportStamp: View {
    let board: QuotaBoard
    let service: QuotaBoard.Service

    var body: some View {
        HStack(spacing: 4) {
            if service.cached { Text("status.cached").fontWeight(.semibold) }
            Image(systemName: "clock").accessibilityHidden(true)
            Text(verbatim: board.stamp(service)).monospacedDigit()
        }
        .font(.callout)
        .foregroundStyle(board.style.muted)
        .accessibilityElement(children: .combine)
        .help(Text(service.source) + Text(verbatim: " · " + service.reportedAt.formatted(
            Date.FormatStyle(date: .complete, time: .complete, locale: board.language.locale, timeZone: board.timeZone)
        )))
    }
}
