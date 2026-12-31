import AppKit
import SwiftUI

struct DisplaySettingsView: View {
    @ObservedObject var store: AppStore
    @ObservedObject var windowState: DashboardWindowState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        SettingsPage(title: "dashboard.display") {
            ThemePickerView(preferences: store.preferences)
            Divider()
            SettingsRow("settings.theme") {
                Picker("settings.theme", selection: Binding(
                    get: { store.preferences.theme },
                    set: { store.preferences.theme = $0 }
                )) {
                    ForEach(ThemePreference.allCases) { theme in
                        Text(theme.localizedKey).tag(theme)
                    }
                }
                .labelsHidden()
                .frame(width: 220)
                .accessibilityIdentifier("appearance-mode")
            }

            SettingsDivider()

            SettingsRow("display.label") {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(store.preferences.enabledProviders) { provider in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(verbatim: provider.displayName).font(.caption.weight(.semibold))
                            if store.preferences.usesDualWindowMenuBarSelection {
                                MenuBarBucketPicker(store: store, provider: provider)
                            } else {
                                MenuBarQuotaPicker(store: store, provider: provider)
                            }
                        }
                        .frame(maxWidth: 360, alignment: .leading)
                    }
                    if store.preferences.enabledProviders.isEmpty {
                        Text("providers.noneEnabled").foregroundStyle(.secondary)
                    } else if store.preferences.usesDualWindowMenuBarSelection {
                        Text("display.dualWindow.help")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            SettingsDivider()

            SettingsRow("display.layout") {
                VStack(alignment: .leading, spacing: 7) {
                    Picker("display.layout", selection: Binding(
                        get: { store.preferences.menuBarLayout },
                        set: { store.preferences.menuBarLayout = $0 }
                    )) {
                        ForEach(MenuBarLayout.allCases) { layout in
                            Text(layout.localizedKey).tag(layout)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 300)
                    .disabled(store.preferences.usesCompactProviderRings)
                    .accessibilityIdentifier("menu-bar-layout")
                    if store.preferences.usesCompactProviderRings {
                        Text("display.layout.compactProviderHelp")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            SettingsDivider()

            SettingsRow("display.colors") {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(StatusAccentRole.allCases) { role in
                        ColorPicker(
                            role.localizedKey,
                            selection: colorBinding(for: role),
                            supportsOpacity: false
                        )
                        .frame(maxWidth: 360)
                        .accessibilityLabel(Text(role.localizedKey))
                        .accessibilityIdentifier("status-accent-" + role.rawValue)
                    }
                    Text("display.colors.help")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("display.colors.restoreDefaults") {
                        store.preferences.restoreDefaultColors()
                    }
                    .disabled(store.preferences.statusAccentOverrides.isEmpty)
                    .accessibilityIdentifier("restore-default-colors")
                }
            }

            SettingsDivider()

            SettingsRow("display.dashboardWindowSize") {
                Picker("display.dashboardWindowSize", selection: Binding(
                    get: { windowState.selectedPreset },
                    set: { preset in
                        if let preset {
                            windowState.request(preset)
                        }
                    }
                )) {
                    ForEach(DashboardWindowSizePreset.allCases) { preset in
                        (Text(preset.localizedKey) + Text(verbatim: " · \(preset.dimensions)"))
                            .tag(Optional(preset))
                    }
                    if windowState.selectedPreset == nil {
                        (Text("display.windowSize.custom")
                            + Text(verbatim: " · \(windowState.currentDimensions)"))
                            .tag(DashboardWindowSizePreset?.none)
                    }
                }
                .labelsHidden()
                .frame(width: 260)
            }

            SettingsDivider()

            SettingsRow("settings.language") {
                Picker("settings.language", selection: Binding(
                    get: { store.preferences.language },
                    set: { store.preferences.language = $0 }
                )) {
                    ForEach(LanguagePreference.allCases) { language in
                        Text(language.localizedKey).tag(language)
                    }
                }
                .labelsHidden()
                .frame(width: 220)
            }

            SettingsDivider()
            SettingsRow("hotkey.settings") {
                HotKeySettingsView(store: store)
            }
            SettingsDivider()
            NotificationSettingsView(store: store)
        }
    }

    private var palette: Codex94Palette {
        .resolve(
            store.preferences.theme,
            scheme: colorScheme,
            overrides: store.preferences.statusAccentOverrides
        )
    }

    private func colorBinding(for role: StatusAccentRole) -> Binding<Color> {
        Binding(
            get: { palette.accentColor(for: role) },
            set: { color in
                guard let value = StatusAccentColor(platformColor: NSColor(color)) else { return }
                store.preferences.statusAccentOverrides[role] = value
            }
        )
    }
}
