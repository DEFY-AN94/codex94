import SwiftUI

struct MenuBarQuotaPicker: View {
    @ObservedObject var store: AppStore
    var provider: QuotaProviderID = .codex

    private var snapshot: QuotaSnapshot? { store.providerSnapshot(for: provider) }
    private var selection: MenuBarQuotaSelection {
        provider == .codex ? store.preferences.menuBarQuotaSelection : store.preferences.claudeMenuBarQuotaSelection
    }

    var selectionBinding: Binding<MenuBarQuotaSelection> {
        Binding(get: { selection }, set: { store.setMenuBarQuotaSelection($0, for: provider) })
    }

    var body: some View {
        let options = store.menuBarQuotaOptions(for: provider)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Picker("display.label", selection: selectionBinding) {
                    ForEach(options) { option in
                        let fullLabel = optionLabel(option, abbreviated: false)
                        Text(verbatim: optionLabel(option))
                            .help(Text(verbatim: fullLabel))
                            .accessibilityLabel(Text(verbatim: fullLabel))
                            .tag(option.selection)
                            .disabled(!option.isAvailable)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .accessibilityIdentifier(provider == .codex ? "menu-bar-quota-picker" : "claude-menu-bar-quota-picker")

                if selection != .automatic && !options.contains(where: {
                    $0.selection == selection && $0.isAvailable
                }) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .help("display.selectionUnavailable")
                        .accessibilityLabel(Text("display.selectionUnavailable"))
                }
            }
            if let text = automaticSelectionText() {
                let fullText = automaticSelectionText(abbreviated: false) ?? text
                Text(verbatim: text)
                    .font(.caption2).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help(Text(verbatim: fullText))
                    .accessibilityLabel(Text(verbatim: fullText))
                    .accessibilityIdentifier("claude-auto-quota-selection")
            }
        }
    }

    /// Describes the existing resolved selection; it never resolves a different
    /// algorithm or starts a read. Saved manual choices already name the window.
    func automaticSelectionText(abbreviated: Bool = true) -> String? {
        guard provider == .claude, store.preferences.claudeMonitoringEnabled,
              selection == .automatic else { return nil }
        let language = store.preferences.language
        func localized(_ key: String, arguments: [CVarArg] = []) -> String {
            StatusAccessibilityString.localized(key, arguments: arguments, language: language, bundle: .main)
        }
        if let display = store.providerMenuBarDisplay(for: provider), display.isHistorical {
            let window = localized(display.kind == .fiveHour ? "quota.fiveHourShort" : "quota.weeklyShort")
            return localized("claude.autoSelection.history %@", arguments: [window])
        }
        guard let snapshot, let resolved = store.providerMenuBarQuota(for: provider) else {
            return localized("claude.autoSelection.unavailable")
        }
        let fullName = snapshot.displayName(for: resolved.bucket)
        let name = abbreviated
            ? QuotaFormatting.bucketMenuNames(in: snapshot, limit: 24)[resolved.bucket.limitID] ?? fullName
            : fullName
        let serviceAndBucket = fullName == provider.displayName ? provider.displayName
            : provider.displayName + " · " + name
        let window = localized(resolved.window.kind == .fiveHour ? "quota.fiveHourShort" : "quota.weeklyShort")
        return localized("claude.autoSelection %@", arguments: [serviceAndBucket + " · " + window])
    }

    func optionLabel(_ option: MenuBarQuotaOption, abbreviated: Bool = true) -> String {
        func localized(_ key: String) -> String {
            StatusAccessibilityString.localized(key, language: store.preferences.language, bundle: .main)
        }
        guard option.selection != .automatic, let kind = option.kind else {
            return localized("display.auto")
        }
        let suffix = " · " + localized(kind == .fiveHour ? "quota.fiveHourShort" : "quota.weeklyShort")
            + (option.isHistorical && option.isAvailable ? " · " + localized("quota.history.short") : "")
            + (option.isAvailable ? "" : " · " + localized("status.unavailable"))
        let fullName = option.bucketName ?? localized("display.savedQuota")
        guard abbreviated else { return fullName + suffix }

        let limit = 30 - suffix.count
        let names: [String: String]
        if option.isHistorical && option.isAvailable {
            var seen: Set<String> = []
            let buckets: [(id: String, name: String)] = store.menuBarQuotaOptions(for: provider).compactMap { item in
                guard item.isHistorical, item.isAvailable, let name = item.bucketName else { return nil }
                let id: String
                switch item.selection {
                case .automatic: return nil
                case .defaultBucket: id = ClaudeQuotaReport.defaultLimitID
                case let .bucket(limitID, _): id = limitID
                }
                guard seen.insert(id).inserted else { return nil }
                return (id, name)
            }
            names = QuotaFormatting.bucketMenuNames(buckets: buckets, limit: limit)
        } else {
            names = option.isAvailable
                ? snapshot.map { QuotaFormatting.bucketMenuNames(in: $0, limit: limit) } ?? [:]
                : [:]
        }
        let bucketID: String?
        switch option.selection {
        case .automatic: bucketID = nil
        case .defaultBucket: bucketID = option.isHistorical ? ClaudeQuotaReport.defaultLimitID : snapshot?.defaultLimitID
        case let .bucket(limitID, _): bucketID = limitID
        }
        let name = bucketID.flatMap { names[$0] } ?? QuotaFormatting.shortBucketName(fullName, limit: limit)
        return name + suffix
    }
}
