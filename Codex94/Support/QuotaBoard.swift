import SwiftUI

/// One snapshot projection for the new dashboard layouts and the compact popover.
/// Only accepted, displayable windows enter the meters. History and setup have
/// their own views. A local focus key never writes the menu-bar selection.
struct QuotaBoard {
    struct Service: Identifiable {
        let id: QuotaProviderID
        let name: String
        let source: LocalizedStringKey
        let reportedAt: Date
        let cached: Bool
        let windows: [Reading]
        let credits: Int?
        let plan: String?

        func window(_ kind: QuotaWindowKind) -> Reading? {
            windows.first { $0.window.kind == kind }
        }
    }

    struct Reading: Identifiable {
        struct ID: Hashable {
            let provider: QuotaProviderID
            let bucket: String
            let kind: QuotaWindowKind
        }
        let id: ID
        let window: QuotaWindowSnapshot
        let trend: QuotaTrend?
        let cached: Bool
        var remaining: Double { window.preciseRemainingPercent }
        var label: LocalizedStringKey { window.kind == .fiveHour ? "interface.fiveHours" : "quota.weeklyShort" }
    }

    let services: [Service]
    let language: LanguagePreference
    let now: Date
    let timeZone: TimeZone
    let style: InterfaceStyle

    var readings: [Reading] { services.flatMap(\.windows) }
    func focused(_ id: Reading.ID?) -> Reading? {
        let values = readings
        return values.first { $0.id == id } ?? values.first
    }

    func service(_ id: QuotaProviderID) -> Service? { services.first { $0.id == id } }

    static func service(snapshot: QuotaSnapshot, bucket: QuotaBucketSnapshot, reportedAt: Date,
                        source: LocalizedStringKey, cached: Bool, trends: [QuotaWindowKind: QuotaTrend]) -> Service? {
        let provider = snapshot.provider
        let windows = QuotaWindowKind.allCases.compactMap { kind -> Reading? in
            guard let window = bucket.window(kind) else { return nil }
            return Reading(id: .init(provider: provider, bucket: bucket.limitID, kind: kind),
                           window: window, trend: cached ? nil : trends[kind], cached: cached)
        }
        guard !windows.isEmpty else { return nil }
        let title = bucket.limitID == snapshot.defaultLimitID
            ? provider.displayName : provider.displayName + " · " + snapshot.displayName(for: bucket)
        return Service(id: provider, name: title, source: source, reportedAt: reportedAt, cached: cached,
                       windows: windows, credits: provider == .codex ? snapshot.resetCreditsAvailableCount : nil,
                       plan: bucket.planType)
    }

    @MainActor static func current(store: AppStore, popover: Bool, now: Date,
                                   timeZone: TimeZone, style: InterfaceStyle) -> Self {
        let services = store.preferences.enabledProviders.compactMap { provider -> Service? in
            guard let snapshot = store.providerSnapshot(for: provider) else { return nil }
            switch provider {
            case .codex:
                guard store.preferences.hasChosenIdentityMode,
                      let bucket = popover ? store.viewedBucket : snapshot.firstAvailableBucket else { return nil }
                return service(snapshot: snapshot, bucket: bucket, reportedAt: snapshot.fetchedAt,
                               source: "providers.codexSource", cached: store.viewedStatusPresentation.usesCachedData,
                               trends: store.quotaTrends(for: bucket))
            case .claude:
                let claude = store.claudeStore
                guard let bucket = snapshot.defaultBucket else { return nil }
                return service(snapshot: snapshot, bucket: bucket,
                               reportedAt: claude.reportedAt ?? snapshot.fetchedAt,
                               source: claude.source?.localizedKey ?? "claude.source.waiting",
                               cached: store.providerStatusPresentation(for: .claude).usesCachedData,
                               trends: claude.quotaTrends)
            }
        }
        return Self(services: services, language: store.preferences.language, now: now,
                    timeZone: timeZone, style: style)
    }

    /// A low model limit may be more restrictive than the shared allowance.
    /// Always pair the percentage with its owner, never promote a cached limit.
    static func modelWarning(in models: [Service]) -> (name: String, reading: Reading)? {
        var result: (name: String, reading: Reading)?
        for model in models where !model.cached {
            for reading in model.windows {
                let level = QuotaLevel(preciseRemainingPercent: reading.remaining)
                guard level == .warning || level == .critical,
                      reading.remaining < (result?.reading.remaining ?? .infinity) else { continue }
                result = (model.name, reading)
            }
        }
        return result
    }

    func text(_ key: String, _ arguments: [CVarArg] = []) -> String {
        StatusAccessibilityString.localized(key, arguments: arguments, language: language, bundle: .main)
    }

    func percent(_ reading: Reading) -> String {
        QuotaFormatting.percent(precise: reading.remaining, language: language)
    }

    func reset(_ reading: Reading) -> QuotaResetPresentation {
        QuotaResetPresentation(resetsAt: reading.window.resetsAt, now: now, language: language, timeZone: timeZone)
    }

    private var clock: Date.FormatStyle {
        var format = Date.FormatStyle().hour().minute().locale(language.locale)
        format.timeZone = timeZone
        return format
    }

    private func sameDay(_ date: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.isDate(date, inSameDayAs: now)
    }

    func shortReset(_ reading: Reading, labelled: Bool = false) -> String {
        guard let reset = reading.window.resetsAt else { return "—" }
        let time = sameDay(reset) ? text("interface.today %@", [reset.formatted(clock)])
            : reset.formatted(clock.month(.abbreviated).day())
        return labelled ? text("interface.resets %@", [time]) : time
    }

    func stamp(_ service: Service) -> String {
        let date = service.reportedAt
        let value = sameDay(date) ? date.formatted(clock) : date.formatted(clock.month(.abbreviated).day())
        return text(service.id == .codex ? "interface.updated %@" : "interface.reported %@", [value])
    }

    func headingDate() -> String {
        var format = Date.FormatStyle().month(.abbreviated).day().weekday(.abbreviated).locale(language.locale)
        format.timeZone = timeZone
        return now.formatted(format)
    }
}
