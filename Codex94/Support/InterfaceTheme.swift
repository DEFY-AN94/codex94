import SwiftUI

/// Layout and visual language are independent of the legacy light/dark preference.
enum InterfaceTheme: String, CaseIterable, Identifiable, Sendable {
    case classic, grove, nightfall, ledger, glacier, orbit

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .classic: "interface.classic"
        case .grove: "interface.grove"
        case .nightfall: "interface.nightfall"
        case .ledger: "interface.ledger"
        case .glacier: "interface.glacier"
        case .orbit: "interface.orbit"
        }
    }

    static func transition(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.28)
    }
}

private enum InterfaceThemeKey: EnvironmentKey {
    static let defaultValue = InterfaceTheme.classic
}

extension EnvironmentValues {
    var interfaceTheme: InterfaceTheme {
        get { self[InterfaceThemeKey.self] }
        set { self[InterfaceThemeKey.self] = newValue }
    }
}

private extension Color {
    init(rgb: UInt32) {
        self.init(.sRGB, red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255, opacity: 1)
    }
}

/// Opaque canvas and label colors keep the data readable over system materials.
/// The native status item uses its own palette, independent of these surfaces.
struct InterfaceStyle {
    let theme: InterfaceTheme
    let dark: Bool
    let canvas: Color
    let surface: Color
    let ink: Color
    let muted: Color
    let accent: Color
    let overrides: StatusAccentOverrides
    let highContrast: Bool

    init(_ theme: InterfaceTheme, scheme: ColorScheme,
         overrides: StatusAccentOverrides = .init(), highContrast: Bool = false) {
        self.theme = theme
        self.overrides = overrides
        self.highContrast = highContrast
        dark = scheme == .dark
        let colors: (UInt32, UInt32, UInt32, UInt32, UInt32)
        switch (theme, dark) {
        case (.classic, _):
            canvas = Color(nsColor: .windowBackgroundColor)
            surface = Color(nsColor: .controlBackgroundColor)
            ink = .primary
            muted = .secondary
            accent = .accentColor
            return
        case (.grove, false): colors = (0xf5faf8, 0xffffff, 0x10251e, 0x52655d, 0x066d47)
        case (.grove, true): colors = (0x0e1d19, 0x162923, 0xe8f7f1, 0xaec6bc, 0x79dfc0)
        case (.nightfall, false): colors = (0xf4f6ff, 0xffffff, 0x18223d, 0x4c5874, 0x464ba4)
        case (.nightfall, true): colors = (0x0b1221, 0x121e32, 0xeff3ff, 0xb7c6de, 0xadb9ff)
        case (.ledger, false): colors = (0xfbf8f1, 0xfffdf9, 0x28271f, 0x655e53, 0x954529)
        case (.ledger, true): colors = (0x211e1a, 0x2e2923, 0xfcf4e7, 0xcac1b1, 0xffb28c)
        case (.glacier, false): colors = (0xeaf3fe, 0xf7fbff, 0x131d2a, 0x495971, 0x0959af)
        case (.glacier, true): colors = (0x0f1829, 0x19283c, 0xf4f7ff, 0xc0cde2, 0x97cdff)
        case (.orbit, false): colors = (0xf4f7f5, 0xffffff, 0x15241f, 0x465e57, 0x006747)
        case (.orbit, true): colors = (0x0c0d11, 0x17191d, 0xf3f7fb, 0xb4c1cf, 0x58ebb2)
        }
        canvas = Color(rgb: colors.0)
        surface = Color(rgb: colors.1)
        ink = Color(rgb: colors.2)
        muted = highContrast ? ink : Color(rgb: colors.3)
        accent = Color(rgb: colors.4)
    }

    var line: Color { ink.opacity(highContrast ? 0.48 : dark ? 0.20 : 0.16) }
    var track: Color { ink.opacity(highContrast ? 0.25 : dark ? 0.14 : 0.09) }

    var chartInk: Color { theme == .classic ? .blue : accent }
    var chartHighlight: Color { theme == .classic ? .cyan : accent.opacity(0.76) }

    func meter(_ percent: Double) -> Color {
        switch QuotaLevel(preciseRemainingPercent: percent) {
        case .healthy:
            return overrides[.healthy]?.color ?? Color(rgb: dark ? 0x63efaa : theme == .ledger ? 0x46965e : 0x20b96a)
        case .warning:
            return overrides[.warning]?.color ?? Color(rgb: dark ? 0xffc653 : theme == .ledger ? 0xcf9228 : 0xf3aa16)
        case .critical:
            return overrides[.critical]?.color ?? Color(rgb: dark ? 0xff816e : 0xea5743)
        case .unknown: return muted
        }
    }

    func fill(_ percent: Double) -> AnyShapeStyle {
        let color = meter(percent)
        guard !highContrast, overrides.isEmpty, theme != .ledger else { return AnyShapeStyle(color) }
        if theme == .orbit && dark {
            let pair: [Color]
            switch QuotaLevel(preciseRemainingPercent: percent) {
            case .healthy: pair = [Color(rgb: 0x67ffbd), Color(rgb: 0x13d87e)]
            case .warning: pair = [Color(rgb: 0xffdf45), Color(rgb: 0xffb32a)]
            case .critical: pair = [Color(rgb: 0xff9c7e), Color(rgb: 0xff6056)]
            case .unknown: return AnyShapeStyle(color)
            }
            return AnyShapeStyle(LinearGradient(colors: pair, startPoint: .top, endPoint: .bottom))
        }
        return AnyShapeStyle(color.gradient)
    }

    func numeral(_ percent: Double) -> Color {
        // User colors can be arbitrarily close to the text background. Keep the
        // chosen hue in the meter and pair it with legible, neutral figures.
        guard !highContrast, overrides.isEmpty, theme == .nightfall || theme == .orbit else { return ink }
        if dark { return meter(percent) }
        switch QuotaLevel(preciseRemainingPercent: percent) {
        case .healthy: return Color(rgb: 0x006842)
        case .warning: return Color(rgb: 0x8c5200)
        case .critical: return Color(rgb: 0xb12a20)
        case .unknown: return muted
        }
    }
}

struct ThemeBackdrop: View {
    let style: InterfaceStyle
    var sidebar = false
    var panel = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if style.theme != .classic {
            ZStack {
                if style.theme == .glacier && (sidebar || panel) && !style.highContrast && !reduceTransparency {
                    Rectangle().fill(.regularMaterial)
                    style.canvas.opacity(0.72)
                } else {
                    style.canvas
                }
                if !style.highContrast && !reduceTransparency {
                    if style.theme == .glacier {
                        LinearGradient(colors: [Color.blue.opacity(sidebar ? 0.24 : 0.055),
                                                Color.cyan.opacity(sidebar ? 0.15 : 0.025),
                                                Color.indigo.opacity(sidebar ? 0.13 : 0.055)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                        RadialGradient(colors: [Color.cyan.opacity(sidebar || panel ? 0.14 : 0.04), .clear],
                                       center: .bottomLeading, startRadius: 0, endRadius: 420)
                    } else if sidebar {
                        style.theme == .nightfall ? style.surface : style.accent.opacity(0.055)
                    } else if style.theme == .orbit {
                        LinearGradient(colors: [style.accent.opacity(0.055), .clear,
                                                Color.indigo.opacity(0.055)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
