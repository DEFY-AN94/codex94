import SwiftUI

/// A shared board keeps provider order, attribution, precision and dates intact.
/// The focus and disclosure states belong only to this presentation.
struct QuotaBoardLayout: View {
    let board: QuotaBoard
    let width: CGFloat
    let refresh: (QuotaProviderID) -> Void
    let canRefresh: (QuotaProviderID) -> Bool
    let regularClaudeCLI: Bool

    @State private var focused: QuotaBoard.Reading.ID?
    @State private var selectedService: QuotaProviderID = .codex
    @State private var collapsed: Set<QuotaProviderID> = []

    private var style: InterfaceStyle { board.style }
    private var activeService: QuotaBoard.Service? {
        board.service(selectedService) ?? board.services.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: width < 700 ? 18 : 28) {
            heading
            switch style.theme {
            case .grove: grove
            case .glacier: glacier
            case .nightfall: nightfall
            case .ledger: ledger
            case .orbit: orbit
            case .classic: EmptyView()
            }
        }
        .foregroundStyle(style.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quota-board-" + style.theme.rawValue)
    }

    private var heading: some View {
        HStack(spacing: 16) {
            Text("dashboard.overview")
                .font(.system(size: style.theme == .ledger ? 36 : width >= 900 ? 34 : 30, weight: .bold,
                              design: style.theme == .ledger ? .serif : .default))
            Spacer(minLength: 0)
            if style.theme == .ledger {
                Label(board.headingDate(), systemImage: "calendar")
                    .font(.headline)
            } else if style.theme == .orbit, let activeService {
                if board.services.count > 1 {
                    Picker("interface.provider", selection: Binding(
                        get: { activeService.id }, set: { selectedService = $0 }
                    )) {
                        ForEach(board.services) { service in
                            Text(verbatim: service.id.displayName).tag(service.id)
                        }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 270)
                    .accessibilityIdentifier("orbit-provider")
                    Spacer(minLength: 0)
                }
                ReportStamp(board: board, service: activeService)
            } else if let first = board.services.first, first.reportedAt <= board.now,
                      board.services.allSatisfy({ !$0.cached && $0.reportedAt == first.reportedAt }),
                      let freshness = StatusVisibleText.freshness(.updated(first.reportedAt), now: board.now) {
                HStack(spacing: 6) {
                    Image(systemName: "clock").accessibilityHidden(true)
                    freshness
                }
                .font(.callout).foregroundStyle(style.muted)
            }
        }
    }

