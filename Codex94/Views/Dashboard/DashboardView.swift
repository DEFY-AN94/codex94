import AppKit
import SwiftUI

struct DashboardView: View {
    @ObservedObject var store: AppStore
    @ObservedObject var windowState: DashboardWindowState
    let chooseCodex: () -> Void
    let clearManualCodex: () -> Void
    let quit: () -> Void
    var showFloatingWindow: (() -> Void)? = nil
    var referenceDate: Date? = nil

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    private var style: InterfaceStyle {
        InterfaceStyle(store.preferences.interfaceTheme, scheme: scheme, highContrast: contrast == .increased)
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            VStack(spacing: 0) {
                if style.theme == .classic {
                    List(DashboardSection.primarySections, selection: $windowState.selection) { section in
                        Label(section.titleKey, systemImage: section.systemImage)
                            .tag(section)
                    }
                    .listStyle(.sidebar)

                    Divider()

                    Button {
                        windowState.select(section: .about)
                    } label: {
                        Label(DashboardSection.about.titleKey, systemImage: DashboardSection.about.systemImage)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .frame(height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(windowState.selection == .about ? Color.white : Color.primary)
                    .background {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(windowState.selection == .about ? Color.accentColor : Color.clear)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                    .accessibilityAddTraits(windowState.selection == .about ? .isSelected : [])
                } else {
                    ThemedSidebar(windowState: windowState, style: style)
                }
            }
            .background { backdrop(sidebar: true) }
            .frame(minWidth: 190, idealWidth: 230, maxWidth: 280)
            .navigationTitle("Codex94")
            .navigationSplitViewColumnWidth(min: 190, ideal: 230, max: 280)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Group {
                switch windowState.resolvedSelection {
                case .overview:
                    if style.theme == .classic {
                        OverviewView(store: store, openProviderSettings: { windowState.select(section: .providers) },
                                     openConnection: { windowState.select(section: .connection) }, referenceDate: referenceDate)
                    } else {
                        ThemedOverview(store: store, openSection: { windowState.select(section: $0) },
                                       referenceDate: referenceDate)
                    }
                case .usage:
                    if store.preferences.codexMonitoringEnabled {
                        if store.preferences.hasChosenIdentityMode {
                            TokenUsageView(store: store.usageStore, preferences: store.preferences,
                                           language: store.preferences.language)
                        } else {
                            SettingsPage(title: DashboardSection.usage.titleKey) {
                                CodexSetupPrompt { windowState.select(section: .connection) }
                            }
                        }
                    } else {
                        VStack(spacing: 12) {
                            Text("providers.usageCodexOnly").foregroundStyle(.secondary)
                            ProvidersDisabledView(
                                openSettings: { windowState.select(section: .providers) },
                                titleKey: "providers.codexDisabled"
                            )
                        }
                    }
                case .providers:
                    ProviderSettingsView(store: store, openDiagnostics: { windowState.select(section: .diagnostics) })
                case .connection:
                    ConnectionSettingsView(
                        store: store,
                        chooseCodex: chooseCodex,
                        clearManualCodex: clearManualCodex
                    )
                case .display:
                    DisplaySettingsView(store: store, windowState: windowState)
                case .startup:
                    StartupSettingsView(controller: store.launchAtLogin, isPresented: windowState.isVisible)
                case .diagnostics:
                    DiagnosticsView(store: store)
                case .about:
                    AboutView(updates: store.updates)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { backdrop(sidebar: false) }
        }
        .toolbar {
            ToolbarItem(id: "sidebar-toggle", placement: .navigation) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        columnVisibility = sidebarIsVisible ? .detailOnly : .all
                    }
                } label: {
                    Image(systemName: "sidebar.left")
                }
                .help(sidebarActionKey)
                .accessibilityLabel(Text(sidebarActionKey))
            }

            ToolbarItemGroup(placement: .primaryAction) {
                if let showFloatingWindow {
                    Button(action: showFloatingWindow) {
                        Image(systemName: "rectangle.on.rectangle")
                    }
                    .help("floating.toggle")
                    .accessibilityLabel(Text("floating.toggle"))
                    .accessibilityIdentifier("dashboard-floating-toggle")
                }
                if windowState.resolvedSelection != .usage {
                    Button {
                        store.refreshAll(trigger: .manual)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .help("command.refresh")
                    .disabled(store.preferences.enabledProviders.isEmpty
                        || (store.preferences.enabledProviders == [.codex]
                            && (store.isRefreshing || !store.preferences.hasChosenIdentityMode)))
                }

                Button(action: quit) {
                    Image(systemName: "power")
                }
                .help("command.quit")
            }
        }
        .tint(style.theme == .classic ? nil : style.accent)
        .environment(\.interfaceTheme, style.theme)
        .codex94Environment(store.preferences)
    }

    // Only the paint layer changes identity. A theme switch must never restart a
    // page task, lose navigation/keyboard focus or renew a provider request.
    private func backdrop(sidebar: Bool) -> some View {
        ZStack {
            ThemeBackdrop(style: style, sidebar: sidebar)
                .id(style.theme)
                .transition(.opacity)
        }
        .animation(InterfaceTheme.transition(reduceMotion: reduceMotion), value: style.theme)
    }

    private var sidebarIsVisible: Bool {
        columnVisibility != .detailOnly
    }

    private var sidebarActionKey: LocalizedStringKey {
        sidebarIsVisible ? "dashboard.sidebar.hide" : "dashboard.sidebar.show"
    }
}

struct ConnectionSettingsView: View {
    @ObservedObject var store: AppStore
    let chooseCodex: () -> Void
    let clearManualCodex: () -> Void
    var referenceDate: Date? = nil
    var resetTimeZone: TimeZone = .autoupdatingCurrent

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        SettingsPage(title: "dashboard.connection") {
            if store.preferences.hasChosenIdentityMode {
                connectionSummary
            } else {
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        if !store.preferences.codexMonitoringEnabled {
                            Text("providers.codexDisabled").foregroundStyle(.secondary)
                        }
                        Text("identity.subtitle")
                        CodexIdentityChoices(store: store)
                    }
                    .padding(8)
                } label: {
                    Text("connection.identity").font(.headline)
                }
                .padding(.bottom, 18)
            }

            SettingsDivider()

            SettingsRow("settings.refreshInterval") {
                VStack(alignment: .leading, spacing: 5) {
                    Picker("settings.refreshInterval", selection: Binding(
                        get: { store.preferences.refreshInterval },
                        set: { store.setRefreshInterval($0) }
                    )) {
                        ForEach(RefreshInterval.allCases) { interval in
                            (Text(verbatim: "\(interval.rawValue) ") + Text("settings.minutesShort"))
                                .tag(interval)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 180)
                    PaceIntervalNote(interval: store.preferences.refreshInterval)
                }
            }

            SettingsDivider()

            SettingsRow("connection.codexPath") {
                VStack(alignment: .leading, spacing: 5) {
                    Text(store.locatedCodex?.executableURL.path ?? "—")
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(2)
                    HStack(spacing: 10) {
                        Text(store.locatedCodex?.version ?? "—")
                            .foregroundStyle(.secondary)
                        Button("connection.choose", action: chooseCodex)
                        if store.preferences.manualCodexPath != nil {
                            Button("connection.useAutomatic", action: clearManualCodex)
                        }
                    }
                    .controlSize(.small)
                }
            }

            if store.preferences.hasChosenIdentityMode {
                identitySettings
            }
        }
    }

