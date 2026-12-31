import SwiftUI
import XCTest
@testable import Codex94

@MainActor
final class InterfaceThemeTests: XCTestCase {
    func testCrossItemMouseUpCompletesDismissalButTheNextPressReopens() {
        let session = QuotaPopoverSession()
        var opens = 0
        for item in [QuotaProviderID.codex, .claude] {
            let before = opens
            session.willClose(dismissingItem: item)
            session.toggleDuringClose(from: item) { opens += 1 }
            session.didClose()
            XCTAssertEqual(opens, before, "The same click must not reopen the other provider's panel")

            session.willClose(dismissingItem: item)
            session.toggleDuringClose(from: item) { XCTFail("Unexpected first mouse-up") }
            session.toggleDuringClose(from: item) { opens += 1 }
            session.didClose()
            XCTAssertEqual(opens, before + 1)

            session.willClose()
            session.toggleDuringClose(from: item) { opens += 1 }
            session.didClose()
            XCTAssertEqual(opens, before + 2, "An explicit close has no pending mouse-up")
        }
        session.willClose(dismissingItem: .codex)
        session.toggleDuringClose(from: .claude) { opens += 1 }
        session.didClose()
        XCTAssertEqual(opens, 5, "A different item is a new click")
    }

    func testTrendAxisKeepsMinuteLabelsDistinctAndIncludesBothEnds() {
        let end = Date(timeIntervalSince1970: 1_900_000_000)
        for span in [60.0, 89, 119, 120, 179, 180, 1_850] {
            let marks = QuotaTrendChart.timeMarks(endingAt: end, span: span)
            XCTAssertEqual(marks.first, end.addingTimeInterval(-span))
            XCTAssertEqual(marks.last, end)
            XCTAssertLessThanOrEqual(marks.count, 4)
            for (left, right) in zip(marks, marks.dropFirst()) {
                XCTAssertGreaterThanOrEqual(right.timeIntervalSince(left), 60)
            }
        }
    }

    func testPopoverCloseConsumesOneReopenAfterResetAndHonorsCancellation() {
        let session = QuotaPopoverSession()
        var opened: [Int] = []
        let open: @MainActor () -> Void = { opened.append(session.presentation) }
        session.willClose()
        session.toggleDuringClose(open)
        XCTAssertTrue(session.isClosing)
        XCTAssertTrue(opened.isEmpty)
        session.didClose()
        XCTAssertFalse(session.isClosing)
        XCTAssertEqual(opened, [1])

        session.willClose()
        session.toggleDuringClose(open)
        session.toggleDuringClose(open)
        session.didClose()
        session.willClose()
        session.toggleDuringClose(open)
        session.cancelReopen()
        session.didClose()
        session.willClose()
        session.didClose()
        XCTAssertEqual(opened, [1])
        XCTAssertEqual(session.presentation, 4)
    }