    private func header(_ service: QuotaBoard.Service) -> some View {
        HStack(spacing: 10) {
            ServiceMark(provider: service.id, style: style, size: style.theme == .ledger ? 27 : width >= 900 ? 44 : 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: service.name)
                    .font(.system(size: width >= 900 ? 24 : 22, weight: .bold))
                    .lineLimit(1).help(Text(verbatim: service.name))
                if style.theme == .grove {
                    Text(service.source).font(.callout).foregroundStyle(style.muted)
                }
            }
            Spacer(minLength: 6)
            if style.theme == .glacier || style.theme == .ledger {
                if style.theme == .ledger && service.id == .codex {
                    ThemedCredits(service: service)
                } else {
                    ReportStamp(board: board, service: service)
                }
            }
            Button { refresh(service.id) } label: {
                Image(systemName: "arrow.clockwise").frame(width: 20, height: 20)
            }
            .buttonStyle(.borderless)
            .disabled(!canRefresh(service.id))
            .accessibilityLabel(Text("command.refresh") + Text(verbatim: " " + service.id.displayName))
            .help(Text(service.id == .codex ? "providers.refreshCodex" :
                regularClaudeCLI ? "claude.cliUsage.regularRefresh.help" : "claude.passive.reread.help"))
        }
    }

    private var grove: some View {
        let horizontal = width >= 600 && board.services.count > 1
        let layout = horizontal ? AnyLayout(HStackLayout(alignment: .top, spacing: 18))
                                : AnyLayout(VStackLayout(spacing: 16))
        let cardWidth = horizontal ? (width - 18) / 2 : width
        let diameter = min(218, max(88, (cardWidth - 100) / 2))
        return layout {
            ForEach(board.services) { service in
                VStack(alignment: .leading, spacing: width >= 900 ? 32 : 26) {
                    header(service)
                    ReadingPair(board: board, service: service, diameter: diameter, roomy: width >= 900)
                    Divider()
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            ThemedCredits(service: service)
                            Spacer(minLength: 8)
                            ReportStamp(board: board, service: service)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            ThemedCredits(service: service)
                            ReportStamp(board: board, service: service)
                        }
                    }
                }
                .padding(width >= 900 ? 23 : 20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(style.surface, in: RoundedRectangle(cornerRadius: 19))
                .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(style.line) }
            }
        }
    }

    private var glacier: some View {
        VStack(alignment: .leading, spacing: width >= 900 ? 30 : 24) {
            ForEach(board.services) { service in
                if service.id != board.services.first?.id { Divider() }
                VStack(alignment: .leading, spacing: 16) {
                    header(service)
                    ReadingPair(board: board, service: service, roomy: width >= 900)
                }
            }
        }
    }

    private var nightfall: some View {
        let columns = width >= 822 ? board.readings.count : min(2, board.readings.count)
        return VStack(alignment: .leading, spacing: width < 700 ? 15 : 24) {
            if columns > 0 {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 15), count: columns),
                          alignment: .leading, spacing: 14) {
                    ForEach(board.readings) { reading in
                        NightfallButton(board: board, reading: reading, compact: false, selection: $focused)
                    }
                }
            }
            if let reading = board.focused(focused) {
                QuotaTrendChart(board: board, reading: reading, height: width < 700 ? 115 : 230)
            }
            HStack {
                ForEach(board.services) { service in
                    VStack(alignment: .leading) {
                        Text(verbatim: service.name).fontWeight(.semibold).lineLimit(1).help(Text(verbatim: service.name))
                        ReportStamp(board: board, service: service)
                    }
                    Spacer(minLength: 6)
                }
                if let codex = board.service(.codex) { ThemedCredits(service: codex) }
            }
        }
    }

    private var ledger: some View {
        VStack(alignment: .leading, spacing: 10) {
            LedgerRows(board: board, service: nil, compact: false, width: width)
            Rectangle().fill(style.ink).frame(height: 1.25)
            ForEach(board.services) { service in
                HStack(spacing: 8) {
                    Button {
                        if !collapsed.insert(service.id).inserted { collapsed.remove(service.id) }
                    } label: {
                        Image(systemName: collapsed.contains(service.id) ? "chevron.right" : "chevron.down")
                            .frame(width: 19, height: 24)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: service.name))
                    .accessibilityValue(Text(collapsed.contains(service.id) ? "interface.details" : "interface.less"))
                    header(service)
                }
                .padding(.top, 5)
                if !collapsed.contains(service.id) {
                    LedgerRows(board: board, service: service, compact: false, width: width)
                }
            }
        }
    }

    @ViewBuilder private var orbit: some View {
        if let service = activeService {
            if service.name != service.id.displayName || board.services.count == 1 {
                Text(verbatim: service.name).font(.headline).fixedSize(horizontal: false, vertical: true)
            }
            OrbitReadings(board: board, service: service, diameter: min(432, max(175, width * 0.43)),
                          compact: false)
                .padding(.vertical, 8)
            ForEach(board.services.filter { $0.id != service.id }) { other in
                Button { selectedService = other.id } label: {
                    HStack(spacing: 12) {
                        ServiceMark(provider: other.id, style: style, size: 26)
                        Text(verbatim: other.name).font(.title3.bold()).lineLimit(1)
                            .help(Text(verbatim: other.name))
                        if other.cached {
                            Image(systemName: "clock").accessibilityLabel(Text("status.cached"))
                                .help(Text("status.cached.help"))
                        }
                        ForEach(other.windows) { reading in
                            Spacer(minLength: 0)
                            Text(reading.label).foregroundStyle(style.muted)
                            Text(verbatim: board.percent(reading)).font(.title3.bold().monospacedDigit())
                                .foregroundStyle(style.numeral(reading.remaining))
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                    }
                    .padding(16)
                    .background(style.surface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(style.line) }
                }
                .buttonStyle(.plain).accessibilityIdentifier("orbit-switch-service")
            }
        }
    }
}

struct ReadingPair: View {
    let board: QuotaBoard
    let service: QuotaBoard.Service
    var diameter: CGFloat = 150
    var compact = false
    var roomy = false

    var body: some View {
        HStack(alignment: .top, spacing: compact ? 12 : 20) {
            ForEach(service.windows) { reading in
                if board.style.theme == .glacier, reading.id != service.windows.first?.id { Divider() }
                ReadingTile(board: board, reading: reading, compact: compact, diameter: diameter, roomy: roomy)
            }
        }
    }
}

struct NightfallButton: View {
    let board: QuotaBoard
    let reading: QuotaBoard.Reading
    let compact: Bool
    @Binding var selection: QuotaBoard.Reading.ID?