    private var connectionSummary: some View {
        Group {
            SettingsRow("connection.status") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 8, height: 8)
                        Text(store.connectionState.localizedTitle)
                        if store.isRefreshing { ProgressView().controlSize(.small) }
                    }
                    CodexReadFeedback(store: store)
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        QuotaCheckTimes(provider: .codex, checkedAt: store.lastQuotaCheckAt,
                                        changedAt: store.lastQuotaChangeAt, now: referenceDate ?? context.date,
                                        language: store.preferences.language)
                    }
                    if !store.isRefreshing, let issue = store.lastIssue, issue != .notLoggedIn {
                        Text(issue.localizedKey)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("connection-failure-reason")
                    }
                    if let nextAttempt = ConnectionRecoveryText.nextAttempt(
                        at: store.nextAutomaticRefreshAt,
                        language: store.preferences.language,
                        timeZone: resetTimeZone
                    ) {
                        Text(verbatim: nextAttempt)
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("connection-next-automatic-refresh")
                    }
                    if store.lastIssue == .notLoggedIn {
                        Text("connection.notLoggedIn.guidance")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("connection-login-guidance")
                    }
                }
            }

            SettingsDivider()

            SettingsRow("connection.reset") {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    VStack(alignment: .leading, spacing: 10) {
                        if store.activeMenuBarQuotas.isEmpty {
                            MenuBarResetDetails(
                                resolvedQuota: nil, bucketName: nil,
                                language: store.preferences.language,
                                now: referenceDate ?? context.date, timeZone: resetTimeZone
                            )
                        } else {
                            ForEach(store.activeMenuBarQuotas, id: \.window.kind) { quota in
                                MenuBarResetDetails(
                                    resolvedQuota: quota,
                                    bucketName: store.snapshot?.displayName(for: quota.bucket),
                                    language: store.preferences.language,
                                    now: referenceDate ?? context.date,
                                    timeZone: resetTimeZone
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    private var identitySettings: some View {
        Group {
            SettingsDivider()

            SettingsRow("connection.identity") {
                Picker("connection.identity", selection: Binding(
                    get: { store.preferences.identityMode },
                    set: { store.setIdentityMode($0) }
                )) {
                    ForEach(IdentityMode.allCases) { mode in
                        Text(mode.localizedKey).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(maxWidth: 360)
            }

            if store.preferences.identityMode == .quotaAndAccount {
                SettingsDivider()
                SettingsRow("connection.account") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.snapshot?.account?.email ?? "—")
                            .textSelection(.enabled)
                        if store.snapshot?.accountReadIssue != nil {
                            Text("connection.accountTemporarilyUnavailable")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if store.preferences.codexMonitoringEnabled {
                SettingsDivider()
                SettingsRow("accountChange.title") {
                    VStack(alignment: .leading, spacing: 5) {
                        AccountChangeButton(provider: .codex, language: store.preferences.language) {
                            store.restartCodexAfterAccountChange()
                        }
                        if store.accountCacheClearFailed {
                            Text("accountChange.cacheError").foregroundStyle(.orange).font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    private var statusColor: Color {
        switch store.connectionState {
        case .connected: .green
        case .stale: .orange
        case .unavailable:
            Codex94Palette.resolve(
                store.preferences.theme,
                scheme: colorScheme,
                overrides: store.preferences.statusAccentOverrides
            ).errorColor
        case .refreshing: .blue
        case .idle: .secondary
        }
    }
}

struct MenuBarResetDetails: View {
    let resolvedQuota: ResolvedQuotaWindow?
    let bucketName: String?
    let language: LanguagePreference
    let now: Date
    var locale: Locale? = nil
    var calendar = Calendar(identifier: .gregorian)
    var timeZone: TimeZone = .autoupdatingCurrent

    var body: some View {
        let reset = QuotaResetPresentation(
            resetsAt: resolvedQuota?.window.resetsAt,
            now: now,
            language: language,
            locale: locale,
            calendar: calendar,
            timeZone: timeZone
        )
        VStack(alignment: .leading, spacing: 5) {
            if let resolvedQuota {
                (Text(verbatim: bucketName ?? "Codex")
                    + Text(verbatim: " · ")
                    + Text(resolvedQuota.window.kind.localizedKey))
                    .fontWeight(.medium)
                (Text("quota.resets") + Text(verbatim: " " + reset.countdown))
                    .foregroundStyle(.secondary)
            }
            Text(verbatim: reset.absolute)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(reset: reset))
        .accessibilityIdentifier("connection-menu-bar-reset")
    }

    private func accessibilityLabel(reset: QuotaResetPresentation) -> Text {
        guard let resolvedQuota else { return Text(verbatim: reset.accessibilityLabel) }
        return Text(verbatim: (bucketName ?? "Codex") + ", ")
            + StatusAccessibilityText.quotaWindow(resolvedQuota.window.kind)
            + Text(verbatim: ", " + reset.accessibilityLabel)
    }
}

struct StartupSettingsView: View {
    @ObservedObject var controller: LaunchAtLoginController
    var isPresented = true

    var body: some View {
        SettingsPage(title: "dashboard.startup") {
            SettingsRow("startup.login") {
                VStack(alignment: .leading, spacing: 7) {
                    Toggle("startup.login", isOn: Binding(
                        get: { controller.isEnabled },
                        set: { controller.setEnabled($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!controller.isStableInstall)
                    .accessibilityIdentifier("launch-at-login-toggle")

                    if !controller.isStableInstall {
                        Text("startup.installRequired")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if controller.requiresApproval {
                        Text("startup.approvalRequired")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    if controller.lastIssue == "service_management_error" {
                        Text("startup.operationFailed")
                            .font(.caption)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("launch-at-login-error")
                    }
                }
            }
        }
        .onAppear { refreshIfPresented() }
        .onChange(of: isPresented) { _, _ in refreshIfPresented() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshIfPresented()
        }
    }

    private func refreshIfPresented() {
        guard isPresented else { return }
        controller.refresh()
    }
}

private struct DiagnosticsView: View {
    @ObservedObject var store: AppStore

    var body: some View {
        let diagnostics = store.diagnostics().text
        SettingsPage(title: "dashboard.diagnostics") {
            VStack(alignment: .leading, spacing: 12) {
                if let record = store.claudeStore.lastCLIDiagnostic {
                    ClaudeCLIDiagnosticSummaryView(
                        record: record, language: store.preferences.language,
                        identifier: "claude-diagnostics-last-read"
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                ScrollView {
                    Text(diagnostics)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(14)
                        .accessibilityIdentifier("diagnostics-text")
                }
                .background(.quaternary.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(.quaternary)
                }
                .frame(minHeight: 320)

                CopyTextButton(
                    text: diagnostics,
                    label: "diagnostics.copy",
                    copiedLabel: "diagnostics.copied",
                    accessibilityIdentifier: "copy-diagnostics"
                )

                Text("diagnostics.reviewBeforeSharing")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct AboutView: View {
    let updates: AppUpdateController
    private let metadata = AppMetadata.current
    private let creatorURL = URL(string: "https://github.com/DEFY-AN94")!

    var body: some View {
        SettingsPage(title: "dashboard.about") {
            HStack(spacing: 24) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 88, height: 88)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 7) {
                    Text(metadata.name)
                        .font(.system(size: 24, weight: .semibold))
                    Text("about.subtitle")
                        .foregroundStyle(.secondary)
                    Text(metadata.versionAndBuild)
                        .font(.system(.body, design: .monospaced))
                }
            }
            .padding(.bottom, 28)

            UpdateSettingsView(controller: updates)
                .padding(.bottom, 24)

            Divider()

            SettingsRow("about.version") {
                HStack(spacing: 10) {
                    Text(metadata.versionAndBuild)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .accessibilityIdentifier("about-version")
                    CopyTextButton(
                        text: metadata.versionAndBuild,
                        label: "about.copyVersion",
                        copiedLabel: "about.versionCopied",
                        accessibilityIdentifier: "copy-version"
                    )
                    .controlSize(.small)
                }
            }

            SettingsDivider()

            SettingsRow("about.bundleIdentifier") {
                Text(metadata.bundleIdentifier)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
            }

            SettingsDivider()

            SettingsRow("about.requirements") {
                Text(verbatim: "macOS \(metadata.minimumSystemVersion)+")
            }

            SettingsDivider()

            SettingsRow("about.license") {
                Text(verbatim: "MIT")
            }

            SettingsDivider()

            SettingsRow("about.project") {
                Link("about.projectLink", destination: AppMetadata.projectURL)
                    .accessibilityIdentifier("project-link")
            }

            SettingsDivider()

            SettingsRow("about.creator") {
                VStack(alignment: .leading, spacing: 7) {
                    Text(verbatim: "Crysis_TJQ")
                    Link("@DEFY-AN94", destination: creatorURL)
                }
            }

            SettingsDivider()

            Text("about.unofficial")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 20)
            Text(metadata.copyright)
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .padding(.top, 6)
        }
    }
}

struct SettingsPage<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    init(title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 28, weight: .semibold))
                    .padding(.bottom, 28)
                content
            }
            .frame(maxWidth: 1_080, alignment: .leading)
            .padding(.horizontal, 48)
            .padding(.bottom, 42)
        }
        .contentMargins(.top, 42, for: .scrollContent)
    }
}

struct SettingsRow<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            Text(title)
                .fontWeight(.medium)
                .frame(width: 190, alignment: .leading)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 18)
    }
}

struct AccountChangeButton: View {
    let provider: QuotaProviderID
    let language: LanguagePreference
    let action: () -> Void
    @State private var confirming = false

    // Resolve the alert's strings before AppKit presents the separate sheet.
    func label(_ key: String) -> Text {
        Text(verbatim: StatusAccessibilityString.localized(key, language: language, bundle: .main))
    }

    var body: some View {
        Button { confirming = true } label: { label("accountChange.button") }
            .accessibilityIdentifier(provider.rawValue + "-account-changed")
            .alert(label("accountChange.confirm"), isPresented: $confirming) {
                Button(role: .cancel, action: {}) { label("accountChange.cancel") }
                Button(role: .destructive, action: action) { label("accountChange.restart") }
            } message: {
                label(provider == .codex ? "accountChange.codex" : "accountChange.claude")
            }
    }
}

struct QuotaCheckTimes: View {
    let provider: QuotaProviderID
    let checkedAt: Date?
    let changedAt: Date?
    let now: Date
    let language: LanguagePreference

    private func time(_ key: String, date: Date) -> Text {
        let age = ClaudeQuotaHistoryFormatting.relativeAge(since: date, now: now, language: language)
        return Text(verbatim: StatusAccessibilityString.localized(
            key, arguments: [age], language: language, bundle: .main
        ))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let checkedAt {
                time(provider == .codex ? "quota.check.codex %@" : "quota.check.claude %@", date: checkedAt)
                    .accessibilityIdentifier(provider.rawValue + "-quota-checked")
            }
            if let changedAt {
                time("quota.changed %@", date: changedAt)
                    .accessibilityIdentifier(provider.rawValue + "-quota-changed")
            }
        }
        .font(.caption).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct SettingsDivider: View {
    var body: some View {
        Divider().padding(.leading, 218)
    }
}

private extension ConnectionState {
    var localizedTitle: LocalizedStringKey {
        switch self {
        case .idle: "status.idle"
        case .refreshing: "status.refreshing"
        case .connected: "status.connected"
        case .stale: "status.staleShort"
        case .unavailable: "status.unavailable"
        }
    }
}