    func testClassicDefaultsLegacyAppearanceAndIndependentOverrides() throws {
        let suite = "Codex94ThemeTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("terminalDark", forKey: "theme")
        defaults.set(["critical": "A45678"], forKey: "statusAccentOverrides.v1")
        defaults.set("ringOnly", forKey: "menuBarLayout.v1")
        defaults.set(try JSONEncoder().encode(MenuBarQuotaSelection.defaultBucket(.weekly)),
                     forKey: "menuBarQuotaSelection.v2")
        let prefs = PreferencesStore(defaults: defaults)
        XCTAssertEqual(prefs.interfaceTheme, .classic)
        XCTAssertNil(prefs.popoverTheme)
        XCTAssertEqual(prefs.resolvedPopoverTheme, .classic)
        // Legacy initialization re-encodes the menu selection. Compare its
        // decoded value, then verify that selecting a style never writes it.
        XCTAssertEqual(prefs.menuBarQuotaSelection, .defaultBucket(.weekly))
        XCTAssertNil(defaults.object(forKey: "interfaceTheme.v1"))
        XCTAssertNil(defaults.object(forKey: "popoverTheme.v1"))
        XCTAssertEqual(InterfaceTheme.allCases.map(\.rawValue), ["classic", "grove", "nightfall", "ledger", "glacier", "orbit"])
        for theme in InterfaceTheme.allCases {
            let selection = try XCTUnwrap(defaults.data(forKey: "menuBarQuotaSelection.v2"))
            prefs.interfaceTheme = theme
            XCTAssertEqual(prefs.resolvedPopoverTheme, theme)
            prefs.popoverTheme = .glacier
            XCTAssertEqual(defaults.data(forKey: "menuBarQuotaSelection.v2"), selection)
            let saved = PreferencesStore(defaults: defaults)
            XCTAssertEqual(saved.interfaceTheme, theme)
            XCTAssertEqual(saved.resolvedPopoverTheme, .glacier)
            XCTAssertEqual(saved.theme, .terminalDark)
            XCTAssertEqual(saved.statusAccentOverrides[.critical]?.hex, "A45678")
            XCTAssertEqual(saved.menuBarLayout, .ringOnly)
            XCTAssertEqual(saved.menuBarQuotaSelection, .defaultBucket(.weekly))
            prefs.popoverTheme = nil
            XCTAssertNil(defaults.object(forKey: "popoverTheme.v1"))
        }
        prefs.popoverTheme = .classic
        prefs.restoreDefaultColors()
        XCTAssertEqual(prefs.interfaceTheme, .orbit)
        XCTAssertEqual(prefs.resolvedPopoverTheme, .classic)
        defaults.set("not-a-theme", forKey: "interfaceTheme.v1")
        defaults.set(3, forKey: "popoverTheme.v1")
        let invalid = PreferencesStore(defaults: defaults)
        XCTAssertEqual(invalid.interfaceTheme, .classic)
        XCTAssertNil(invalid.popoverTheme)
        XCTAssertEqual(invalid.theme, .terminalDark)
    }

    func testMotionAccessibilityAndStatusBoundaries() {
        XCTAssertNotNil(InterfaceTheme.transition(reduceMotion: false))
        XCTAssertNil(InterfaceTheme.transition(reduceMotion: true))
        let choices = StatusAccentOverrides(storedValue: [
            "healthy": "168374", "warning": "B56218", "critical": "CA2733", "error": "AC1010"
        ])
        for theme in InterfaceTheme.allCases where theme != .classic {
            for mode in [ColorScheme.dark, .light] {
                let style = InterfaceStyle(theme, scheme: mode, overrides: choices)
                XCTAssertEqual(style.meter(50), choices[.healthy]?.color)
                XCTAssertEqual(style.meter(49.9), choices[.warning]?.color)
                XCTAssertEqual(style.meter(20), choices[.warning]?.color)
                XCTAssertEqual(style.meter(19.9), choices[.critical]?.color)
                XCTAssertEqual(style.numeral(19.9), style.ink)
                let increased = InterfaceStyle(theme, scheme: mode, highContrast: true)
                XCTAssertEqual(increased.ink, increased.muted)
                XCTAssertEqual(increased.numeral(100), increased.ink)
            }
        }
    }

