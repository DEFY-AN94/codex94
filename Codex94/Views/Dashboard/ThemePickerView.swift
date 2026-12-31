import SwiftUI

/// These miniatures are fixed examples, not miniature live views. They never read a store.
struct ThemePickerView: View {
    @ObservedObject var preferences: PreferencesStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("interface.title").font(.headline)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    ForEach(InterfaceTheme.allCases) { theme in
                        themeButton(theme).frame(minWidth: 137)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(InterfaceTheme.allCases) { theme in
                        themeButton(theme)
                    }
                }
            }
            HStack(spacing: 12) {
                Picker("interface.popover", selection: $preferences.popoverTheme) {
                    Text("interface.follow").tag(InterfaceTheme?.none)
                    Divider()
                    ForEach(InterfaceTheme.allCases) { theme in
                        Text(theme.title).tag(Optional(theme))
                    }
                }
                .fixedSize()
                .accessibilityIdentifier("popover-theme")
                Spacer(minLength: 0)
                ZStack {
                    ThemeMiniature(style: InterfaceStyle(preferences.resolvedPopoverTheme, scheme: scheme))
                        .id(preferences.resolvedPopoverTheme)
                        .transition(.opacity)
                }
                .frame(width: 84, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .animation(InterfaceTheme.transition(reduceMotion: reduceMotion),
                           value: preferences.resolvedPopoverTheme)
                .accessibilityHidden(true)
            }
        }
        .padding(.bottom, 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("theme-selector")
    }

    private func themeButton(_ theme: InterfaceTheme) -> some View {
        let selected = preferences.interfaceTheme == theme
        let style = InterfaceStyle(theme, scheme: scheme)
        return Button {
            guard !selected else { return }
            preferences.interfaceTheme = theme
        } label: {
            VStack(spacing: 7) {
                ThemeMiniature(style: style)
                    .frame(height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                HStack(spacing: 5) {
                    Text(theme.title).font(.system(size: 13, weight: selected ? .semibold : .regular))
                    Spacer(minLength: 2)
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(style.accent)
                        .opacity(selected ? 1 : 0)
                }
                .padding(.horizontal, 2)
            }
            .padding(7)
            .background(.primary.opacity(selected ? 0.07 : 0.025), in: RoundedRectangle(cornerRadius: 13))
            .overlay {
                RoundedRectangle(cornerRadius: 13)
                    .strokeBorder(selected ? style.accent : .primary.opacity(0.14), lineWidth: selected ? 2 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(theme.title))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("interface-theme-" + theme.rawValue)
        .animation(InterfaceTheme.transition(reduceMotion: reduceMotion), value: selected)
    }
}

private struct ThemeMiniature: View {
    let style: InterfaceStyle

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            func bar(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: Color) {
                let r = CGRect(x: w*x, y: h*y, width: width*w, height: height*h)
                context.fill(Path(roundedRect: r, cornerRadius: min(3, r.height / 2)), with: .color(color))
            }
            func ring(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ fraction: Double, _ color: Color) {
                let point = CGPoint(x: w*x, y: h*y)
                var path = Path()
                path.addArc(center: point, radius: radius*h, startAngle: .degrees(-90),
                            endAngle: .degrees(-90 + fraction * 360), clockwise: false)
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: h*0.052, lineCap: .round))
            }
            bar(0, 0, 1, 1, style.canvas)
            bar(0, 0, 0.21, 1, style.accent.opacity(0.12))
            for n in 0..<4 {
                bar(0.04, 0.13 + 0.15 * CGFloat(n), 0.12, 0.052, n == 0 ? style.accent : style.muted.opacity(0.4))
            }
            let green = style.meter(68), amber = style.meter(32)
            switch style.theme {
            case .classic:
                bar(0.28, 0.13, 0.65, 0.29, Color.blue.opacity(0.2))
                bar(0.3, 0.24, 0.26, 0.057, .blue)
                bar(0.28, 0.51, 0.65, 0.37, style.track)
                bar(0.32, 0.68, 0.36, 0.055, green)
            case .grove:
                ring(0.43, 0.5, 0.21, 0.7, green)
                ring(0.77, 0.5, 0.21, 0.38, amber)
            case .nightfall:
                for n in 0..<4 { bar(0.28 + 0.175 * CGFloat(n), 0.19, 0.12, 0.08, n % 2 == 0 ? green : amber) }
                var path = Path()
                for (n, y) in [0.43, 0.5, 0.64, 0.69, 0.82].enumerated() {
                    let x = w * (0.28 + 0.13 * CGFloat(n))
                    if n == 0 { path.move(to: CGPoint(x: x, y: h*y)) }
                    path.addLine(to: CGPoint(x: x, y: h*y))
                    path.addLine(to: CGPoint(x: x+0.13*w, y: h*y))
                }
                context.stroke(path, with: .color(style.accent), lineWidth: 2)
            case .ledger:
                for n in 0..<4 {
                    let y = 0.15 + 0.2 * CGFloat(n)
                    bar(0.27, y, 0.13, 0.045, style.muted)
                    bar(0.48, y, n % 2 == 0 ? 0.23 : 0.11, 0.065, n % 2 == 0 ? green : amber)
                    bar(0.77, y, 0.15, 0.045, style.muted)
                    bar(0.27, y+0.11, 0.65, 0.01, style.line)
                }
            case .glacier:
                for n in 0..<2 {
                    let y = 0.17 + 0.41 * CGFloat(n)
                    bar(0.28, y, 0.08, 0.14, n == 0 ? .blue : .orange)
                    bar(0.28, y+0.2, 0.29, 0.07, green)
                    bar(0.64, y+0.2, 0.18, 0.07, amber)
                }
            case .orbit:
                ring(0.47, 0.5, 0.33, 0.7, green)
                ring(0.47, 0.5, 0.23, 0.35, amber)
                bar(0.73, 0.35, 0.18, 0.08, green)
                bar(0.73, 0.59, 0.14, 0.08, amber)
            }
        }
    }
}

/// Keep native split-view sizing, toolbar and visibility. The themed rows use
/// explicit label/selection contrast rather than the system's single accent.
struct ThemedSidebar: View {
    @ObservedObject var windowState: DashboardWindowState
    let style: InterfaceStyle
    @FocusState private var focus: DashboardSection?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 3) {
                    ForEach(DashboardSection.primarySections) { row($0) }
                }
                .padding(10)
            }
            Divider()
            row(.about).padding(10)
        }
        .onMoveCommand { direction in
            let sections = DashboardSection.primarySections + [.about]
            guard let index = sections.firstIndex(of: focus ?? windowState.resolvedSelection) else { return }
            let next: Int
            switch direction {
            case .down: next = index + 1
            case .up: next = index - 1
            default: return
            }
            guard sections.indices.contains(next) else { return }
            focus = sections[next]
            windowState.select(section: sections[next])
        }
    }

    private func row(_ section: DashboardSection) -> some View {
        let selected = windowState.resolvedSelection == section
        return Button { windowState.select(section: section) } label: {
            HStack(spacing: 10) {
                Image(systemName: section.systemImage)
                    .font(.system(size: 16))
                    .foregroundStyle(style.accent)
                    .frame(width: 21)
                Text(section.titleKey).font(.system(size: 14, weight: selected ? .semibold : .medium))
                    .foregroundStyle(style.ink)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(style.accent.opacity(selected ? (style.dark ? 0.24 : 0.16) : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($focus, equals: section)
        .accessibilityLabel(Text(section.titleKey))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("theme-nav-" + section.rawValue)
        .animation(InterfaceTheme.transition(reduceMotion: reduceMotion), value: style.theme)
    }
}