    var body: some View {
        let active = board.focused(selection)?.id == reading.id
        Button { selection = reading.id } label: {
            ReadingTile(board: board, reading: reading, compact: compact)
                .padding(.horizontal, compact ? 4 : 10)
                .padding(.bottom, compact ? 5 : 15)
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    Rectangle().fill(active ? board.style.accent : Color.clear).frame(height: 3)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityHint(Text("interface.showTrend"))
        .accessibilityIdentifier("nightfall-" + reading.id.provider.rawValue + "-" + reading.window.kind.rawValue)
    }
}

struct LedgerRows: View {
    let board: QuotaBoard
    let service: QuotaBoard.Service?
    let compact: Bool
    var width: CGFloat = 0
    private var style: InterfaceStyle { board.style }
    private var glacier: Bool { style.theme == .glacier }
    private var labelWidth: CGFloat { compact ? 70 : max(98, width * 0.17) }
    private var dateWidth: CGFloat { compact ? 142 : max(150, width * 0.205) }
    private var countdownWidth: CGFloat { max(112, width * 0.19) }

    var body: some View {
        VStack(spacing: compact ? 8 : width >= 900 ? 18 : 13) {
            if service == nil || compact {
                HStack(spacing: 12) {
                    Text("interface.window").frame(width: labelWidth, alignment: .leading)
                    Text("interface.left").frame(maxWidth: .infinity, alignment: glacier ? .trailing : .leading)
                    Text("interface.reset").frame(width: dateWidth, alignment: .leading)
                    if !compact { Text("interface.until").frame(width: countdownWidth, alignment: .leading) }
                }
                .font(.system(size: compact ? 12 : 14, weight: .semibold)).foregroundStyle(style.muted)
            }
            if let service {
                ForEach(service.windows) { reading in
                    HStack(spacing: 12) {
                        Text(reading.label).frame(width: labelWidth, alignment: .leading)
                        if !glacier { number(reading) }
                        QuotaRail(style: style, value: reading.remaining, height: compact ? 10 : 15)
                            .frame(maxWidth: .infinity)
                        if glacier { number(reading) }
                        Text(verbatim: board.shortReset(reading))
                            .frame(width: dateWidth, alignment: .leading)
                        if !compact {
                            Text(verbatim: board.reset(reading).countdown)
                                .frame(width: countdownWidth, alignment: .leading)
                        }
                    }
                    .font(.system(size: compact ? 14 : width >= 900 ? 18 : 16, weight: .medium).monospacedDigit())
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, compact ? 3 : width >= 900 ? 10 : 7)
                    .modifier(ReadingAccessibility(board: board, reading: reading, compact: compact))
                    if !glacier { Divider() }
                }
            }
        }
    }

    private func number(_ reading: QuotaBoard.Reading) -> some View {
        Text(verbatim: board.percent(reading))
            .font(.system(size: compact ? 17 : width >= 900 ? 23 : 21, weight: .bold).monospacedDigit())
            .frame(width: compact ? 68 : 84, alignment: glacier ? .trailing : .leading)
    }
}

struct OrbitReadings: View {
    let board: QuotaBoard
    let service: QuotaBoard.Service
    let diameter: CGFloat
    let compact: Bool

    var body: some View {
        HStack(spacing: compact ? 22 : 38) {
            OrbitMeter(style: board.style, service: service, diameter: diameter)
                .frame(maxWidth: compact ? diameter : .infinity)
            VStack(alignment: .leading, spacing: compact ? 12 : 26) {
                ForEach(service.windows) { reading in
                    let stack = compact ? AnyLayout(HStackLayout(spacing: 8))
                                        : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    stack {
                        HStack(spacing: 7) {
                            Circle().fill(board.style.meter(reading.remaining)).frame(width: compact ? 10 : 14)
                            Text(reading.label).font(compact ? .headline : .title3.bold())
                        }
                        .frame(width: compact ? 78 : nil, alignment: .leading)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(verbatim: board.percent(reading))
                                .font(.system(size: compact ? 19 : 54, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(board.style.numeral(reading.remaining))
                                .lineLimit(1).minimumScaleFactor(0.68)
                            if !compact { Text("floating.remaining").foregroundStyle(board.style.muted) }
                        }
                        if compact { Spacer(minLength: 0) }
                        Text(verbatim: board.shortReset(reading, labelled: !compact))
                            .font(.system(size: compact ? 14 : 17, weight: .medium).monospacedDigit())
                            .foregroundStyle(board.style.muted)
                    }
                    .modifier(ReadingAccessibility(board: board, reading: reading, compact: compact))
                }
                if service.id == .codex {
                    Divider()
                    ThemedCredits(service: service)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