    func testWindowIdentityMissingDataCacheAndForecastRange() throws {
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let reset = now.addingTimeInterval(9000)
        func sample(_ percent: Int, _ minutes: Double) -> QuotaSnapshot {
            let window = QuotaWindowSnapshot(kind: .fiveHour, usedPercent: 100 - percent,
                                             windowMinutes: 300, resetsAt: reset)
            return QuotaSnapshot(buckets: [.init(limitID: "default", limitName: nil, planType: nil, windows: [window])],
                                 defaultLimitID: "default", fetchedAt: now.addingTimeInterval(minutes * 60),
                                 account: nil, codex: nil, resetCreditsAvailableCount: 0)
        }
        var history = QuotaPaceHistory()
        history.observe(sample(78, -30))
        history.observe(sample(73, -15))
        let last = sample(68, 0)
        history.observe(last)
        let bucket = try XCTUnwrap(last.defaultBucket)
        let trends = history.trends(for: bucket)
        let trend = try XCTUnwrap(trends[.fiveHour])
        XCTAssertEqual(QuotaTrendChart.domain(trend), 65...80)
        XCTAssertEqual(trend.estimate(at: now)?.pointsPerHour, 20)
        XCTAssertNil(trend.estimate(at: now.addingTimeInterval(600)))
        let primary = try XCTUnwrap(QuotaBoard.service(snapshot: last, bucket: bucket, reportedAt: now,
                                                     source: "providers.codexSource", cached: true, trends: trends))
        XCTAssertEqual(primary.credits, 0)
        XCTAssertNil(primary.window(.weekly))
        XCTAssertNil(primary.window(.fiveHour)?.trend)
        let weekly = try XCTUnwrap(QuotaWindowSnapshot(kind: .weekly, fractionalUsedPercent: 24.5,
                                                        windowMinutes: 10_080, resetsAt: nil))
        let onlyWeek = QuotaBucketSnapshot(limitID: "default", limitName: nil, planType: nil, windows: [weekly])
        let report = QuotaSnapshot(buckets: [onlyWeek], defaultLimitID: "default", fetchedAt: now, account: nil,
                                   codex: nil, resetCreditsAvailableCount: 9, provider: .claude)
        let secondary = try XCTUnwrap(QuotaBoard.service(snapshot: report, bucket: onlyWeek, reportedAt: now,
                                                       source: "claude.source.localCache", cached: false, trends: [:]))
        let board = QuotaBoard(services: [primary, secondary], language: .english, now: now,
                               timeZone: .gmt, style: InterfaceStyle(.nightfall, scheme: .dark))
        XCTAssertEqual(board.readings.count, 2)
        XCTAssertNil(secondary.credits)
        let value = try XCTUnwrap(secondary.window(.weekly))
        XCTAssertEqual(board.percent(value), "75.5%")
        XCTAssertEqual(board.shortReset(value), "—")
        XCTAssertEqual(board.focused(value.id)?.id.provider, .claude)
        let disappeared = QuotaBoard.Reading.ID(provider: .claude, bucket: "old", kind: .weekly)
        XCTAssertEqual(board.focused(disappeared)?.id.provider, .codex)
    }
}

extension InterfaceThemeTests {
    func testCollapsedModelWarningKeepsExactOwnerAndIgnoresCachedAndHealthyLimits() throws {
        let date = Date(timeIntervalSince1970: 1_900_000_000)
        func model(_ provider: QuotaProviderID, _ name: String, _ used: Double, cached: Bool = false) throws -> QuotaBoard.Service {
            let window = try XCTUnwrap(QuotaWindowSnapshot(kind: .weekly, fractionalUsedPercent: used,
                                                          windowMinutes: 10_080, resetsAt: nil))
            let bucket = QuotaBucketSnapshot(limitID: name, limitName: name, planType: nil, windows: [window])
            let snapshot = QuotaSnapshot(buckets: [bucket], defaultLimitID: "default", fetchedAt: date,
                                         account: nil, codex: nil, provider: provider)
            return try XCTUnwrap(QuotaBoard.service(snapshot: snapshot, bucket: bucket, reportedAt: date,
                                                    source: "providers.codexSource", cached: cached, trends: [:]))
        }
        let healthy = try model(.codex, "First", 50)
        let stale = try model(.claude, "Cached", 100, cached: true)
        XCTAssertNil(QuotaBoard.modelWarning(in: [healthy, stale]))
        let warning = try model(.codex, "Spark", 50.1)
        let critical = try model(.claude, "Fable", 83.5)
        let lowest = try XCTUnwrap(QuotaBoard.modelWarning(in: [healthy, stale, warning, critical]))
        XCTAssertEqual(lowest.name, "Claude · Fable")
        XCTAssertEqual(lowest.reading.remaining, 16.5)
        XCTAssertEqual(lowest.reading.id.kind, .weekly)
        XCTAssertEqual(QuotaBoard.modelWarning(in: [warning])?.name, "Codex · Spark")
    }
}
