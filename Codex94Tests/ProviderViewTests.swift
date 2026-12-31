import AppKit
import SwiftUI
import XCTest
@testable import Codex94

@MainActor
final class ProviderViewTests: XCTestCase {
    private let reportedAt = Date(timeIntervalSince1970: 1_900_000_000)

    func testFirstRunGuidanceMatchesNavigationAndAllowsClaudeWithoutCodexConsent() async throws {
        let directory = try temporaryDirectory()
        let fixture = try makeFixture(directory: directory)
        defer { fixture.cleanUp() }
        fixture.preferences.hasChosenIdentityMode = false
        fixture.preferences.claudeCLIUsageEnabled = false
        fixture.store.start()
        for language in [LanguagePreference.english, .simplifiedChinese] {
            fixture.preferences.language = language
            func string(_ key: String) -> String {
                StatusAccessibilityString.localized(key, language: language, bundle: .main)
            }
            let path = string("command.dashboard") + " → " + string("dashboard.connection")
            XCTAssertTrue(string("identity.getStarted").contains(path))
            XCTAssertTrue(string("identity.openServices").contains(string("dashboard.providers")))
            let size = try render(
                QuotaPopoverView(store: fixture.store, openDashboard: { _ in XCTFail("Unexpected navigation") },
                                 quit: { XCTFail("Unexpected quit") }),
                width: 500, dark: false, language: language,
                name: "first-run-\(language.rawValue)", output: directory
            )
            XCTAssertLessThan(size.height, QuotaPopoverLayout.maximumProviderViewportHeight)
            _ = try render(
                ConnectionSettingsView(store: fixture.store, chooseCodex: { XCTFail("Unexpected file picker") },
                                       clearManualCodex: { XCTFail("Unexpected path change") })
                    .frame(height: 600),
                width: 740, dark: false, language: language,
                name: "first-connection-\(language.rawValue)", output: directory
            )
            XCTAssertFalse(fixture.preferences.hasChosenIdentityMode)
        }
        fixture.store.setMonitoringEnabled(true, for: .claude)
        fixture.store.setMonitoringEnabled(false, for: .codex)
        XCTAssertTrue(fixture.claude.isEnabled)
        XCTAssertFalse(fixture.preferences.hasChosenIdentityMode)
        XCTAssertFalse(fixture.preferences.claudeCLIUsageEnabled)
        let codexCalls = await fixture.codexFetcher.calls
        let claudeCalls = await fixture.claudeFetcher.calls
        XCTAssertEqual(codexCalls, 0)
        XCTAssertEqual(claudeCalls, 0)
    }

    func testFirstConnectionChoiceRequestsExactlyTheModeClickedIncludingTheDefault() async throws {
        for mode in [IdentityMode.quotaAndAccount, .quotaOnly] {
            let directory = try temporaryDirectory()
            let fixture = try makeFixture(directory: directory, allowsCodexSetupFetch: true)
            defer { fixture.cleanUp() }
            fixture.preferences.hasChosenIdentityMode = false
            fixture.preferences.identityMode = .quotaAndAccount
            fixture.store.start()
            let host = FirstMouseHostingView(rootView: CodexIdentityChoices(store: fixture.store)
                .frame(width: 480).environment(\.locale, LanguagePreference.english.locale))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 200),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.setContentSize(host.fittingSize)
            window.orderFront(nil)
            defer { window.orderOut(nil) }
            settle()
            let before = await fixture.codexFetcher.requestedModes
            XCTAssertTrue(before.isEmpty)
            XCTAssertFalse(fixture.preferences.hasChosenIdentityMode)
            // These are the two equal-height production choices shared with
            // the popover. Target the middle of the requested row.
            let upper = mode == .quotaAndAccount
            let y = host.bounds.height * (upper == host.isFlipped ? 0.25 : 0.75)
            try click(at: NSPoint(x: host.bounds.midX, y: y), in: host)
            settle()
            let deadline = Date().addingTimeInterval(5)
            while fixture.store.isRefreshing, Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertTrue(fixture.preferences.hasChosenIdentityMode)
            XCTAssertEqual(fixture.preferences.identityMode, mode)
            let after = await fixture.codexFetcher.requestedModes
            XCTAssertEqual(after, [mode])
        }
    }

    func testPaceAndCompatibilityGuidanceAreLocalizedAndFitBothSurfaces() throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        var history = QuotaPaceHistory()
        var trend: QuotaTrend?
        for index in 0...2 {
            let window = QuotaWindowSnapshot(kind: .weekly, usedPercent: 70 + 10 * index, windowMinutes: 10_080,
                                             resetsAt: reportedAt.addingTimeInterval(index == 1 ? 4_999 : 5_000))
            let bucket = QuotaBucketSnapshot(limitID: "main", limitName: nil, planType: nil, windows: [window])
            history.observe(.init(buckets: [bucket], defaultLimitID: bucket.limitID,
                                  fetchedAt: reportedAt.addingTimeInterval(300 * Double(index)),
                                  account: nil, codex: nil))
            trend = history.trends(for: bucket)[.weekly]
        }
        let series = try XCTUnwrap(trend)
        let now = reportedAt.addingTimeInterval(600)
        let estimate = try XCTUnwrap(series.estimate(at: now))
        for language in [LanguagePreference.english, .simplifiedChinese] {
            let chinese = language == .simplifiedChinese
            for key in ["claude.health.formatHelp",
                        ConnectionIssue.malformedResponse.localizationKey, "pace.help", "pace.collecting"] {
                XCTAssertNotEqual(StatusAccessibilityString.localized(key, language: language, bundle: .main), key)
            }
            for compact in [false, true] {
                let view = QuotaPaceView(trend: series, kind: .weekly, now: now, language: language,
                                         palette: .resolve(.system, scheme: .light), compact: compact)
                let collecting = try XCTUnwrap(view.explanation(for: .collecting(count: 2, minutes: 5)))
                XCTAssertTrue(collecting.contains("2") && collecting.contains("5"))
                XCTAssertTrue(collecting.contains(chinese ? "分钟" : "min"))
                XCTAssertNil(view.explanation(for: .ready(estimate)))
                for reason in [QuotaTrend.Assessment.stale, .noDecline, .oneDecline, .smallDecline,
                               .clockMismatch, .waitingForUpdate, .waitingForResetReport, .empty] {
                    let description = try XCTUnwrap(view.explanation(for: reason))
                    XCTAssertFalse(description.hasPrefix("pace."))
                    XCTAssertFalse(description.isEmpty)
                }
                let waiting = QuotaPaceView(trend: series, kind: .weekly, now: now.addingTimeInterval(600),
                                            language: language, palette: .resolve(.system, scheme: .light),
                                            compact: compact)
                let waitingWidth: CGFloat = compact ? 400 : 190
                let waitingSize = try render(waiting, width: waitingWidth, dark: false, language: language,
                                             name: "stale-pace-\(compact)-\(language.rawValue)", output: directory)
                XCTAssertLessThanOrEqual(waitingSize.width, waitingWidth + 1)
                XCTAssertGreaterThan(waitingSize.height, 6)
                XCTAssertEqual(view.outlook(estimate), chinese ? "预计约 5 分钟后用尽" : "May run out in about 5 minutes")
                XCTAssertTrue(view.rateText(estimate).contains("120"))
                let width: CGFloat = compact ? 400 : 190
                let size = try render(view, width: width, dark: false, language: language,
                                      name: "pace-\(compact)-\(language.rawValue)", output: directory)
                XCTAssertLessThanOrEqual(size.width, width + 1)
                XCTAssertLessThan(size.height, compact ? 55 : 170)
            }
        }
    }

    func testCombinedPopoverCollapsesOnlyIdenticalSamplingHints() throws {
        let snap = try claudeSnapshot()
        var history = QuotaPaceHistory()
        history.observe(snap)
        let trends = history.trends(for: snap.defaultBucket)
        let first = try XCTUnwrap(trends[.fiveHour])
        let second = try XCTUnwrap(trends[.weekly])
        let sampling = first.assessment(at: reportedAt)
        XCTAssertEqual(sampling, .collecting(count: 1, minutes: 0))
        var view = QuotaPaceView(trend: first, kind: .fiveHour, now: reportedAt, language: .english,
                                 palette: .resolve(.system, scheme: .light), compact: true)
        XCTAssertNotNil(view.explanation(for: sampling))
        view.followingTrend = second
        XCTAssertNil(view.explanation(for: sampling))
        XCTAssertNotNil(view.explanation(for: .collecting(count: 2, minutes: 5)))
        XCTAssertNotNil(view.explanation(for: .waitingForResetReport))
    }

    func testRereadAcknowledgementKeepsOriginalAgeAndExpires() throws {
        let original = try claudeSnapshot()
        for language in [LanguagePreference.english, .simplifiedChinese] {
            let now = reportedAt.addingTimeInterval(900)
            var value = card(snapshot: original, source: .localCache, now: now, language: language)
            value.style = .terminal
            value.lastManualCheckAt = now
            let age = try XCTUnwrap(value.reportAgeText)
            XCTAssertTrue(age.contains("15"))
            XCTAssertTrue(age.contains(language == .english ? "Checked local reports" : "已检查本地报告"))
            value.lastManualCheckAt = now.addingTimeInterval(-60)
            XCTAssertFalse(try XCTUnwrap(value.reportAgeText).contains(language == .english ? "Checked" : "已检查"))
            XCTAssertTrue(try XCTUnwrap(value.reportAgeText).contains("15"))
        }
    }

    func testClaudeCardKeepsSourceReportTimeWhenTheViewRendersLater() throws {
        let snapshot = try claudeSnapshot()
        let first = card(snapshot: snapshot, source: .statusline, now: reportedAt.addingTimeInterval(10))
        let later = card(snapshot: snapshot, source: .statusline, now: reportedAt.addingTimeInterval(500))
        XCTAssertEqual(first.sourceTimeText, later.sourceTimeText,
                       "Rendering or reading the same report must not label it freshly updated")
        XCTAssertTrue(first.sourceTimeText.hasPrefix("Local report: "))
        let empty = card(snapshot: nil, source: nil, now: reportedAt)
        XCTAssertEqual(empty.sourceTimeText, "No quota report yet")
        XCTAssertEqual(snapshot.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 95.4)
    }

    func testPassiveWaitingDoesNotImplyCLIActivityOrLoginFailure() {
        for issue in [ClaudeQuotaIssue.setupRequired, .noData, .loginRequired, .timedOut] {
            var content = card(snapshot: nil, source: nil, now: reportedAt, issue: issue)
            XCTAssertEqual(content.badge, .none)
            XCTAssertNil(content.statusKey)
            XCTAssertEqual(content.refreshTitleKey, "claude.passive.reread")
            XCTAssertEqual(content.emptyStateKey, "claude.localCache.absent",
                           "Without a cache or a status-line connection the card explains how data appears")
            content.statuslineSetupState = .installed
            XCTAssertEqual(content.emptyStateKey, "claude.passive.waiting")
            content.statuslineSetupState = .notInstalled
            content.localCacheState = .invalid
            XCTAssertEqual(content.emptyStateKey, "claude.localCache.absent",
                           "A state file without usage data still needs the /usage instruction")
            content.localCacheState = .valid
            XCTAssertEqual(content.emptyStateKey, "claude.passive.waiting")
        }
        var cli = card(snapshot: nil, source: nil, now: reportedAt, issue: .loginRequired)
        cli.isCLIUsageEnabled = true
        XCTAssertEqual(cli.badge, .unavailable)
        XCTAssertEqual(cli.statusKey, "claude.issue.loginRequired")
        XCTAssertEqual(cli.refreshTitleKey, "claude.refresh")
    }

    func testLocalCacheSourceLabelsItsFetchTimeAndListsModelLimits() throws {
        let report = ClaudeQuotaReport(
            source: .localCache, reportedAt: reportedAt, receivedAt: reportedAt.addingTimeInterval(5),
            windows: [ClaudeQuotaWindow(kind: .fiveHour, usedPercentage: 4.6, resetsAt: reportedAt.addingTimeInterval(12_000)),
                      ClaudeQuotaWindow(kind: .weekly, usedPercentage: 47.5, resetsAt: reportedAt.addingTimeInterval(20_000))],
            modelLimits: [ClaudeQuotaModelLimit(modelName: "Fable", usedPercentage: 33,
                                                resetsAt: reportedAt.addingTimeInterval(20_000))]
        )
        let snapshot = try XCTUnwrap(report.snapshot(at: reportedAt))
        var content = card(snapshot: snapshot, source: .localCache, now: reportedAt.addingTimeInterval(60))
        content.localCacheState = .valid
        XCTAssertEqual(content.sourceTitleKey, "claude.source.localCache")
        XCTAssertTrue(content.sourceTimeText.hasPrefix("Claude Code fetched: "), content.sourceTimeText)
        XCTAssertEqual(content.badge, .none)
        XCTAssertNil(content.statusKey)
        XCTAssertEqual(content.refreshTitleKey, "claude.passive.reread")
        XCTAssertEqual(ProviderScopedLimit.limits(in: snapshot).map(\.name), ["Fable"])
        XCTAssertEqual(ProviderScopedLimit.limits(in: snapshot).first?.window.preciseRemainingPercent, 67)

        var stale = card(snapshot: snapshot, source: .localCache, now: reportedAt.addingTimeInterval(4_000), issue: .staleData)
        stale.localCacheState = .valid
        XCTAssertEqual(stale.badge, .stale)
        XCTAssertEqual(stale.statusKey, "claude.issue.staleData")

        // With the CLI option on, the store projects an automatic CLI failure onto
        // out-of-date passive data; the card names it while keeping the numbers.
        var staleLogin = card(snapshot: snapshot, source: .localCache, now: reportedAt.addingTimeInterval(4_000), issue: .loginRequired)
        staleLogin.isCLIUsageEnabled = true
        XCTAssertEqual(staleLogin.badge, .stale)
        XCTAssertEqual(staleLogin.statusKey, "claude.issue.loginRequired")
        XCTAssertEqual(staleLogin.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 95.4)
        let offLogin = card(snapshot: snapshot, source: .localCache, now: reportedAt.addingTimeInterval(4_000), issue: .loginRequired)
        XCTAssertNil(offLogin.statusKey, "Without the option a CLI failure never reaches the card")

        var unreadable = card(snapshot: nil, source: nil, now: reportedAt, issue: .localCacheUnreadable)
        unreadable.localCacheState = .unreadable
        XCTAssertEqual(unreadable.badge, .unavailable)
        XCTAssertEqual(unreadable.emptyStateKey, "claude.localCache.unreadable")
        XCTAssertNil(unreadable.statusKey, "The empty state already explains the unreadable cache")

        let oneShot = ClaudeQuotaCardContent(
            snapshot: snapshot, source: .localCache, reportedAt: snapshot.fetchedAt, issue: nil,
            isRefreshing: true, isEnabled: true, language: .english, now: reportedAt.addingTimeInterval(60),
            palette: .resolve(.system, scheme: .light), refresh: {}, openSetup: {},
            timeZone: TimeZone(secondsFromGMT: 0)!, localCacheState: .valid
        )
        XCTAssertEqual(oneShot.badge, .refreshing, "A one-time CLI read shows progress even with the option off")
        XCTAssertEqual(oneShot.statusKey, "claude.refreshing")

        let empty = card(snapshot: nil, source: nil, now: reportedAt)
        XCTAssertEqual(empty.sourceTitleKey, "claude.source.passive")
        var cli = card(snapshot: nil, source: nil, now: reportedAt)
        cli.isCLIUsageEnabled = true
        XCTAssertEqual(cli.emptyStateKey, "claude.quota.empty")
        for language in [LanguagePreference.english, .simplifiedChinese] {
            let localized = StatusAccessibilityString.localized("claude.sources.help", language: language, bundle: .main)
            XCTAssertFalse(localized.isEmpty)
            XCTAssertNotEqual(localized, "claude.sources.help", "Both languages must translate the sources help")
        }
    }

    func testLocalRereadHelpKeepsSourceTimeSeparateFromTheCLIOption() throws {
        let snapshot = try claudeSnapshot()
        let earlier = card(snapshot: snapshot, source: .localCache, now: reportedAt.addingTimeInterval(60))
        var later = card(snapshot: snapshot, source: .localCache, now: reportedAt.addingTimeInterval(500))
        XCTAssertEqual(earlier.sourceTimeText, later.sourceTimeText)
        XCTAssertEqual(later.refreshHelpKey, "claude.passive.reread.help")
        XCTAssertEqual(later.sourceTimeHelpKey, "claude.localCacheTime.help")
        later.isCLIUsageEnabled = true
        XCTAssertEqual(later.refreshHelpKey, "claude.cliUsage.regularRefresh.help")
        XCTAssertEqual(later.sourceTimeText, earlier.sourceTimeText,
                       "Permission to run a future CLI read cannot relabel the source of existing data")
        XCTAssertEqual(later.sourceTimeHelpKey, "claude.localCacheTime.help")
        XCTAssertNil(card(snapshot: snapshot, source: .cliUsage, now: reportedAt).sourceTimeHelpKey)
    }

    func testClaudeMenuReportAgeUsesAcceptedTimeWithoutDuplicatingTheAbsoluteLine() throws {
        let snapshot = try claudeSnapshot()
        let history = try historicalReport(at: reportedAt.addingTimeInterval(30 * 86_400))
        for language in [LanguagePreference.english, .simplifiedChinese] {
            func current(at date: Date) -> ClaudeQuotaCardContent {
                ClaudeQuotaCardContent(
                    snapshot: snapshot, source: .localCache, reportedAt: reportedAt, issue: nil,
                    isRefreshing: false, isEnabled: true, language: language, now: date,
                    palette: .resolve(.system, scheme: .light), refresh: {}, openSetup: {},
                    timeZone: TimeZone(secondsFromGMT: 0)!, style: .terminal
                )
            }
            let first = current(at: reportedAt.addingTimeInterval(125))
            let later = current(at: reportedAt.addingTimeInterval(245))
            XCTAssertEqual(first.sourceTimeText, later.sourceTimeText,
                           "The local reread/render time must not replace the source's timestamp")
            XCTAssertEqual(first.reportAgeText, language == .english ? "Last report: 2 minutes ago" : "上次报告：2 分钟前")
            XCTAssertEqual(later.reportAgeText, language == .english ? "Last report: 4 minutes ago" : "上次报告：4 分钟前")
            XCTAssertFalse(first.sourceTimeText.contains(language == .english ? "ago" : "前"))
            let rollback = current(at: reportedAt.addingTimeInterval(-60))
            XCTAssertEqual(rollback.reportAgeText, language == .english ? "Last report: Age unavailable" : "上次报告：无法确定距今时间")

            var historic = ClaudeQuotaCardContent(
                snapshot: nil, source: .statusline, reportedAt: reportedAt.addingTimeInterval(29 * 86_400), issue: .sourceChanged,
                isRefreshing: false, isEnabled: true, language: language, now: reportedAt.addingTimeInterval(30 * 86_400),
                palette: .resolve(.system, scheme: .light), refresh: {}, openSetup: {},
                timeZone: TimeZone(secondsFromGMT: 0)!, passiveReportNeedsConfirmation: true,
                style: .terminal, historicalReport: history
            )
            XCTAssertEqual(historic.sourceTimeText, first.sourceTimeText,
                           "A pending source cannot replace the accepted historical source or its time")
            XCTAssertEqual(historic.reportAgeText, language == .english ? "Last report: 30 days ago" : "上次报告：30 天前")
            XCTAssertEqual(historic.statusKey, "claude.issue.sourceChanged")
            historic.style = .card
            XCTAssertNil(historic.reportAgeText, "Dashboard retains its existing inline historical age")
            XCTAssertTrue(historic.sourceTimeText.contains(language == .english ? "30 days ago" : "30 天前"))
        }
        var noReport = card(snapshot: nil, source: nil, now: reportedAt)
        noReport.style = .terminal
        XCTAssertNil(noReport.reportAgeText, "No report must not become a just-now observation")
    }

    func testClaudeMenuCurrentRowsRenderWithoutFiveHourCountdownAndKeepTheResetDate() throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let snapshot = try claudeSnapshot(used: 24.5)
        let originalReset = try XCTUnwrap(snapshot.defaultBucket?.window(.fiveHour)?.resetsAt)
        for language in [LanguagePreference.english, .simplifiedChinese] {
            for dark in [false, true] {
                let content = ClaudeQuotaCardContent(
                    snapshot: snapshot, source: .localCache, reportedAt: reportedAt, issue: nil,
                    isRefreshing: false, isEnabled: true, language: language, now: reportedAt.addingTimeInterval(125),
                    palette: .resolve(.system, scheme: dark ? .dark : .light),
                    refresh: { XCTFail("Rendering cannot start a read") },
                    openSetup: { XCTFail("Rendering cannot navigate") },
                    timeZone: TimeZone(secondsFromGMT: 0)!, compact: true, style: .terminal
                )
                XCTAssertEqual(content.snapshot?.defaultBucket?.window(.fiveHour)?.resetsAt, originalReset)
                XCTAssertNotNil(content.reportAgeText)
                let size = try render(content.padding(14), width: 500, dark: dark, language: language,
                                      name: "claude-menu-report-age-\(language.rawValue)-\(dark ? "dark" : "light")", output: directory)
                XCTAssertEqual(size.width, 500, accuracy: 1)
                XCTAssertLessThan(size.height, 330)
            }
        }
    }

    func testCurrentModelMetersRenderFilledBarsInBothSurfacesLanguagesAndAppearances() throws {
        let directory = try temporaryDirectory()
        print("CODEX94_MODEL_METER_RENDER_DIR=\(directory.path)")
        let report = ClaudeQuotaReport(
            source: .localCache, reportedAt: reportedAt, receivedAt: reportedAt,
            windows: [.init(kind: .weekly, usedPercentage: 100, resetsAt: reportedAt.addingTimeInterval(12_000))],
            modelLimits: [.init(modelName: "Fable", usedPercentage: 50.5,
                                resetsAt: reportedAt.addingTimeInterval(12_000))]
        )
        let snapshot = try XCTUnwrap(report.snapshot(at: reportedAt))
        for language in [LanguagePreference.english, .simplifiedChinese] {
            for dark in [false, true] {
                for style in [ProviderQuotaDisplayStyle.terminal, .card] {
                    let palette = Codex94Palette.resolve(.system, scheme: dark ? .dark : .light)
                    var content = ClaudeQuotaCardContent(
                        snapshot: snapshot, source: .localCache, reportedAt: reportedAt, issue: nil,
                        isRefreshing: false, isEnabled: true, language: language, now: reportedAt,
                        palette: palette, refresh: { XCTFail("Rendering must not fetch") },
                        openSetup: { XCTFail("Rendering must not navigate") },
                        timeZone: TimeZone(secondsFromGMT: 0)!, compact: style == .terminal, style: style
                    )
                    content.modelLimitVisibility = style == .terminal ? .popover(showFable: true) : .all
                    let name = "current-model-\(style)-\(language.rawValue)-\(dark ? "dark" : "light")"
                    _ = try render(content.padding(style == .terminal ? 14 : 0), width: 500,
                                   dark: dark, language: language, name: name, output: directory)
                    let bitmap = try XCTUnwrap(NSBitmapImageRep(data: Data(
                        contentsOf: directory.appendingPathComponent(name + ".png"))))
                    let target = try XCTUnwrap(NSColor(palette.terminalAmber).usingColorSpace(.sRGB))
                    var maximumRowMatches = 0
                    for y in stride(from: 0, to: bitmap.pixelsHigh, by: 2) {
                        var matches = 0
                        for x in stride(from: 0, to: bitmap.pixelsWide, by: 2) {
                            guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                            // Native ProgressView shades its tint differently across macOS
                            // versions. Match its chromatic band, then require a wide fill;
                            // literal RGB equality would only find the percentage text.
                            if abs(pixel.hueComponent - target.hueComponent) < 0.04,
                               pixel.saturationComponent > 0.35,
                               pixel.brightnessComponent > 0.2,
                               pixel.alphaComponent > 0.8 { matches += 1 }
                        }
                        maximumRowMatches = max(maximumRowMatches, matches)
                    }
                    XCTAssertGreaterThan(Double(maximumRowMatches) / Double(bitmap.pixelsWide), 0.06,
                                         "\(name): the model's warning-colored filled bar must span a row; percentage text alone is insufficient")
                    XCTAssertEqual(try XCTUnwrap(ProviderScopedLimit.limits(in: snapshot).first)
                        .window.preciseRemainingPercent, 49.5, accuracy: 0.001)
                }
            }
        }
    }

    func testPopoverModelVisibilityMatchesOnlyTheExactFableIdentifier() {
        let identifiers = ["claude.model.fable", "claude.model.sonnet", "claude.model.fable-2",
                           "claude.model.fable-only", "codex.model.fable", "Fable", ""]
        XCTAssertEqual(identifiers.filter { ClaudeModelLimitVisibility.all.includes($0) }, identifiers)
        XCTAssertEqual(identifiers.filter { ClaudeModelLimitVisibility.popover(showFable: false).includes($0) }, [])
        XCTAssertEqual(identifiers.filter { ClaudeModelLimitVisibility.popover(showFable: true).includes($0) },
                       ["claude.model.fable"])
    }

    func testCurrentAndHistoricalModelVisibilityPreservesDashboardAndOriginalReports() throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let reset = reportedAt.addingTimeInterval(600)
        let fable = ClaudeQuotaModelLimit(modelName: "Fable", usedPercentage: 50.5, resetsAt: reset)
        let sonnet = ClaudeQuotaModelLimit(modelName: "Sonnet", usedPercentage: 0, resetsAt: reset)
        for historical in [false, true] {
            let now = reportedAt.addingTimeInterval(historical ? 1_200 : 10)
            func content(_ limits: [ClaudeQuotaModelLimit], style: ProviderQuotaDisplayStyle,
                         visibility: ClaudeModelLimitVisibility = .all) throws -> ClaudeQuotaCardContent {
                let report = ClaudeQuotaReport(
                    source: .localCache, reportedAt: reportedAt, receivedAt: reportedAt,
                    windows: [.init(kind: .fiveHour, usedPercentage: 24.5, resetsAt: reset),
                              .init(kind: .weekly, usedPercentage: 61.2, resetsAt: reset)],
                    modelLimits: limits
                )
                let snapshot = report.snapshot(at: now)
                let history: ClaudeQuotaHistoryPresentation?
                if historical {
                    history = try XCTUnwrap(ClaudeQuotaHistoryPresentation(report: report, at: now))
                } else {
                    history = nil
                }
                var result = ClaudeQuotaCardContent(
                    snapshot: snapshot, source: .localCache, reportedAt: reportedAt,
                    issue: historical ? .noData : nil, isRefreshing: false, isEnabled: true,
                    language: .english, now: now, palette: .resolve(.system, scheme: .light),
                    refresh: { XCTFail("Visibility must not request quota") },
                    openSetup: { XCTFail("Visibility must not navigate") },
                    timeZone: TimeZone(secondsFromGMT: 0)!, compact: style == .terminal,
                    style: style, localCacheState: .valid, historicalReport: history
                )
                XCTAssertEqual(result.modelLimitVisibility, .all, "Dashboard must keep all model rows by default")
                let originalTime = result.sourceTimeText
                result.modelLimitVisibility = visibility
                XCTAssertEqual(result.snapshot, snapshot)
                XCTAssertEqual(result.displayedHistory, history)
                XCTAssertEqual(result.sourceTimeText, originalTime)
                return result
            }
            func height(_ limits: [ClaudeQuotaModelLimit], style: ProviderQuotaDisplayStyle = .terminal,
                        visibility: ClaudeModelLimitVisibility = .all, name: String) throws -> CGFloat {
                try render(content(limits, style: style, visibility: visibility).padding(14),
                           width: 500, dark: false, language: .english,
                           name: "model-visibility-\(historical ? "history" : "current")-\(name)",
                           output: directory).height
            }
            let sharedOnly = try height([], name: "shared")
            let fableOnly = try height([fable], name: "fable")
            let hidden = try height([fable, sonnet], visibility: .popover(showFable: false), name: "off")
            let optedIn = try height([fable, sonnet], visibility: .popover(showFable: true), name: "on")
            let missingFable = try height([sonnet], visibility: .popover(showFable: true), name: "missing")
            XCTAssertEqual(hidden, sharedOnly, accuracy: 1,
                           "Default-off must remove the model section and its heading in both report states")
            XCTAssertEqual(optedIn, fableOnly, accuracy: 1, "Opting in must show Fable without showing other models")
            XCTAssertEqual(missingFable, sharedOnly, accuracy: 1, "Opting in cannot manufacture an unavailable Fable row")
            XCTAssertGreaterThan(optedIn, hidden)
            let dashboardAll = try height([fable, sonnet], style: .card, name: "dashboard-all")
            let dashboardFable = try height([fable], style: .card, name: "dashboard-fable")
            XCTAssertGreaterThan(dashboardAll, dashboardFable, "Dashboard must retain other reported models too")

            if historical {
                let full = try content([fable, sonnet], style: .card)
                let history = try XCTUnwrap(full.displayedHistory)
                var historyView = ClaudeQuotaHistoryView(
                    report: history, language: .english, palette: .resolve(.system, scheme: .light)
                )
                XCTAssertEqual(historyView.displayedModelLimits, [fable, sonnet])
                historyView.modelLimitVisibility = .popover(showFable: false)
                XCTAssertTrue(historyView.displayedModelLimits.isEmpty)
                historyView.modelLimitVisibility = .popover(showFable: true)
                XCTAssertEqual(historyView.displayedModelLimits, [fable])
                XCTAssertEqual(historyView.report, history, "The display policy must not rewrite the accepted report")
            }
        }
    }

    func testReadOnceBusyAndRetiringStatesDisableDuplicatesAndKeepTheirOwnProgress() {
        func content(refreshing: Bool = false, retiring: Bool = false, issue: ClaudeQuotaIssue? = nil) -> ClaudeReadOnceActionContent {
            ClaudeReadOnceActionContent(
                canRead: true, isRefreshing: refreshing, isRetiringCLI: retiring, regularCLIEnabled: false,
                issue: issue, lastReadAt: reportedAt, language: .english,
                readOnce: { XCTFail("Value presentation must not execute the action") },
                timeZone: TimeZone(secondsFromGMT: 0)!
            )
        }
        let idle = content()
        XCTAssertTrue(idle.canStartRead)
        XCTAssertNil(idle.progressKey)
        XCTAssertTrue(idle.lastReadText?.hasPrefix("Last CLI read: ") == true)
        let refreshing = content(refreshing: true, issue: .timedOut)
        XCTAssertFalse(refreshing.canStartRead)
        XCTAssertEqual(refreshing.progressKey, "claude.refreshing")
        XCTAssertNil(refreshing.resultIssueKey)
        XCTAssertNil(refreshing.lastReadText)
        for refreshing in [false, true] {
            let retiring = content(refreshing: refreshing, retiring: true, issue: .timedOut)
            XCTAssertFalse(retiring.canStartRead, "Retirement remains busy even after the read finishes")
            XCTAssertEqual(retiring.progressKey, "claude.cliUsage.stopping")
            XCTAssertNil(retiring.resultIssueKey)
            XCTAssertNil(retiring.lastReadText)
        }
        XCTAssertEqual(content(issue: .noData).resultIssueKey, "claude.cliUsage.readOnce.noData")
        XCTAssertEqual(content(issue: .timedOut).resultIssueKey, "claude.issue.timedOut")
    }

    func testReadOnceActionRendersSharedWarningProgressAndResultsWithoutExecutingActions() throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let states: [(String, Bool, Bool, Bool, ClaudeQuotaIssue?, Date?)] = [
            ("Idle", false, false, false, nil, nil),
            ("Reading", true, false, false, .timedOut, reportedAt),
            ("Stopping", false, true, false, nil, reportedAt),
            ("Failed", false, false, false, .timedOut, nil),
            ("Completed", false, false, false, nil, reportedAt),
            ("Background enabled", false, false, true, nil, reportedAt)
        ]
        for language in [LanguagePreference.english, .simplifiedChinese] {
            for dark in [false, true] {
                for compact in [false, true] {
                    let matrix = VStack(alignment: .leading, spacing: 20) {
                        ForEach(states.indices, id: \.self) { index in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(verbatim: states[index].0).font(.caption).foregroundStyle(.secondary)
                                ClaudeReadOnceActionContent(
                                    canRead: true, isRefreshing: states[index].1, isRetiringCLI: states[index].2,
                                    regularCLIEnabled: states[index].3, issue: states[index].4,
                                    lastReadAt: states[index].5, language: language,
                                    readOnce: { XCTFail("Rendering cannot invoke Claude") }, compact: compact,
                                    timeZone: TimeZone(secondsFromGMT: 0)!
                                )
                            }
                        }
                    }.padding(14)
                    let width: CGFloat = compact ? 500 : 400
                    let size = try render(matrix, width: width, dark: dark, language: language,
                                          name: "claude-read-once-\(compact ? "menu" : "settings")-\(language.rawValue)-\(dark ? "dark" : "light")",
                                          output: directory)
                    XCTAssertEqual(size.width, width, accuracy: 1)
                    XCTAssertLessThan(size.height, 1_500)
                }
            }
        }
    }

    func testClaudeAutoCaptionTracksTheResolvedWindowWithoutStartingRequests() async throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let state = directory.appendingPathComponent("auto-caption-state")
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        let fixture = try makeFixture(directory: state)
        defer { fixture.cleanUp() }
        fixture.preferences.claudeCLIUsageEnabled = false
        fixture.preferences.claudeMonitoringEnabled = true
        let cacheURL = try writeAutoCaptionCache(in: state, includeModel: true, includeFiveHour: true)
        fixture.claude.start()
        XCTAssertEqual(fixture.claude.source, .localCache)
        XCTAssertEqual(fixture.store.providerMenuBarQuota(for: .claude)?.bucket.limitID, "claude.model.fable")
        let picker = MenuBarQuotaPicker(store: fixture.store, provider: .claude)
        XCTAssertNil(MenuBarQuotaPicker(store: fixture.store).automaticSelectionText(),
                     "Codex's existing picker presentation remains unchanged")

        for language in [LanguagePreference.english, .simplifiedChinese] {
            fixture.preferences.language = language
            let text = try XCTUnwrap(picker.automaticSelectionText())
            XCTAssertTrue(text.contains("Claude · Fable"))
            XCTAssertTrue(text.hasSuffix(StatusAccessibilityString.localized(
                "quota.weeklyShort", language: language, bundle: .main
            )))
            for dark in [false, true] {
                let content = VStack(alignment: .leading, spacing: 18) {
                    ClaudeSourcesSummaryView(store: fixture.claude, language: language)
                    Divider()
                    ClaudeCLIUsageSettingsView(store: fixture.store)
                    Divider()
                    picker
                }
                .padding(18)
                .codex94Environment(fixture.preferences)
                _ = try render(content, width: 460, dark: dark, language: language,
                               name: "claude-read-help-auto-\(language.rawValue)-\(dark ? "dark" : "light")",
                               output: directory)
            }
        }

        fixture.store.setMenuBarQuotaSelection(.defaultBucket(.weekly), for: .claude)
        XCTAssertNil(picker.automaticSelectionText(), "A manual choice already names its selected window")
        fixture.store.setMenuBarQuotaSelection(.automatic, for: .claude)
        fixture.preferences.codexMonitoringEnabled = false
        XCTAssertTrue(try XCTUnwrap(picker.automaticSelectionText()).contains("Fable"),
                      "The same hint works when Claude is the only enabled service")

        // A valid changed payload can retain its original fetch time. The atomic
        // rewrite changes its file stamp without inventing a future report.
        _ = try writeAutoCaptionCache(in: state, includeModel: false, includeFiveHour: false)
        fixture.claude.refresh(trigger: .manual)
        XCTAssertEqual(fixture.store.providerMenuBarQuota(for: .claude)?.window.kind, .weekly)
        XCTAssertEqual(fixture.store.providerMenuBarQuota(for: .claude)?.bucket.limitID, "claude")
        let weeklyOnly = try XCTUnwrap(picker.automaticSelectionText())
        XCTAssertTrue(weeklyOnly.contains("Claude"))
        XCTAssertFalse(weeklyOnly.contains("Fable"), "Removing a model cannot leave its name in the Auto hint")

        try FileManager.default.removeItem(at: cacheURL)
        fixture.claude.refresh(trigger: .manual)
        XCTAssertEqual(picker.automaticSelectionText(), StatusAccessibilityString.localized(
            "claude.autoSelection.unavailable", language: fixture.preferences.language, bundle: .main
        ))
        let claudeCalls = await fixture.claudeFetcher.calls
        let codexCalls = await fixture.codexFetcher.calls
        XCTAssertEqual(claudeCalls, 0)
        XCTAssertEqual(codexCalls, 0)
        XCTAssertFalse(fixture.preferences.claudeCLIUsageEnabled)
    }

    private func writeAutoCaptionCache(in directory: URL, includeModel: Bool,
                                       includeFiveHour: Bool, modelCount: Int = 1) throws -> URL {
        let cacheDirectory = directory.appendingPathComponent("claude-state")
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        let formatter = ISO8601DateFormatter()
        let reset = formatter.string(from: reportedAt.addingTimeInterval(20_000))
        var utilization: [String: Any] = ["seven_day": ["utilization": 40, "resets_at": reset]]
        if includeFiveHour { utilization["five_hour"] = ["utilization": 20, "resets_at": reset] }
        if includeModel {
            utilization["limits"] = (0..<modelCount).map { index in
                ["kind": "weekly_scoped", "percent": 90, "resets_at": reset,
                 "scope": ["model": ["display_name": index == 0 ? "Fable" : "Synthetic model \(index)"]]] as [String: Any]
            }
        }
        let bytes = try JSONSerialization.data(withJSONObject: ["cachedUsageUtilization": [
            "fetchedAtMs": Int(reportedAt.timeIntervalSince1970 * 1_000),
            "accountUuid": "00000000-0000-0000-0000-000000000111", "utilization": utilization
        ]])
        let url = cacheDirectory.appendingPathComponent(".claude.json")
        try bytes.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return url
    }

    func testUnverifiedAndExpiredPassiveReportsKeepTheirOwnTimeAndUnknownWindows() throws {
        let snapshot = try claudeSnapshot()
        let original = card(snapshot: snapshot, source: .statusline, now: reportedAt)
        var pending = card(snapshot: snapshot, source: .statusline,
                           now: reportedAt.addingTimeInterval(300), issue: .sourceChanged)
        pending.passiveReportNeedsConfirmation = true
        XCTAssertEqual(pending.badge, .stale)
        XCTAssertEqual(pending.statusKey, "claude.issue.sourceChanged")
        XCTAssertEqual(pending.sourceTimeText, original.sourceTimeText)
        XCTAssertEqual(pending.sourceTitleKey, "claude.source.statusline")
        XCTAssertEqual(pending.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 95.4)

        let expired = ClaudeQuotaCardContent(
            snapshot: nil, source: .statusline, reportedAt: reportedAt, issue: .staleData,
            isRefreshing: false, isEnabled: true, language: .english,
            now: reportedAt.addingTimeInterval(30_000), palette: .resolve(.system, scheme: .light),
            refresh: {}, openSetup: {}, timeZone: TimeZone(secondsFromGMT: 0)!
        )
        XCTAssertEqual(expired.badge, .stale)
        XCTAssertEqual(expired.emptyStateKey, "claude.passive.expiredEmpty")
        XCTAssertNil(expired.snapshot, "An expired report must not invent a restored quota window")
        XCTAssertEqual(expired.sourceTimeText, original.sourceTimeText)
    }

    func testCLIWarningIncludesTheExactApprovedQuotaRiskAndPassiveIdentityIsUnverified() {
        let localized: (String, LanguagePreference) -> String = { key, language in
            StatusAccessibilityString.localized(key, language: language, bundle: .main)
        }
        XCTAssertEqual(localized("claude.cliUsage.warning", .simplifiedChinese),
                       "此方式会启动 Claude Code，可能额外消耗 Token 和订阅额度，包括五小时及每周额度。请按需开启。")
        let english = localized("claude.cliUsage.warning", .english)
        for phrase in ["Tokens", "five-hour", "weekly"] { XCTAssertTrue(english.contains(phrase)) }
        XCTAssertTrue(localized("claude.source.statusline", .english).contains("account unverified"))
        XCTAssertTrue(localized("claude.source.statusline", .simplifiedChinese).contains("账号未验证"))
    }

    func testExpiredPassiveWindowsReportedAsNoDataStayAmberButNeverReportedDataDoesNot() throws {
        let original = card(snapshot: try claudeSnapshot(), source: .statusline, now: reportedAt)
        let expired = ClaudeQuotaCardContent(
            snapshot: nil, source: .statusline, reportedAt: reportedAt, issue: .noData,
            isRefreshing: false, isEnabled: true, language: .english,
            now: reportedAt.addingTimeInterval(30_000), palette: .resolve(.system, scheme: .light),
            refresh: {}, openSetup: {}, timeZone: TimeZone(secondsFromGMT: 0)!,
            statuslineSetupState: .installed
        )
        XCTAssertEqual(expired.badge, .stale)
        XCTAssertEqual(expired.emptyStateKey, "claude.passive.expiredEmpty")
        XCTAssertEqual(expired.sourceTimeText, original.sourceTimeText)
        XCTAssertNil(expired.snapshot, "Expired windows must remain unknown, not become 100%")
        XCTAssertNil(expired.statusKey, "No-data must not become a login failure")

        var waiting = card(snapshot: nil, source: .statusline, now: reportedAt, issue: .noData)
        waiting.statuslineSetupState = .installed
        XCTAssertEqual(waiting.badge, .none)
        XCTAssertEqual(waiting.emptyStateKey, "claude.passive.waiting")
        XCTAssertEqual(waiting.sourceTimeText, "No quota report yet")
    }

    func testStaleIssueWithoutAnyAcceptedReportKeepsTheNeutralWaitingState() {
        for cliEnabled in [false, true] {
            var content = card(snapshot: nil, source: nil, now: reportedAt, issue: .staleData)
            content.isCLIUsageEnabled = cliEnabled
            XCTAssertNil(content.reportedAt)
            XCTAssertNil(content.displayedHistory)
            XCTAssertEqual(content.badge, .none)
            XCTAssertNil(content.statusKey, "An expired candidate must not imply an accepted report became outdated")
            XCTAssertEqual(content.emptyStateKey, cliEnabled ? "claude.quota.empty" : "claude.localCache.absent")
            XCTAssertEqual(content.sourceTimeText, "No quota report yet")
            content.passiveReportNeedsConfirmation = true
            XCTAssertEqual(content.badge, .stale, "A pending-source warning still has priority")
            XCTAssertEqual(content.statusKey, "claude.issue.sourceChanged")
            XCTAssertEqual(content.emptyStateKey, "claude.passive.confirmationRequired")
        }
    }

    func testTerminalRowsRetainFractionalQuotaAndPassiveSourceMeaning() throws {
        let window = try XCTUnwrap(claudeSnapshot(used: 24.5).defaultBucket?.window(.fiveHour))
        for language in [LanguagePreference.english, .simplifiedChinese] {
            let row = QuotaWindowMainRow(window: window, palette: .resolve(.system, scheme: .light),
                                         countdown: "2h 10m", language: language)
            XCTAssertEqual(row.remainingPercentText, "75.5%", "The compact row must not round Claude quota to 76%")
        }
        var passive = card(snapshot: nil, source: .statusline, now: reportedAt, issue: .noData)
        passive.statuslineSetupState = .installed
        XCTAssertEqual(passive.style, .card, "Dashboard remains the default card presentation")
        passive.style = .terminal
        XCTAssertEqual(passive.emptyStateKey, "claude.passive.waitingShort")
        XCTAssertEqual(passive.sourceTitleKey, "claude.source.statusline")
        XCTAssertEqual(passive.refreshTitleKey, "claude.passive.reread")
        XCTAssertEqual(passive.sourceTimeText, "No quota report yet")
        XCTAssertEqual(ProviderQuotaCardContent.officialClaudeUsageURL.absoluteString,
                       "https://claude.ai/settings/usage")
    }

    func testMenuTerminalRowsAndDashboardCardsRenderWithoutNewRequests() async throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let state = directory.appendingPathComponent("isolated-state")
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        let fixture = try makeFixture(directory: state, bothWindows: true)
        defer { fixture.cleanUp() }
        fixture.preferences.claudeMonitoringEnabled = true
        fixture.claude.start()
        let deadline = Date().addingTimeInterval(2)
        while fixture.claude.isRefreshing && Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNotNil(fixture.claude.snapshot)
        let before = await fixture.claudeFetcher.calls
        for language in [LanguagePreference.english, .simplifiedChinese] {
            fixture.preferences.language = language
            for dark in [false, true] {
                fixture.preferences.theme = dark ? .terminalDark : .terminalLight
                let suffix = "\(language.rawValue)-\(dark ? "dark" : "light")"
                _ = try render(
                    QuotaPopoverView(store: fixture.store,
                                     openDashboard: { _ in XCTFail("Rendering cannot navigate") },
                                     quit: { XCTFail("Rendering cannot quit") }, referenceDate: reportedAt),
                    width: 500, dark: dark, language: language,
                    name: "style-swap-menu-\(suffix)", output: directory
                )
                _ = try render(
                    OverviewView(store: fixture.store,
                                 openProviderSettings: { XCTFail("Rendering cannot open settings") },
                                 referenceDate: reportedAt)
                        .frame(width: 900, height: 900).codex94Environment(fixture.preferences),
                    width: 900, dark: dark, language: language,
                    name: "style-swap-overview-\(suffix)", output: directory
                )
                let passive = ClaudeQuotaCardContent(
                    snapshot: nil, source: .statusline, reportedAt: nil, issue: .noData,
                    isRefreshing: false, isEnabled: true, language: language, now: reportedAt,
                    palette: .resolve(.system, scheme: dark ? .dark : .light),
                    refresh: { XCTFail("Rendering cannot reread a report") },
                    openSetup: { XCTFail("Rendering cannot navigate") },
                    statuslineSetupState: .installed, style: .terminal
                )
                _ = try render(passive.padding(14), width: 500, dark: dark, language: language,
                               name: "style-swap-passive-menu-\(suffix)", output: directory)
            }
        }
        let after = await fixture.claudeFetcher.calls
        let codexCalls = await fixture.codexFetcher.calls
        XCTAssertEqual(after, before)
        XCTAssertEqual(codexCalls, 0)
        XCTAssertEqual(fixture.notificationService.permissionRequests, 0)
    }

    func testReadOnlyResetRowStaysSmallForKnownZeroCachedAndUnknownCounts() throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let states: [(Int?, Bool, Bool)] = [(3, true, false), (0, true, false),
                                          (3, true, true), (nil, false, false), (nil, true, false)]
        for language in [LanguagePreference.english, .simplifiedChinese] {
            for (index, state) in states.enumerated() {
                let rowSize = try render(
                    ResetCreditsRow(count: state.0, hasFetchedLiveSnapshot: state.1,
                                    isCached: state.2, accent: .cyan),
                    width: 472, dark: true, language: language,
                    name: "reset-row-\(index)-\(language.rawValue)", output: directory
                )
                XCTAssertLessThanOrEqual(rowSize.height, 40, "Popover reset information must remain a compact row")
                let host = NSHostingController(rootView:
                    ResetCreditsCard(count: state.0, hasFetchedLiveSnapshot: state.1,
                                     isCached: state.2, accent: .cyan)
                        .environment(\.locale, language.locale))
                let cardSize = host.sizeThatFits(in: NSSize(width: 472, height: CGFloat.greatestFiniteMagnitude))
                XCTAssertGreaterThanOrEqual(cardSize.height, rowSize.height + 40,
                                            "Overview retains the prominent read-only card")
            }
        }
    }

    func testCompactRingsUseWindowPickerBindingsWhilePreservingSavedDualBuckets() async throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let state = directory.appendingPathComponent("isolated-state")
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        let fixture = try makeFixture(directory: state, bothWindows: true)
        defer { fixture.cleanUp() }
        fixture.preferences.claudeMonitoringEnabled = true
        fixture.claude.start()
        let deadline = Date().addingTimeInterval(2)
        while fixture.claude.isRefreshing && Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNotNil(fixture.claude.snapshot)
        fixture.preferences.menuBarLayout = .dualWindow
        fixture.preferences.dualWindowBucketSelection = .bucket(limitID: "codex")
        fixture.preferences.claudeDualWindowBucketSelection = .bucket(limitID: "claude")
        fixture.preferences.menuBarServiceMode = .compactBoth
        XCTAssertTrue(fixture.preferences.usesCompactProviderRings)
        XCTAssertFalse(fixture.preferences.usesDualWindowMenuBarSelection)

        let callsBefore = await fixture.claudeFetcher.calls
        let codexPicker = MenuBarQuotaPicker(store: fixture.store)
        let claudePicker = MenuBarQuotaPicker(store: fixture.store, provider: .claude)
        // Exercise the exact Bindings used by the production window selectors,
        // not a separate test setter or a native click in the hosted process.
        codexPicker.selectionBinding.wrappedValue = .defaultBucket(.fiveHour)
        claudePicker.selectionBinding.wrappedValue = .defaultBucket(.weekly)
        XCTAssertEqual(fixture.preferences.menuBarQuotaSelection, .defaultBucket(.fiveHour))
        XCTAssertEqual(fixture.preferences.claudeMenuBarQuotaSelection, .defaultBucket(.weekly))
        XCTAssertEqual(fixture.preferences.dualWindowBucketSelection, .bucket(limitID: "codex"))
        XCTAssertEqual(fixture.preferences.claudeDualWindowBucketSelection, .bucket(limitID: "claude"))
        let selected = try XCTUnwrap(fixture.store.menuBarQuotaOptions(for: .codex).first {
            $0.selection == .defaultBucket(.fiveHour)
        })
        XCTAssertTrue(codexPicker.optionLabel(selected).contains("5h"),
                      "The visible quota selector describes a window, not only a bucket")

        for language in [LanguagePreference.english, .simplifiedChinese] {
            fixture.preferences.language = language
            _ = try render(
                QuotaPopoverView(store: fixture.store, openDashboard: { _ in }, quit: {}, referenceDate: reportedAt),
                width: 500, dark: true, language: language,
                name: "compact-dual-saved-popover-\(language.rawValue)", output: directory
            )
            _ = try render(
                OverviewView(store: fixture.store, referenceDate: reportedAt)
                    .frame(width: 900, height: 900).codex94Environment(fixture.preferences),
                width: 900, dark: true, language: language,
                name: "compact-dual-saved-overview-\(language.rawValue)", output: directory
            )
            _ = try render(
                DisplaySettingsView(store: fixture.store, windowState: DashboardWindowState())
                    .frame(width: 900, height: 1_100).codex94Environment(fixture.preferences),
                width: 900, dark: true, language: language,
                name: "compact-dual-saved-display-\(language.rawValue)", output: directory
            )
            _ = try render(
                ProviderSettingsView(store: fixture.store)
                    .frame(width: 900, height: 1_800).codex94Environment(fixture.preferences),
                width: 900, dark: true, language: language,
                name: "compact-dual-saved-providers-\(language.rawValue)", output: directory
            )
        }
        fixture.preferences.menuBarServiceMode = .both
        XCTAssertTrue(fixture.preferences.usesDualWindowMenuBarSelection)
        XCTAssertEqual(fixture.preferences.menuBarLayout, .dualWindow)
        XCTAssertEqual(fixture.preferences.dualWindowBucketSelection, .bucket(limitID: "codex"))
        XCTAssertEqual(fixture.preferences.claudeDualWindowBucketSelection, .bucket(limitID: "claude"))
        XCTAssertEqual(codexPicker.selectionBinding.wrappedValue, .defaultBucket(.fiveHour))
        XCTAssertEqual(claudePicker.selectionBinding.wrappedValue, .defaultBucket(.weekly))
        fixture.preferences.menuBarServiceMode = .compactBoth
        fixture.preferences.claudeMonitoringEnabled = false
        XCTAssertTrue(fixture.preferences.usesDualWindowMenuBarSelection,
                      "A single remaining provider falls back to its saved dual-window layout")
        let callsAfter = await fixture.claudeFetcher.calls
        let codexCalls = await fixture.codexFetcher.calls
        XCTAssertEqual(callsAfter, callsBefore)
        XCTAssertEqual(codexCalls, 0)
    }

    func testAcceptedHistoryKeepsItsOwnSourceAndTimeWhileASeparateReportNeedsConfirmation() throws {
        let now = reportedAt.addingTimeInterval(30_000)
        let history = try historicalReport(at: now)
        var content = ClaudeQuotaCardContent(
            snapshot: nil, source: .statusline, reportedAt: now.addingTimeInterval(-60), issue: .sourceChanged,
            isRefreshing: false, isEnabled: true, language: .english, now: now,
            palette: .resolve(.system, scheme: .light), refresh: {}, openSetup: {},
            timeZone: TimeZone(secondsFromGMT: 0)!, passiveReportNeedsConfirmation: true,
            historicalReport: history
        )
        XCTAssertEqual(content.displayedHistory, history)
        XCTAssertNil(content.snapshot, "History must not recreate current quota")
        XCTAssertEqual(content.sourceTitleKey, "claude.source.localCache")
        XCTAssertEqual(content.sourceTimeHelpKey, "claude.localCacheTime.help")
        XCTAssertTrue(content.sourceTimeText.hasPrefix("Claude Code fetched: "))
        let originalTime = try XCTUnwrap(QuotaFormatting.absoluteReset(
            to: reportedAt, locale: LanguagePreference.english.locale,
            calendar: Calendar(identifier: .gregorian), timeZone: TimeZone(secondsFromGMT: 0)!
        ))
        XCTAssertTrue(content.sourceTimeText.contains(originalTime),
                      "The footer must identify the accepted history, not a pending report or local reread")
        XCTAssertTrue(content.sourceTimeText.contains("8 hours"), content.sourceTimeText)
        XCTAssertEqual(content.badge, .stale)
        XCTAssertEqual(content.statusKey, "claude.issue.sourceChanged",
                       "Showing accepted history must not hide the pending-source warning")
        content.passiveReportNeedsConfirmation = false
        XCTAssertEqual(content.statusKey, "claude.issue.sourceChanged")
        var unreadable = card(snapshot: nil, source: .localCache, now: now, issue: .localCacheUnreadable)
        unreadable.historicalReport = history
        XCTAssertEqual(unreadable.statusKey, "claude.issue.localCacheUnreadable",
                       "History replaces the empty state, so a current read error must remain in the status line")
    }

    func testHistoryIsHiddenForActivePartialQuotaDisabledMonitoringAndNoAcceptedReport() throws {
        let now = reportedAt.addingTimeInterval(30_000)
        let history = try historicalReport(at: now)
        let weekly = try claudeSnapshot(weeklyOnly: true, used: 61.2)
        var active = card(snapshot: weekly, source: .cliUsage, now: reportedAt)
        active.historicalReport = history
        XCTAssertNil(active.displayedHistory, "A partial current snapshot retains its existing presentation")
        XCTAssertEqual(active.snapshot?.defaultBucket?.windows.count, 1)
        XCTAssertEqual(active.snapshot?.defaultBucket?.window(.weekly)?.preciseRemainingPercent ?? -1,
                       38.8, accuracy: 0.001)
        XCTAssertEqual(active.sourceTitleKey, "claude.source.cliUsage")
        XCTAssertEqual(active.sourceTimeText, card(snapshot: weekly, source: .cliUsage, now: reportedAt).sourceTimeText)

        let disabled = ClaudeQuotaCardContent(
            snapshot: nil, source: .localCache, reportedAt: reportedAt, issue: .noData,
            isRefreshing: false, isEnabled: false, language: .english, now: now,
            palette: .resolve(.system, scheme: .light), refresh: {}, openSetup: {}, historicalReport: history
        )
        XCTAssertNil(disabled.displayedHistory)
        XCTAssertEqual(disabled.badge, .none)
        let noReport = card(snapshot: nil, source: nil, now: now, issue: .noData)
        XCTAssertNil(noReport.displayedHistory)
        XCTAssertEqual(noReport.sourceTimeText, "No quota report yet")
    }

    func testHistoryRendersBothDisplayStylesInBothLanguagesAndAppearancesWithoutActions() throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let now = reportedAt.addingTimeInterval(30_000)
        let history = try historicalReport(at: now)
        for language in [LanguagePreference.english, .simplifiedChinese] {
            for dark in [false, true] {
                for style in [ProviderQuotaDisplayStyle.card, .terminal] {
                    var content = ClaudeQuotaCardContent(
                        snapshot: nil, source: history.source, reportedAt: history.reportedAt, issue: .noData,
                        isRefreshing: false, isEnabled: true, language: language, now: now,
                        palette: .resolve(.system, scheme: dark ? .dark : .light),
                        refresh: { XCTFail("History rendering cannot start a read") },
                        openSetup: { XCTFail("History rendering cannot navigate") },
                        timeZone: TimeZone(secondsFromGMT: 0)!, compact: style == .terminal,
                        style: style, localCacheState: .valid, historicalReport: history
                    )
                    content.modelLimitVisibility = style == .terminal ? .popover(showFable: true) : .all
                    XCTAssertEqual(content.badge, .stale)
                    XCTAssertNil(content.statusKey, "The history heading already explains the no-current-quota state")
                    XCTAssertNil(content.snapshot)
                    XCTAssertEqual(content.displayedHistory?.windows.map(\.usedPercentage), [24.5, 61.2])
                    XCTAssertEqual(content.displayedHistory?.modelLimits.map(\.usedPercentage), [0, 100])
                    let size = try render(
                        content.padding(style == .terminal ? 14 : 0), width: 500,
                        dark: dark, language: language,
                        name: "claude-history-\(style == .terminal ? "terminal" : "card")-\(language.rawValue)-\(dark ? "dark" : "light")",
                        output: directory
                    )
                    XCTAssertEqual(size.width, 500, accuracy: 1)
                    XCTAssertGreaterThan(size.height, 200)
                    XCTAssertLessThan(size.height, 520, "Shared and model history should stay compact and allow the parent viewport to scroll")
                }
            }
        }
    }

    private func historicalReport(at now: Date) throws -> ClaudeQuotaHistoryPresentation {
        let report = ClaudeQuotaReport(
            source: .localCache, reportedAt: reportedAt, receivedAt: reportedAt.addingTimeInterval(60),
            windows: [ClaudeQuotaWindow(kind: .fiveHour, usedPercentage: 24.5, resetsAt: reportedAt.addingTimeInterval(300)),
                      ClaudeQuotaWindow(kind: .weekly, usedPercentage: 61.2, resetsAt: reportedAt.addingTimeInterval(600))],
            modelLimits: [ClaudeQuotaModelLimit(modelName: "Fable", usedPercentage: 0, resetsAt: reportedAt.addingTimeInterval(600)),
                          ClaudeQuotaModelLimit(modelName: "Synthetic model with a longer display name", usedPercentage: 100,
                                                resetsAt: now.addingTimeInterval(600))]
        )
        return try XCTUnwrap(ClaudeQuotaHistoryPresentation(report: report, at: now))
    }

    func testClaudeCardsRenderReportedUnknownCachedAndZeroStatesInBothLanguages() throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let complete = try claudeSnapshot()
        let zero = try claudeSnapshot(weeklyOnly: true, used: 100)
        let scenarios: [(String, QuotaSnapshot?, ClaudeQuotaSource?, ClaudeQuotaIssue?, Bool)] = [
            ("live", complete, .cliUsage, nil, false),
            ("cached-zero", zero, .statusline, .staleData, false),
            ("unknown", nil, nil, .setupRequired, false),
            ("refreshing", complete, .cliUsage, .timedOut, true),
            ("waiting", nil, .statusline, .noData, false),
            ("source-changed", complete, .statusline, .sourceChanged, false),
            ("expired", nil, .statusline, .staleData, false)
        ]
        for language in [LanguagePreference.english, .simplifiedChinese] {
            for dark in [false, true] {
                for scenario in scenarios {
                    let content = ClaudeQuotaCardContent(
                        snapshot: scenario.1, source: scenario.2,
                        reportedAt: scenario.1?.fetchedAt ?? (scenario.0 == "expired" ? reportedAt : nil),
                        issue: scenario.3,
                        isRefreshing: scenario.4, isEnabled: true, language: language,
                        now: reportedAt.addingTimeInterval(90),
                        palette: .resolve(.system, scheme: dark ? .dark : .light),
                        refresh: { XCTFail("Rendering must not refresh Claude") },
                        openSetup: { XCTFail("Rendering must not open settings") },
                        timeZone: TimeZone(secondsFromGMT: 0)!,
                        isCLIUsageEnabled: scenario.2 == .cliUsage,
                        statuslineSetupState: scenario.0 == "unknown" ? .notInstalled : .installed,
                        passiveReportNeedsConfirmation: scenario.3 == .sourceChanged
                    )
                    let size = try render(
                        content, width: 500, dark: dark, language: language,
                        name: "claude-\(scenario.0)-\(language.rawValue)-\(dark ? "dark" : "light")",
                        output: directory
                    )
                    XCTAssertEqual(size.width, 500, accuracy: 1)
                    XCTAssertGreaterThan(size.height, 130)
                    XCTAssertLessThan(size.height, 420)
                }
            }
        }
    }

    func testPendingPassiveReportRenderingDoesNotAdoptOrTriggerARead() throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        for language in [LanguagePreference.english, .simplifiedChinese] {
            for dark in [false, true] {
                let size = try render(
                    ClaudePassiveReportAdoptionView(
                        reportedAt: reportedAt, canAdopt: true,
                        adopt: { XCTFail("Rendering cannot confirm a report") },
                        timeZone: TimeZone(secondsFromGMT: 0)!
                    ), width: 360, dark: dark, language: language,
                    name: "passive-adoption-\(language.rawValue)-\(dark ? "dark" : "light")", output: directory
                )
                XCTAssertLessThan(size.height, 200)
            }
        }
    }

    func testProviderCombinationsKeepPopoverBoundedAndDoNotRefreshFromRendering() async throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let stateDirectory = directory.appendingPathComponent("isolated-state")
        try FileManager.default.createDirectory(at: stateDirectory, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        let fixture = try makeFixture(directory: stateDirectory)
        defer { fixture.cleanUp() }
        fixture.preferences.claudeMonitoringEnabled = true
        fixture.claude.start()
        let deadline = Date().addingTimeInterval(2)
        while fixture.claude.isRefreshing && Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNotNil(fixture.claude.snapshot)
        XCTAssertFalse(fixture.claude.isRefreshing)
        let before = await fixture.claudeFetcher.calls
        for (name, codex, claude) in [("both", true, true), ("claude-only", false, true),
                                      ("off", false, false), ("codex-only", true, false)] {
            fixture.preferences.codexMonitoringEnabled = codex
            fixture.preferences.claudeMonitoringEnabled = claude
            let size = try render(
                QuotaPopoverView(store: fixture.store,
                                 openDashboard: { _ in XCTFail("Rendering must not navigate") },
                                 quit: { XCTFail("Rendering must not quit") }, referenceDate: reportedAt),
                width: 500, dark: true, language: .english,
                name: "providers-\(name)", output: directory
            )
            XCTAssertEqual(size.width, 500, accuracy: 1)
            XCTAssertLessThan(size.height, 700, "Enabled services must fit a scrollable compact popover")
        }
        let after = await fixture.claudeFetcher.calls
        XCTAssertEqual(after, before)
        let codexCalls = await fixture.codexFetcher.calls
        XCTAssertEqual(codexCalls, 0)
        XCTAssertEqual(fixture.notificationService.permissionRequests, 0)
        XCTAssertEqual(fixture.notificationService.deliveries, 0)
    }

    func testProviderPopoverShrinksToNaturalContentAndResizesAfterPassiveReportChanges() async throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        for scenario in [(name: "fresh-weekly", dual: false, fresh: true),
                         (name: "fresh-four", dual: true, fresh: true),
                         (name: "cached-four", dual: true, fresh: false)] {
            let bothCodexWindows = scenario.dual
            let state = directory.appendingPathComponent(scenario.name)
            try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true,
                                                   attributes: [.posixPermissions: 0o700])
            let fixture = try makeFixture(directory: state, bothWindows: bothCodexWindows,
                                          allowsCodexSetupFetch: scenario.fresh)
            defer { fixture.cleanUp() }
            fixture.preferences.claudeCLIUsageEnabled = false
            fixture.preferences.claudeMonitoringEnabled = true
            fixture.claude.start()
            XCTAssertNil(fixture.claude.snapshot)
            XCTAssertFalse(fixture.claude.isCLIUsageEnabled)
            if scenario.fresh {
                fixture.store.refresh(trigger: .manual, startedAt: reportedAt)
                let deadline = Date().addingTimeInterval(3)
                while fixture.store.isRefreshing, Date() < deadline {
                    try await Task.sleep(for: .milliseconds(10))
                }
                XCTAssertFalse(fixture.store.isRefreshing)
                XCTAssertTrue(fixture.store.hasFetchedLiveSnapshot)
                XCTAssertFalse(fixture.store.viewedStatusPresentation.usesCachedData)
                XCTAssertNil(fixture.store.lastIssue)
            }
            let baselineCodexCalls = await fixture.codexFetcher.calls
            XCTAssertEqual(baselineCodexCalls, scenario.fresh ? 1 : 0,
                           "Only a synthetic setup read establishes the fresh state")

            let view = QuotaPopoverView(store: fixture.store, openDashboard: { _ in }, quit: {},
                                       referenceDate: reportedAt, showFloatingWindow: {})
            let controller = QuotaPopoverHostingController(rootView: view)
            let naturalContent = ProviderNaturalContentMeasurement {
                view.providerScrollContent.codex94Environment(fixture.preferences)
            }
            let footer = NSHostingController(rootView:
                VStack(spacing: 0) { Divider(); view.commandRows }
                    .codex94Environment(fixture.preferences))
            let popover = NSPopover()
            controller.install(in: popover)
            let proposal = NSSize(width: 500, height: CGFloat.greatestFiniteMagnitude)

            func naturalHeight() -> CGFloat {
                naturalContent.height()
            }
            func expectedHeight() -> CGFloat {
                ceil(min(naturalHeight(), QuotaPopoverLayout.maximumProviderViewportHeight)
                     + footer.sizeThatFits(in: proposal).height)
            }
            try await waitForProviderLayout(controller, matching: { expectedHeight() })
            let firstNaturalHeight = naturalHeight()
            if !bothCodexWindows {
                XCTAssertLessThan(firstNaturalHeight, 480,
                                  "One weekly quota plus waiting Claude is genuinely shorter than the viewport cap")
            }
            XCTAssertEqual(popover.contentSize.height, expectedHeight(), accuracy: 1,
                           "The footer follows natural content instead of a fixed 480pt empty viewport")
            let firstHeight = popover.contentSize.height
            _ = try render(view, width: 500, dark: true, language: .english,
                           name: "adaptive-\(scenario.name)-waiting",
                           output: directory)

            // A local, isolated passive report changes the real provider state;
            // no CLI reader or additional Codex request is involved in the resize.
            let cache = ClaudeStatuslineCache(fileURL: state.appendingPathComponent("claude-quota.json"))
            let payload: [String: Any] = [
                "session_id": "00000000-0000-0000-0000-000000000001",
                "rate_limits": [
                    "five_hour": ["used_percentage": 24.5, "resets_at": Int(reportedAt.addingTimeInterval(12_000).timeIntervalSince1970)],
                    "seven_day": ["used_percentage": 61.2, "resets_at": Int(reportedAt.addingTimeInterval(20_000).timeIntervalSince1970)]
                ]
            ]
            try cache.capture(JSONSerialization.data(withJSONObject: payload), at: reportedAt)
            fixture.claude.refresh(trigger: .manual)
            XCTAssertNil(fixture.claude.source, "This uninstalled synthetic stream is not automatically trusted")
            XCTAssertNil(fixture.claude.snapshot)
            let confirmationID = try XCTUnwrap(fixture.claude.pendingPassiveConfirmationID)
            // Exercise the store's explicit adoption before measuring accepted
            // content; native confirmation-dialog interaction is a separate test.
            fixture.claude.adoptPendingPassiveReport(expectedConfirmationID: confirmationID)
            XCTAssertFalse(fixture.claude.passiveReportNeedsConfirmation)
            XCTAssertEqual(fixture.claude.source, .statusline,
                           "The captured synthetic stream is displayed after explicit adoption")
            XCTAssertEqual(fixture.claude.snapshot?.defaultBucket?.windows.count, 2)
            try await waitForProviderLayout(controller, matching: { expectedHeight() })
            XCTAssertEqual(popover.contentSize.height, expectedHeight(), accuracy: 1)
            XCTAssertLessThanOrEqual(popover.contentSize.height,
                                     480 + ceil(footer.sizeThatFits(in: proposal).height))
            XCTAssertGreaterThan(naturalHeight(), firstNaturalHeight)
            if firstNaturalHeight < 480 {
                XCTAssertGreaterThan(popover.contentSize.height, firstHeight,
                                     "The existing hosting controller must grow when real content grows")
            } else {
                XCTAssertEqual(popover.contentSize.height, firstHeight, accuracy: 1,
                               "Already capped content continues to scroll without moving the footer")
            }
            XCTAssertIdentical(popover.contentViewController, controller)
            XCTAssertEqual(popover.contentSize.width, 500, accuracy: 0.5)
            print("CODEX94_PROVIDER_VIEWPORT_GEOMETRY scenario=\(scenario.name) codexWindows=\(bothCodexWindows ? 2 : 1) "
                  + "initialNatural=\(firstNaturalHeight) initialViewport=\(min(firstNaturalHeight, 480)) "
                  + "reportedNatural=\(naturalHeight()) reportedViewport=\(min(naturalHeight(), 480)) "
                  + "footer=\(footer.sizeThatFits(in: proposal).height)")
            _ = try render(view, width: 500, dark: true, language: .english,
                           name: "adaptive-\(scenario.name)-reported",
                           output: directory)
            let claudeCalls = await fixture.claudeFetcher.calls
            let codexCalls = await fixture.codexFetcher.calls
            XCTAssertEqual(claudeCalls, 0)
            XCTAssertEqual(codexCalls, baselineCodexCalls, "Layout and passive reports cannot add a Codex request")
        }
    }

    func testExistingProviderPopoverShrinksAfterBothFiveHourWindowsDisappear() async throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let state = directory.appendingPathComponent("window-removal-state")
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        let fixture = try makeFixture(directory: state, bothWindows: true,
                                      claudeReportAge: 900, allowsCodexSetupFetch: true)
        defer { fixture.cleanUp() }
        fixture.preferences.claudeCLIUsageEnabled = false
        fixture.preferences.claudeMonitoringEnabled = true
        _ = try writeAutoCaptionCache(in: state, includeModel: true, includeFiveHour: true)
        fixture.claude.start()
        fixture.store.refresh(trigger: .manual, startedAt: reportedAt)
        let setupDeadline = Date().addingTimeInterval(3)
        while fixture.store.isRefreshing, Date() < setupDeadline { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(fixture.store.isRefreshing)
        let originalCodex = try XCTUnwrap(fixture.store.snapshot)
        let weeklyCodex = QuotaSnapshot(
            buckets: [QuotaBucketSnapshot(limitID: "codex", limitName: nil, planType: "pro",
                                          windows: [try XCTUnwrap(originalCodex.defaultBucket?.window(.weekly))])],
            defaultLimitID: "codex", fetchedAt: reportedAt, account: nil, codex: nil,
            resetCreditsAvailableCount: 3
        )
        let view = QuotaPopoverView(store: fixture.store, openDashboard: { _ in }, quit: {},
                                   referenceDate: reportedAt.addingTimeInterval(900), showFloatingWindow: {})
        let controller = QuotaPopoverHostingController(rootView: view)
        let naturalContent = ProviderNaturalContentMeasurement {
            view.providerScrollContent.codex94Environment(fixture.preferences)
        }
        let footer = NSHostingController(rootView:
            VStack(spacing: 0) { Divider(); view.commandRows }.codex94Environment(fixture.preferences))
        let popover = NSPopover()
        controller.install(in: popover)
        let proposal = NSSize(width: 500, height: CGFloat.greatestFiniteMagnitude)
        func naturalHeight() -> CGFloat { naturalContent.height() }
        func expectedHeight() -> CGFloat {
            ceil(min(naturalHeight(), QuotaPopoverLayout.maximumProviderViewportHeight)
                 + footer.sizeThatFits(in: proposal).height)
        }
        var precedingHeight: CGFloat = 0
        for (index, bothWindows) in [true, false, true, false].enumerated() {
            if index > 0 {
                await fixture.codexFetcher.setResult(bothWindows ? originalCodex : weeklyCodex)
                fixture.store.refresh(trigger: .manual, startedAt: reportedAt)
                let deadline = Date().addingTimeInterval(3)
                while fixture.store.isRefreshing, Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
                XCTAssertFalse(fixture.store.isRefreshing)
                _ = try writeAutoCaptionCache(in: state, includeModel: true, includeFiveHour: bothWindows)
                fixture.claude.refresh(trigger: .manual)
            }
            XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.windows.count, bothWindows ? 2 : 1)
            XCTAssertEqual(fixture.claude.snapshot?.defaultBucket?.windows.count, bothWindows ? 2 : 1)
            XCTAssertEqual(fixture.claude.snapshot?.displayableBuckets.count, 2,
                           "The real provider transition retains the model-scoped weekly limit")
            try await waitForProviderLayout(controller, matching: { expectedHeight() })
            XCTAssertEqual(popover.contentSize.height, expectedHeight(), accuracy: 1)
            if !bothWindows {
                XCTAssertLessThan(naturalHeight(), QuotaPopoverLayout.maximumProviderViewportHeight)
                XCTAssertLessThan(popover.contentSize.height, precedingHeight,
                                  "The existing popover must release space after both five-hour rows disappear")
            } else if index > 0 {
                XCTAssertGreaterThan(popover.contentSize.height, precedingHeight,
                                     "Returning five-hour rows must restore their space in the same popover")
            }
            print("CODEX94_PROVIDER_SHRINK_GEOMETRY step=\(index) windows=\(bothWindows ? 4 : 2) "
                  + "natural=\(naturalHeight()) popover=\(popover.contentSize.height)")
            _ = try render(view, width: 500, dark: true, language: .english,
                           name: "adaptive-window-removal-\(index)", output: directory)
            precedingHeight = popover.contentSize.height
            XCTAssertIdentical(popover.contentViewController, controller)
        }
        let claudeCalls = await fixture.claudeFetcher.calls
        let codexCalls = await fixture.codexFetcher.calls
        XCTAssertEqual(claudeCalls, 0)
        XCTAssertEqual(codexCalls, 4, "Only the four explicit synthetic state updates may read Codex")
        XCTAssertEqual(fixture.notificationService.permissionRequests, 0)
        XCTAssertEqual(fixture.notificationService.deliveries, 0)
    }

    func testFableToggleRepeatedlyResizesTheSamePopoverInBothProviderAndReportStates() async throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        for (mixed, dual) in [(false, false), (true, false), (true, true)] {
            for historical in [false, true] {
                let layout = dual ? "four-rows" : (mixed ? "mixed" : "claude-only")
                let name = "fable-toggle-\(layout)-\(historical ? "history" : "current")"
                let state = directory.appendingPathComponent(name)
                try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true,
                                                       attributes: [.posixPermissions: 0o700])
                let age: TimeInterval = historical ? 30_000 : 10
                let now = reportedAt.addingTimeInterval(age)
                let fixture = try makeFixture(directory: state, bothWindows: dual, claudeReportAge: age)
                defer { fixture.cleanUp() }
                fixture.preferences.codexMonitoringEnabled = mixed
                fixture.preferences.claudeCLIUsageEnabled = false
                fixture.preferences.claudeMonitoringEnabled = true
                let cacheURL = try writeAutoCaptionCache(in: state, includeModel: true, includeFiveHour: dual, modelCount: 16)
                fixture.claude.start()
                XCTAssertEqual(fixture.claude.historicalReport != nil, historical)
                XCTAssertEqual(fixture.claude.snapshot != nil, !historical)
                let originalSnapshot = fixture.claude.snapshot
                let originalHistory = fixture.claude.historicalReport
                let originalSelection = fixture.store.providerMenuBarDisplay(for: .claude)
                let originalCache = try Data(contentsOf: cacheURL)
                let codexCacheURL = state.appendingPathComponent("codex-quota.json")
                let originalCodexCache = try Data(contentsOf: codexCacheURL)
                XCTAssertEqual(historical ? originalHistory?.modelLimits.count
                    : ProviderScopedLimit.limits(in: originalSnapshot).count, 16)

                let view = QuotaPopoverView(store: fixture.store, openDashboard: { _ in }, quit: {},
                                           referenceDate: now, showFloatingWindow: {})
                let controller = QuotaPopoverHostingController(rootView: view)
                let naturalContent = ProviderNaturalContentMeasurement {
                    Group {
                        if mixed {
                            view.providerScrollContent
                        } else {
                            ClaudePopoverQuotaSection(store: fixture.store, openSetup: {}, referenceDate: now).padding(14)
                        }
                    }.codex94Environment(fixture.preferences)
                }
                let footer = NSHostingController(rootView:
                    VStack(spacing: 0) { Divider(); view.commandRows }.codex94Environment(fixture.preferences))
                let dashboard = NSHostingController(rootView:
                    ClaudeQuotaCard(store: fixture.claude, language: .english, openSetup: {}, referenceDate: now)
                        .codex94Environment(fixture.preferences))
                let popover = NSPopover()
                controller.install(in: popover)
                let proposal = NSSize(width: 500, height: CGFloat.greatestFiniteMagnitude)
                func naturalHeight() -> CGFloat {
                    naturalContent.height()
                }
                func expectedHeight() -> CGFloat {
                    ceil(min(naturalHeight(), QuotaPopoverLayout.maximumProviderViewportHeight)
                         + footer.sizeThatFits(in: proposal).height)
                }
                try await waitForProviderLayout(controller, matching: { expectedHeight() })
                let offHeight = popover.contentSize.height
                let offNaturalHeight = naturalHeight()
                let dashboardHeight = dashboard.sizeThatFits(in: proposal).height
                XCTAssertGreaterThan(dashboardHeight, offNaturalHeight,
                                     "All sixteen model rows must remain available in Dashboard")
                for (index, enabled) in [false, true, false, true, false].enumerated() {
                    fixture.preferences.claudePopoverShowsFable = enabled
                    let deadline = Date().addingTimeInterval(2)
                    while Date() < deadline {
                        let measured = naturalHeight()
                        if enabled ? measured > offNaturalHeight : abs(measured - offNaturalHeight) <= 1 { break }
                        try await Task.sleep(for: .milliseconds(10))
                    }
                    try await waitForProviderLayout(controller, matching: { expectedHeight() })
                    XCTAssertEqual(popover.contentSize.height, expectedHeight(), accuracy: 1)
                    XCTAssertEqual(popover.contentSize.width, 500, accuracy: 0.5)
                    XCTAssertIdentical(popover.contentViewController, controller)
                    if enabled {
                        XCTAssertGreaterThan(naturalHeight(), offNaturalHeight)
                        if offNaturalHeight < QuotaPopoverLayout.maximumProviderViewportHeight {
                            XCTAssertGreaterThan(popover.contentSize.height, offHeight,
                                                 "The same popover must grow when Fable is enabled")
                        }
                    } else {
                        XCTAssertEqual(naturalHeight(), offNaturalHeight, accuracy: 1)
                        XCTAssertEqual(popover.contentSize.height, offHeight, accuracy: 1,
                                       "Disabling Fable must release its space every time")
                    }
                    XCTAssertEqual(dashboard.sizeThatFits(in: proposal).height, dashboardHeight, accuracy: 1)
                    XCTAssertEqual(fixture.claude.snapshot, originalSnapshot)
                    XCTAssertEqual(fixture.claude.historicalReport, originalHistory)
                    XCTAssertEqual(fixture.store.providerMenuBarDisplay(for: .claude), originalSelection)
                    XCTAssertEqual(try Data(contentsOf: cacheURL), originalCache)
                    XCTAssertEqual(try Data(contentsOf: codexCacheURL), originalCodexCache)
                    if index < 2 {
                        _ = try render(view, width: 500, dark: true, language: .english,
                                       name: "\(name)-\(enabled ? "on" : "off")-en-dark", output: directory)
                    }
                }
                fixture.preferences.language = .simplifiedChinese
                fixture.preferences.theme = .terminalLight
                for enabled in [false, true] {
                    fixture.preferences.claudePopoverShowsFable = enabled
                    _ = try render(view, width: 500, dark: false, language: .simplifiedChinese,
                                   name: "\(name)-\(enabled ? "on" : "off")-zh-light", output: directory)
                }
                let cliReads = await fixture.claudeFetcher.calls
                let codexReads = await fixture.codexFetcher.calls
                XCTAssertEqual(cliReads, 0)
                XCTAssertEqual(codexReads, 0)
                XCTAssertEqual(fixture.notificationService.permissionRequests, 0)
                XCTAssertEqual(fixture.notificationService.deliveries, 0)
            }
        }
    }

    private func waitForProviderLayout<Content: View>(
        _ controller: QuotaPopoverHostingController<Content>, matching expected: () -> CGFloat
    ) async throws {
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            controller.view.layoutSubtreeIfNeeded()
            let size = controller.sizeThatFits(in: NSSize(width: 500, height: CGFloat.greatestFiniteMagnitude))
            if abs(ceil(size.height) - expected()) < 1 {
                controller.synchronizeSize()
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        let size = controller.sizeThatFits(in: NSSize(width: 500, height: CGFloat.greatestFiniteMagnitude))
        XCTFail("The provider viewport did not settle at its measured content height: "
                + "fitted=\(size.height) expected=\(expected()) frame=\(controller.view.frame.height)")
    }

    func testBothProviderSummaryLayoutsFitTheFirstViewport() async throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let state = directory.appendingPathComponent("isolated-state")
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        // Two real windows in each provider, with stale Claude data as the
        // taller failure case. All clients, preferences and files are synthetic.
        let fixture = try makeFixture(directory: state, bothWindows: true, claudeReportAge: 900)
        defer { fixture.cleanUp() }
        fixture.preferences.claudeMonitoringEnabled = true
        fixture.claude.start()
        let deadline = Date().addingTimeInterval(2)
        while fixture.claude.isRefreshing && Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(fixture.claude.lastIssue, .staleData)
        let fetches = await fixture.claudeFetcher.calls
        for language in [LanguagePreference.english, .simplifiedChinese] {
            fixture.preferences.language = language
            for dark in [false, true] {
                fixture.preferences.theme = dark ? .terminalDark : .terminalLight
                try assertSummaryLayout(
                    fixture: fixture, language: language, dark: dark, output: directory
                )
            }
        }
        let after = await fixture.claudeFetcher.calls
        XCTAssertEqual(after, fetches, "Layout measurement must never refresh either provider")
        let codexCalls = await fixture.codexFetcher.calls
        XCTAssertEqual(codexCalls, 0)
    }

    func testSetupPreviewRenderingDoesNotInstallOrAlterSyntheticSettings() throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let settings = directory.appendingPathComponent("settings.json")
        let bytes = Data(#"{"statusLine":{"type":"command","command":"printf synthetic-status"},"unrelated":true}"#.utf8)
        defer { try? FileManager.default.removeItem(at: settings) }
        let support = directory.appendingPathComponent("support")
        let installer = ClaudeStatuslineInstaller(
            settingsURL: settings,
            cache: ClaudeStatuslineCache(fileURL: support.appendingPathComponent("quota.json")),
            executableURL: directory.appendingPathComponent("SyntheticCodex94"),
            supportDirectory: support, stableInstall: true
        )
        let fresh = try installer.previewInstall()
        XCTAssertFalse(fresh.preservesExistingStatusline)
        XCTAssertFalse(FileManager.default.fileExists(atPath: settings.path))
        try bytes.write(to: settings)
        let preview = try installer.previewInstall()
        XCTAssertTrue(preview.preservesExistingStatusline)
        for language in [LanguagePreference.english, .simplifiedChinese] {
            let sheet = ClaudeStatuslinePreviewView(
                preview: preview, language: language,
                install: { XCTFail("Preview rendering must never install") },
                cancel: {}
            )
            let chinese = language == .simplifiedChinese
            let newConnection = ClaudeStatuslinePreviewView(
                preview: fresh, language: language,
                install: { XCTFail("Preview rendering must never install") }, cancel: {}
            )
            XCTAssertEqual(newConnection.summary, chinese ? "新的状态栏连接会向 Codex94 报告额度。"
                                                         : "A new status-line connection will report quota to Codex94.")
            XCTAssertEqual(sheet.title, chinese ? "连接 Claude Code" : "Connect Claude Code")
            XCTAssertEqual(sheet.cancelTitle, chinese ? "取消" : "Cancel")
            XCTAssertEqual(sheet.installTitle, chinese ? "安装连接" : "Install connection")
            XCTAssertEqual(sheet.summary, chinese ? "已有状态栏命令会继续运行。"
                                                 : "Your existing status-line command will continue to run.")
            // Deliberately disagree with the host's environment in both directions (#79).
            let size = try render(
                sheet, width: 568, dark: false, language: chinese ? .english : .simplifiedChinese,
                name: "setup-preview-\(language.rawValue)", output: directory
            )
            XCTAssertLessThan(size.height, 680)
        }
        XCTAssertEqual(try Data(contentsOf: settings), bytes)
        XCTAssertFalse(FileManager.default.fileExists(atPath: support.path))
    }

    /// Regression for the preview sheet that opened empty and could not be
    /// closed. Its content used to be read from view state inside a
    /// `sheet(isPresented:)` closure, which a first press could present while
    /// that state still looked nil. Drives the real view in a real window.
    func testFirstPreviewPressPresentsTheFilledSheetThenCancelAndInstallCloseIt() throws {
        let directory = try temporaryDirectory()
        let fixture = try makeFixture(directory: directory, stableInstall: true)
        defer { fixture.cleanUp() }
        let executable = directory.appendingPathComponent("SyntheticCodex94")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let settings = directory.appendingPathComponent("settings.json")
        let manifest = directory.appendingPathComponent("bridge/statusline-installation.json")
        fixture.claude.refreshSetupState()
        XCTAssertEqual(fixture.claude.statuslineSetupState, .notInstalled)
        XCTAssertTrue(fixture.claude.canInstallStatusline)

        let host = FirstMouseHostingView(rootView: ClaudeStatuslineSetupView(store: fixture.claude, language: .simplifiedChinese)
            .frame(width: 520, alignment: .leading).padding(20)
            .environment(\.locale, LanguagePreference.english.locale))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 420),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        // The content, not the window, fixes the geometry: the button's leading
        // edge sits at the 20-point padding on every system.
        window.setContentSize(host.fittingSize)
        window.orderFront(nil)
        defer {
            if let sheet = window.attachedSheet { window.endSheet(sheet) }
            window.orderOut(nil)
        }
        settle()

        // The first press after the view appears is the case that failed: nothing
        // has re-evaluated the view body since it was created. The hosted suite
        // has no accessibility client, so SwiftUI publishes no element tree to
        // look the button up in. Probe the leading edge of the content with real
        // mouse events instead: the preview button is the only control in this
        // state, and a probe that lands on text changes nothing.
        var buttonY = CGFloat(20) // The padding above the content holds no control.
        while window.attachedSheet == nil, buttonY < host.bounds.height {
            try click(at: NSPoint(x: 44, y: buttonY), in: host)
            // A press that landed attaches the sheet a few run-loop turns later.
            // Wait with a bound, so a slow machine is not mistaken for a miss
            // and pressed a second time.
            let landed = Date().addingTimeInterval(0.25)
            while window.attachedSheet == nil, Date() < landed { settle(for: 0.02) }
            if window.attachedSheet == nil { buttonY += 6 }
        }
        let first = try XCTUnwrap(window.attachedSheet, "A press on the preview button must present the sheet")
        // The filled preview is 520 points wide; an empty sheet collapses to a stub.
        waitForWidth(of: first)
        XCTAssertGreaterThanOrEqual(first.frame.width, 500, "The first press must not present an empty sheet")
        XCTAssertFalse(FileManager.default.fileExists(atPath: settings.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: manifest.path))

        // Cancel is the sheet's Escape action. It closes the sheet and writes nothing.
        try press(keyCode: 53, characters: "\u{1B}", in: first)
        try waitForSheet(on: window, presented: false)
        XCTAssertEqual(fixture.claude.statuslineSetupState, .notInstalled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: settings.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: manifest.path))

        // A second press builds a fresh preview; Return is the install action.
        try click(at: NSPoint(x: 44, y: buttonY), in: host)
        try waitForSheet(on: window, presented: true)
        let second = try XCTUnwrap(window.attachedSheet)
        waitForWidth(of: second)
        XCTAssertGreaterThanOrEqual(second.frame.width, 500)
        try press(keyCode: 36, characters: "\r", in: second)
        try waitForSheet(on: window, presented: false)
        XCTAssertEqual(fixture.claude.statuslineSetupState, .installed)
        XCTAssertTrue(FileManager.default.fileExists(atPath: manifest.path))
        let written = try Data(contentsOf: settings)
        XCTAssertNil(written.range(of: Data(#"\/"#.utf8)), "The settings file must not escape slashes")
        let line = try XCTUnwrap((JSONSerialization.jsonObject(with: written) as? [String: Any])?["statusLine"]
            as? [String: Any])
        let command = try XCTUnwrap(line["command"] as? String)
        XCTAssertTrue(command.contains(executable.path))
        XCTAssertTrue(command.contains(ClaudeStatuslineBridge.argument))
    }

    func testConflictSetupRenderingKeepsCurrentCommandAndRecoveryFiles() throws {
        let directory = try temporaryDirectory()
        print("CODEX94_PROVIDER_RENDER_DIR=\(directory.path)")
        let state = directory.appendingPathComponent("isolated-state")
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        let fixture = try makeFixture(directory: state)
        defer { fixture.cleanUp() }
        let settings = state.appendingPathComponent("settings.json")
        let executable = state.appendingPathComponent("SyntheticCodex94")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        try Data(#"{"statusLine":{"type":"command","command":"printf original"},"unrelated":true}"#.utf8).write(to: settings)
        let preview = try fixture.claude.previewStatuslineInstall()
        try fixture.claude.installStatusline(preview)
        XCTAssertEqual(fixture.claude.statuslineSetupState, .installed)
        let current = Data(#"{"statusLine":{"type":"command","command":"printf user-changed"},"unrelated":true}"#.utf8)
        try current.write(to: settings)
        fixture.claude.refreshSetupState()
        XCTAssertEqual(fixture.claude.statuslineSetupState, .conflict)
        let support = state.appendingPathComponent("bridge")
        let recoveryFiles = try FileManager.default.contentsOfDirectory(at: support, includingPropertiesForKeys: nil)
        let before = try Dictionary(uniqueKeysWithValues: recoveryFiles.map { ($0.lastPathComponent, try Data(contentsOf: $0)) })
        XCTAssertTrue(before.keys.contains("statusline-installation.json"))
        for language in [LanguagePreference.english, .simplifiedChinese] {
            let size = try render(
                ClaudeStatuslineSetupView(store: fixture.claude, language: language), width: 360, dark: false,
                language: language, name: "setup-conflict-\(language.rawValue)", output: directory
            )
            XCTAssertLessThan(size.height, 420)
            XCTAssertEqual(fixture.claude.statuslineSetupState, .conflict)
            XCTAssertEqual(try Data(contentsOf: settings), current,
                           "Showing conflict UI cannot modify the user's replacement command")
            for file in recoveryFiles {
                XCTAssertEqual(try Data(contentsOf: file), before[file.lastPathComponent],
                               "Showing the confirmation entry cannot release a record or remove backups")
            }
        }
        // Exercise the synthetic backend transition separately; this is not a
        // claim that a native confirmation dialog was clicked by the test.
        try fixture.claude.forgetConflictingStatuslineInstallation()
        XCTAssertEqual(fixture.claude.statuslineSetupState, .notInstalled)
        XCTAssertEqual(try Data(contentsOf: settings), current)
        let next = try fixture.claude.previewStatuslineInstall()
        XCTAssertEqual(next.originalCommand, "printf user-changed")
        XCTAssertTrue(next.preservesExistingStatusline)
        for file in recoveryFiles where file.lastPathComponent != "statusline-installation.json" {
            XCTAssertEqual(try Data(contentsOf: file), before[file.lastPathComponent])
        }
        _ = try render(ClaudeStatuslineSetupView(store: fixture.claude, language: .english), width: 360, dark: false,
                       language: .english, name: "setup-after-forgetting-record", output: directory)
    }

    func testDifferentConfigurationSetupExplainsRecoveryWithoutChangingFiles() throws {
        let directory = try temporaryDirectory()
        let fixture = try makeFixture(directory: directory)
        defer { fixture.cleanUp() }
        let executable = directory.appendingPathComponent("SyntheticCodex94")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        try fixture.claude.installStatusline(fixture.claude.previewStatuslineInstall())
        let manifestURL = directory.appendingPathComponent("bridge/statusline-installation.json")
        var manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: manifestURL)) as? [String: Any])
        manifest["settingsPath"] = directory.appendingPathComponent("other-profile/settings.json").path
        let bytes = try JSONSerialization.data(withJSONObject: manifest)
        try bytes.write(to: manifestURL)
        fixture.claude.refreshSetupState()
        XCTAssertEqual(fixture.claude.statuslineSetupState, .differentConfiguration)
        for language in [LanguagePreference.english, .simplifiedChinese] {
            let size = try render(ClaudeStatuslineSetupView(store: fixture.claude, language: language), width: 360, dark: false,
                language: language, name: "setup-different-configuration-\(language.rawValue)", output: directory)
            XCTAssertLessThan(size.height, 460)
            XCTAssertEqual(try Data(contentsOf: manifestURL), bytes,
                           "Showing recovery instructions must not rewrite a different configuration's manifest")
        }
    }

    func testUnstableAppLocationExplainsTheRequirementAndKeepsRemovalAvailable() throws {
        for state in [ClaudeStatuslineSetupState.notInstalled, .installed, .conflict, .differentConfiguration] {
            XCTAssertEqual(ClaudeStatuslineSetupView.canPreviewInstall(state: state, stableInstall: true),
                           state == .notInstalled)
            XCTAssertFalse(ClaudeStatuslineSetupView.canPreviewInstall(state: state, stableInstall: false))
            XCTAssertEqual(ClaudeStatuslineSetupView.showsInstallRequirement(state: state, stableInstall: false),
                           state == .notInstalled)
            XCTAssertFalse(ClaudeStatuslineSetupView.showsInstallRequirement(state: state, stableInstall: true))
        }
        XCTAssertEqual(ClaudeQuotaIssue.stableInstallRequired.localizationKey, "claude.setup.installRequired")
        let directory = try temporaryDirectory()
        let fixture = try makeFixture(directory: directory, stableInstall: false)
        defer { fixture.cleanUp() }
        // The same synthetic state seen by a stably installed App: every rendered
        // difference between the two stores is the stable-install decision.
        let stableDirectory = try temporaryDirectory()
        let stable = try makeFixture(directory: stableDirectory, stableInstall: true)
        defer { stable.cleanUp() }
        let settings = directory.appendingPathComponent("settings.json")
        let bytes = Data(#"{"statusLine":{"type":"command","command":"printf original"}}"#.utf8)
        try bytes.write(to: settings)
        try bytes.write(to: stableDirectory.appendingPathComponent("settings.json"))
        let manifest = directory.appendingPathComponent("bridge/statusline-installation.json")
        fixture.claude.refreshSetupState()
        stable.claude.refreshSetupState()
        XCTAssertFalse(fixture.claude.canInstallStatusline)
        XCTAssertTrue(stable.claude.canInstallStatusline)
        XCTAssertEqual(fixture.claude.statuslineSetupState, .notInstalled)
        XCTAssertEqual(stable.claude.statuslineSetupState, .notInstalled)
        XCTAssertTrue(ClaudeStatuslineSetupView.showsInstallRequirement(
            state: fixture.claude.statuslineSetupState, stableInstall: fixture.claude.canInstallStatusline
        ))
        XCTAssertThrowsError(try fixture.claude.previewStatuslineInstall()) {
            XCTAssertEqual($0 as? ClaudeQuotaIssue, .stableInstallRequired)
        }
        // The caption exists only when unstable, so the rendered view must grow
        // by at least its one line. Height cannot show the disabled button: that
        // wiring is covered by canPreviewInstall above, not by this rendering.
        let captionLine = NSLayoutManager().defaultLineHeight(for: .preferredFont(forTextStyle: .caption1))
        XCTAssertGreaterThan(captionLine, 8)
        for language in [LanguagePreference.english, .simplifiedChinese] {
            let text = StatusAccessibilityString.localized(
                "claude.setup.installRequired", language: language, bundle: .main
            )
            XCTAssertNotEqual(text, "claude.setup.installRequired")
            XCTAssertTrue(text.contains("/Applications/Codex94.app"))
            XCTAssertTrue(text.contains("~/Applications/Codex94.app"))
            let size = try render(ClaudeStatuslineSetupView(store: fixture.claude, language: language), width: 360, dark: false,
                language: language, name: "setup-install-required-\(language.rawValue)", output: directory)
            XCTAssertLessThan(size.height, 420)
            let stableSize = try render(ClaudeStatuslineSetupView(store: stable.claude, language: language), width: 360, dark: false,
                language: language, name: "setup-install-allowed-\(language.rawValue)", output: stableDirectory)
            XCTAssertGreaterThanOrEqual(size.height - stableSize.height, captionLine - 0.5,
                                        "The requirement caption must be laid out when unstable: \(language.rawValue)")
        }
        XCTAssertEqual(try Data(contentsOf: settings), bytes)
        XCTAssertFalse(FileManager.default.fileExists(atPath: manifest.path))

        // A connection made while the App was installed stays removable from anywhere.
        for root in [directory, stableDirectory] {
            let executable = root.appendingPathComponent("SyntheticCodex94")
            try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
            let installed = ClaudeStatuslineInstaller(
                settingsURL: root.appendingPathComponent("settings.json"),
                cache: ClaudeStatuslineCache(fileURL: root.appendingPathComponent("claude-quota.json")),
                executableURL: executable, supportDirectory: root.appendingPathComponent("bridge"),
                stableInstall: true
            )
            try installed.install(installed.previewInstall())
        }
        fixture.claude.refreshSetupState()
        stable.claude.refreshSetupState()
        XCTAssertEqual(fixture.claude.statuslineSetupState, .installed)
        XCTAssertEqual(stable.claude.statuslineSetupState, .installed)
        XCTAssertFalse(ClaudeStatuslineSetupView.showsInstallRequirement(
            state: fixture.claude.statuslineSetupState, stableInstall: fixture.claude.canInstallStatusline
        ), "An existing connection is not asked to move the App before it can be removed")
        // No caption once installed: the App location changes nothing on screen.
        for language in [LanguagePreference.english, .simplifiedChinese] {
            let size = try render(ClaudeStatuslineSetupView(store: fixture.claude, language: language), width: 360, dark: false,
                language: language, name: "setup-installed-outside-applications-\(language.rawValue)",
                output: directory)
            let stableSize = try render(ClaudeStatuslineSetupView(store: stable.claude, language: language), width: 360, dark: false,
                language: language, name: "setup-installed-\(language.rawValue)", output: stableDirectory)
            XCTAssertEqual(size.height, stableSize.height, accuracy: 0.5, language.rawValue)
        }
        try fixture.claude.removeStatusline()
        XCTAssertEqual(fixture.claude.statuslineSetupState, .notInstalled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: manifest.path))
        let restored = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: settings)) as? [String: Any])
        XCTAssertEqual((restored["statusLine"] as? [String: Any])?["command"] as? String, "printf original")
    }

    private func card(snapshot: QuotaSnapshot?, source: ClaudeQuotaSource?, now: Date,
                      issue: ClaudeQuotaIssue? = nil, language: LanguagePreference = .english) -> ClaudeQuotaCardContent {
        ClaudeQuotaCardContent(
            snapshot: snapshot, source: source, reportedAt: snapshot?.fetchedAt, issue: issue,
            isRefreshing: false, isEnabled: true, language: language, now: now,
            palette: .resolve(.system, scheme: .light), refresh: {}, openSetup: {},
            timeZone: TimeZone(secondsFromGMT: 0)!
        )
    }

    private func claudeSnapshot(weeklyOnly: Bool = false, used: Double = 4.6) throws -> QuotaSnapshot {
        let windows = try (weeklyOnly ? [QuotaWindowKind.weekly] : [.fiveHour, .weekly]).map { kind in
            try XCTUnwrap(QuotaWindowSnapshot(
                kind: kind, fractionalUsedPercent: used, windowMinutes: kind == .fiveHour ? 300 : 10_080,
                resetsAt: reportedAt.addingTimeInterval(20_000)
            ))
        }
        return QuotaSnapshot(
            buckets: [QuotaBucketSnapshot(limitID: "claude", limitName: nil, planType: nil, windows: windows)],
            defaultLimitID: "claude", fetchedAt: reportedAt, account: nil, codex: nil, provider: .claude
        )
    }

    private func makeFixture(directory: URL, bothWindows: Bool = false,
                             claudeReportAge: TimeInterval = 10,
                             allowsCodexSetupFetch: Bool = false,
                             stableInstall: Bool = true,
                             sampleReport: ClaudeQuotaReport? = nil) throws -> ProviderFixture {
        let domain = "Codex94ProviderViewTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        let preferences = PreferencesStore(defaults: defaults)
        preferences.claudeCLIUsageEnabled = true // This fixture injects a synthetic fetcher.
        preferences.hasChosenIdentityMode = true
        preferences.identityMode = .quotaOnly
        preferences.language = .english
        let notifications = ProviderViewNotificationService()
        let report = sampleReport ?? ClaudeQuotaReport(
            source: .cliUsage, reportedAt: reportedAt, receivedAt: reportedAt,
            windows: (bothWindows ? [ClaudeQuotaWindow(kind: .fiveHour, usedPercentage: 4.6,
                                                       resetsAt: reportedAt.addingTimeInterval(12_000))] : [])
                + [ClaudeQuotaWindow(kind: .weekly, usedPercentage: 47.5,
                                     resetsAt: reportedAt.addingTimeInterval(20_000))]
        )
        let claudeFetcher = ProviderViewClaudeFetcher(report: report)
        let cache = ClaudeStatuslineCache(fileURL: directory.appendingPathComponent("claude-quota.json"))
        let claude = ClaudeQuotaStore(
            preferences: preferences, cache: cache,
            installer: ClaudeStatuslineInstaller(settingsURL: directory.appendingPathComponent("settings.json"),
                                                 cache: cache, executableURL: directory.appendingPathComponent("SyntheticCodex94"),
                                                 supportDirectory: directory.appendingPathComponent("bridge"),
                                                 stableInstall: stableInstall),
            localCache: ClaudeLocalUsageCacheReader(fileURL: directory.appendingPathComponent("claude-state/.claude.json")),
            localReadScheduler: .immediate,
            fetcherFactory: { claudeFetcher },
            notificationController: NotificationController(service: notifications),
            now: { report.reportedAt.addingTimeInterval(claudeReportAge) },
            sleep: { _ in try await Task.sleep(for: .seconds(3_600)) }
        )
        let codexCache = SnapshotCache(fileURL: directory.appendingPathComponent("codex-quota.json"))
        let codex = QuotaSnapshot(
            buckets: [QuotaBucketSnapshot(limitID: "codex", limitName: nil, planType: "pro", windows:
                (bothWindows ? [QuotaWindowSnapshot(kind: .fiveHour, usedPercent: 14, windowMinutes: 300,
                                                    resetsAt: reportedAt.addingTimeInterval(12_000))] : [])
                + [QuotaWindowSnapshot(kind: .weekly, usedPercent: 68, windowMinutes: 10_080,
                                       resetsAt: reportedAt.addingTimeInterval(20_000))]
            )], defaultLimitID: "codex", fetchedAt: reportedAt, account: nil, codex: nil,
            resetCreditsAvailableCount: 3
        )
        let codexFetcher = ProviderViewCodexFetcher(result: allowsCodexSetupFetch ? codex : nil)
        if allowsCodexSetupFetch {
            let executable = directory.appendingPathComponent("codex-version-fixture")
            let script = "#!/bin/sh\nif [ \"$#\" -eq 1 ] && [ \"$1\" = '--version' ]; then\n"
                + "  printf '%s\\n' 'codex-cli 9.4.0'\n  exit 0\nfi\nexit 64\n"
            try script.write(to: executable, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
            preferences.manualCodexPath = executable.path
        }
        try codexCache.save(codex)
        let store = AppStore(
            preferences: preferences,
            launchAtLogin: LaunchAtLoginController(readStatus: { .notRegistered }, register: {}, unregister: {}, stableInstall: { false }),
            locator: CodexExecutableLocator(environment: ["PATH": ""], homeDirectory: directory, bundledAppRoots: []),
            fetcher: codexFetcher, cache: codexCache,
            hotKeyController: GlobalHotKeyController(service: ProviderViewHotKeyService()),
            notificationController: NotificationController(service: ProviderViewNotificationService()),
            claudeStore: claude
        )
        return ProviderFixture(store: store, preferences: preferences, claude: claude,
                               claudeFetcher: claudeFetcher, codexFetcher: codexFetcher,
                               notificationService: notifications, domain: domain, directory: directory)
    }

    private func assertSummaryLayout(fixture: ProviderFixture, language: LanguagePreference,
                                     dark: Bool, output: URL) throws {
        let summaries = ProviderQuotaSummaries(
            store: fixture.store, openDashboard: { _ in XCTFail("Measuring summaries must not navigate") },
            referenceDate: reportedAt.addingTimeInterval(900)
        ).codex94Environment(fixture.preferences)
        let host = NSHostingController(rootView: summaries)
        // Measure the actual production summary block at the scroll content's
        // 500 minus two 14pt insets, not the overall fixed popover height.
        let size = host.sizeThatFits(in: NSSize(width: 472, height: CGFloat.greatestFiniteMagnitude))
        XCTAssertEqual(size.width, 472, accuracy: 1)
        XCTAssertGreaterThan(size.height, 180)
        XCTAssertLessThanOrEqual(size.height + 28, 480,
                                "Both complete summaries and their outer insets must fit before any details")
        let name = "first-viewport-\(language.rawValue)-\(dark ? "dark" : "light")"
        let report: [String: Any] = [
            "method": "production-summary-stack-fitting-size", "summaryCount": 2,
            "contentWidth": Double(size.width), "summaryHeight": Double(size.height),
            "outerVerticalInsets": 28, "viewportHeight": 480,
            "bothSummariesFit": size.height + 28 <= 480,
            "nativeAXMeasured": false, "externalAUTAXVerificationRequired": true,
            "allDataSynthetic": true
        ]
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
            .write(to: output.appendingPathComponent(name + ".json"))
        _ = try render(
            QuotaPopoverView(store: fixture.store,
                             openDashboard: { _ in XCTFail("Rendering must not navigate") }, quit: {},
                             referenceDate: reportedAt.addingTimeInterval(900)),
            width: 500, dark: dark, language: language, name: name, output: output
        )
    }

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("Codex94ProviderRendering-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        return url
    }

    private func settle(for interval: TimeInterval = 0.05) {
        RunLoop.main.run(until: Date().addingTimeInterval(interval))
    }

    private func click(at point: NSPoint, in view: NSView) throws {
        let window = try XCTUnwrap(view.window)
        let location = view.convert(point, to: nil)
        let pressedAt = ProcessInfo.processInfo.systemUptime
        func event(_ type: NSEvent.EventType) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [],
                timestamp: type == .leftMouseDown ? pressedAt : pressedAt + 0.05,
                windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0
            ))
        }
        // Queue the release first, so a control that tracks the mouse in its own
        // event loop finds it; otherwise deliver it directly.
        NSApp.postEvent(try event(.leftMouseUp), atStart: false)
        window.sendEvent(try event(.leftMouseDown))
        while let release = NSApp.nextEvent(matching: .leftMouseUp, until: nil, inMode: .default, dequeue: true) {
            window.sendEvent(release)
        }
    }

    private func press(keyCode: UInt16, characters: String, in window: NSWindow) throws {
        let event = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: keyCode
        ))
        if !window.performKeyEquivalent(with: event) { window.sendEvent(event) }
    }

    /// A sheet may take a moment to reach its content size. An empty one never does.
    private func waitForWidth(of sheet: NSWindow) {
        let sized = Date().addingTimeInterval(2)
        while sheet.frame.width < 500, Date() < sized { settle() }
    }

    private struct SheetStateTimeout: Error { let expectedPresented: Bool }

    private func waitForSheet(on window: NSWindow, presented: Bool) throws {
        let deadline = Date().addingTimeInterval(3)
        while (window.attachedSheet != nil) != presented, Date() < deadline { settle() }
        guard (window.attachedSheet != nil) == presented else {
            throw SheetStateTimeout(expectedPresented: presented)
        }
    }

    @discardableResult
    private func render<Content: View>(_ content: Content, width: CGFloat, dark: Bool,
                                       language: LanguagePreference, name: String, output: URL,
                                       windowed: Bool = false, scale: Int? = nil) throws -> NSSize {
        let host = NSHostingView(rootView: content
            .frame(width: width).fixedSize(horizontal: true, vertical: true)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.locale, language.locale)
            .environment(\.colorScheme, dark ? .dark : .light))
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let window: NSWindow?
        if windowed {
            let container = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                                     styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                     backing: .buffered, defer: false)
            container.isReleasedWhenClosed = false
            container.title = "Codex94"
            container.toolbarStyle = .unifiedCompact
            container.appearance = host.appearance
            container.contentView = host
            window = container
        } else {
            window = nil
        }
        defer { window?.close() }
        var size = host.fittingSize
        var stablePasses = 0
        let deadline = Date().addingTimeInterval(1)
        // Geometry preferences arrive after the first layout. Capture the
        // settled production height, not the initial conservative viewport.
        while stablePasses < 3, Date() < deadline {
            host.frame = NSRect(origin: .zero, size: size)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            let next = host.fittingSize
            stablePasses = abs(next.height - size.height) < 0.5 && abs(next.width - size.width) < 0.5
                ? stablePasses + 1 : 0
            size = next
        }
        XCTAssertEqual(stablePasses, 3, "Synthetic screenshots require a settled layout")
        XCTAssertTrue(size.width.isFinite && size.height.isFinite)
        XCTAssertGreaterThan(size.height, 0)
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        let bitmap: NSBitmapImageRep
        if let scale {
            bitmap = try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width)) * scale,
                pixelsHigh: Int(ceil(size.height)) * scale, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ))
            bitmap.size = host.bounds.size
        } else {
            bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: output.appendingPathComponent(name + ".png"))
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        return size
    }
}

/// The hosted test process owns no key window, and AppKit asks the hit view
/// whether a press may pass through a window that is not key. Do not depend on
/// the system's own answer for a hosting view.
@MainActor
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Measure laid-out content in an independent, fixed viewport. A dry
/// sizeThatFits proposal can retain native switch estimates and fractional
/// text heights that differ from the scroll view's actual pixel geometry.
/// The ample fixed viewport is independent of the production height cap.
@MainActor
private final class ProviderNaturalContentMeasurement {
    private final class Geometry {
        var height: CGFloat = 0
    }

    private let geometry: Geometry
    private let host: NSView

    init<Content: View>(@ViewBuilder content: () -> Content) {
        let geometry = Geometry()
        self.geometry = geometry
        let content = content()
        host = NSHostingView(rootView: ScrollView {
            content
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .top)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { geometry.height = $0 }
        })
        host.frame = NSRect(x: 0, y: 0, width: 500, height: 1_200)
    }

    func height() -> CGFloat {
        host.layoutSubtreeIfNeeded()
        return ceil(geometry.height)
    }
}

@MainActor
private struct ProviderFixture {
    let store: AppStore
    let preferences: PreferencesStore
    let claude: ClaudeQuotaStore
    let claudeFetcher: ProviderViewClaudeFetcher
    let codexFetcher: ProviderViewCodexFetcher
    let notificationService: ProviderViewNotificationService
    let domain: String
    let directory: URL
    func cleanUp() {
        store.shutdown()
        UserDefaults(suiteName: domain)?.removePersistentDomain(forName: domain)
        try? FileManager.default.removeItem(at: directory)
    }
}

private actor ProviderViewClaudeFetcher: ClaudeQuotaFetching {
    let report: ClaudeQuotaReport
    private(set) var calls = 0
    init(report: ClaudeQuotaReport) { self.report = report }
    func fetch() async throws -> ClaudeQuotaReport { calls += 1; return report }
}
private actor ProviderViewCodexFetcher: QuotaFetching {
    private var result: QuotaSnapshot?
    private(set) var requestedModes: [IdentityMode] = []
    var calls: Int { requestedModes.count }
    init(result: QuotaSnapshot? = nil) { self.result = result }
    func setResult(_ value: QuotaSnapshot) { result = value }
    func fetch(executable: LocatedCodex, identityMode: IdentityMode) async throws -> QuotaSnapshot {
        requestedModes.append(identityMode)
        if let result { return result }
        XCTFail("Provider rendering must not fetch Codex")
        throw ConnectionIssue.unknown
    }
}
@MainActor
private final class ProviderViewNotificationService: QuotaNotificationServing {
    var permissionRequests = 0
    var deliveries = 0
    func authorization() async -> NotificationAuthorization { .notDetermined }
    func requestAuthorization() async throws -> Bool { permissionRequests += 1; return false }
    func deliver(title: String, body: String) async throws { deliveries += 1 }
}
@MainActor
private final class ProviderViewHotKeyService: GlobalHotKeyServing {
    func start(handler: @escaping @MainActor (GlobalHotKeyEvent) -> Void) -> Bool { XCTFail("No real hotkey registration"); return false }
    func register(_ hotKey: GlobalHotKey, identifier: UInt32) -> GlobalHotKeyIssue? { XCTFail("No real hotkey registration"); return .unavailable }
    func unregister(identifier: UInt32) -> Bool { true }
    func stop() {}
}

// Reuse both injected providers and the isolated version stub. No production
// executable, account data, login item or notification service is involved.
extension ProviderViewTests {
    func testThemeDashboardAndPopoverMatrix() async throws {
        let now = try XCTUnwrap(Calendar.current.date(from: DateComponents(
            year: 2037, month: 12, day: 31, hour: 16, minute: 10
        )))
        let report = ClaudeQuotaReport(
            source: .cliUsage, reportedAt: now, receivedAt: now,
            windows: [.init(kind: .fiveHour, usedPercentage: 24.5, resetsAt: now.addingTimeInterval(10_800)),
                      .init(kind: .weekly, usedPercentage: 82, resetsAt: now.addingTimeInterval(259_200))],
            modelLimits: [.init(modelName: "Fable", usedPercentage: 2, resetsAt: now.addingTimeInterval(86_400))]
        )
        let directory = try temporaryDirectory()
        let fixture = try makeFixture(directory: directory, allowsCodexSetupFetch: true, sampleReport: report)
        defer { fixture.cleanUp() }
        let output = try temporaryDirectory()
        print("CODEX94_THEME_RENDER_DIR=\(output.path)")
        let store = fixture.store
        let prefs = fixture.preferences
        prefs.menuBarQuotaSelection = .defaultBucket(.weekly)
        store.setMonitoringEnabled(true, for: .claude)

        for (offset, remaining) in [(30, 78), (26, 77), (18, 74), (14, 73), (6, 71), (0, 68)] {
            let primary = QuotaBucketSnapshot(limitID: "codex", limitName: nil, planType: "pro", windows: [
                .init(kind: .fiveHour, usedPercent: 100 - remaining, windowMinutes: 300,
                      resetsAt: now.addingTimeInterval(9_000)),
                .init(kind: .weekly, usedPercent: 68, windowMinutes: 10_080, resetsAt: now.addingTimeInterval(151_200))
            ])
            let model = QuotaBucketSnapshot(limitID: "spark", limitName: "GPT-5.3-Codex-Spark", planType: "pro",
                                             windows: [.init(kind: .weekly, usedPercent: 20, windowMinutes: 10_080,
                                                             resetsAt: now.addingTimeInterval(172_800))])
            await fixture.codexFetcher.setResult(QuotaSnapshot(
                buckets: [primary, model], defaultLimitID: "codex",
                fetchedAt: now.addingTimeInterval(-Double(offset) * 60),
                account: nil, codex: nil, resetCreditsAvailableCount: 3
            ))
            store.refresh(trigger: .manual)
            let deadline = Date().addingTimeInterval(5)
            while store.isRefreshing || fixture.claude.isRefreshing, Date() < deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertEqual(store.connectionState, .connected)
        }
        XCTAssertEqual(store.quotaTrends(for: store.viewedBucket)[.fiveHour]?.samples.count, 6)
        let initialCodex = await fixture.codexFetcher.calls
        let initialClaude = await fixture.claudeFetcher.calls
        let cache = directory.appendingPathComponent("codex-quota.json")
        let originalData = try Data(contentsOf: cache)
        let state = DashboardWindowState()
        let dashboard = DashboardView(store: store, windowState: state, chooseCodex: { XCTFail() },
                                      clearManualCodex: { XCTFail() }, quit: { XCTFail() },
                                      showFloatingWindow: { XCTFail() }, referenceDate: now)
        let menu = QuotaPopoverView(store: store, openDashboard: { _ in XCTFail() },
                                    quit: { XCTFail() }, referenceDate: now, showFloatingWindow: { XCTFail() })
        for language in [LanguagePreference.simplifiedChinese, .english] {
            prefs.language = language
            for dark in [false, true] {
                prefs.theme = dark ? .terminalDark : .terminalLight
                for theme in InterfaceTheme.allCases where theme != .classic {
                    prefs.interfaceTheme = theme
                    let board = QuotaBoard.current(store: store, popover: true, now: now, timeZone: .current,
                                                   style: InterfaceStyle(theme, scheme: dark ? .dark : .light))
                    XCTAssertEqual(board.readings.map(\.remaining), [68, 32, 75.5, 18])
                    let suffix = "\(theme.rawValue)-\(language.rawValue)-\(dark ? "dark" : "light")"
                    let small = language == .english
                    try autoreleasepool {
                        let measured = ProviderNaturalContentMeasurement {
                            ThemedPopoverContents(store: store, board: board, more: false,
                                                  openDashboard: { _ in XCTFail() }, quit: { XCTFail() },
                                                  collapse: { XCTFail() })
                                .environment(\.colorScheme, dark ? .dark : .light)
                                .environment(\.locale, language.locale)
                        }
                        settle()
                        let natural = measured.height()
                        print("THEME_VIEWPORT \(suffix) \(natural)")
                        XCTAssertGreaterThan(natural, 150, suffix)
                        XCTAssertLessThanOrEqual(natural, 480, suffix)
                        let size = try render(menu, width: 500, dark: dark, language: language,
                                              name: "panel-" + suffix, output: output,
                                              scale: small ? nil : 4)
                        XCTAssertEqual(size.width, 500, accuracy: 1)
                        XCTAssertLessThanOrEqual(size.height, 532, suffix)
                        XCTAssertGreaterThan(size.height, 210, suffix)
                        try render(dashboard.frame(height: small ? 600 : 810),
                                   width: small ? 900 : 1440, dark: dark, language: language,
                                   name: "board-" + suffix, output: output, windowed: true,
                                   scale: small ? nil : 2)
                    }
                }
            }
        }
        state.select(section: .display)
        try render(dashboard.frame(height: 720), width: 1280, dark: true, language: .english,
                   name: "themes-settings-en", output: output, windowed: true)
        prefs.language = .simplifiedChinese
        prefs.theme = .terminalLight
        prefs.interfaceTheme = .glacier
        try render(dashboard.frame(height: 600), width: 900, dark: false, language: .simplifiedChinese,
                   name: "themes-settings-zh", output: output, windowed: true)
        prefs.popoverTheme = .orbit
        let expanded = QuotaBoard.current(store: store, popover: true, now: now, timeZone: .current,
                                          style: InterfaceStyle(.orbit, scheme: .dark))
        try render(
            ThemedPopoverContents(store: store, board: expanded, more: true,
                                  openDashboard: { _ in XCTFail() }, quit: { XCTFail() }, collapse: { XCTFail() })
                .foregroundStyle(expanded.style.ink)
                .background(ThemeBackdrop(style: expanded.style)),
            width: 500, dark: true, language: .simplifiedChinese, name: "themes-more", output: output
        )
        prefs.popoverTheme = .ledger
        prefs.claudePopoverShowsFable = true
        store.setViewedBucket("spark")
        let compact = QuotaBoard.current(store: store, popover: true, now: now, timeZone: .current,
                                         style: InterfaceStyle(.ledger, scheme: .light))
        let overview = QuotaBoard.current(store: store, popover: false, now: now, timeZone: .current,
                                          style: InterfaceStyle(.glacier, scheme: .light))
        XCTAssertEqual(compact.service(.codex)?.windows.map(\.remaining), [80])
        XCTAssertEqual(overview.service(.codex)?.windows.map(\.remaining), [68, 32])
        try render(menu, width: 500, dark: false, language: .simplifiedChinese,
                   name: "themes-fable-panel", output: output)
        XCTAssertEqual(prefs.menuBarQuotaSelection, .defaultBucket(.weekly))
        XCTAssertEqual(try Data(contentsOf: cache), originalData)
        let finalCodex = await fixture.codexFetcher.calls
        let finalClaude = await fixture.claudeFetcher.calls
        XCTAssertEqual(initialCodex, finalCodex)
        XCTAssertEqual(initialClaude, finalClaude)
    }
}

extension ProviderViewTests {
    func testLivePickerUsesFiveThemesAndReturnsToClassicWithoutFetching() async throws {
        let fixture = try makeFixture(directory: temporaryDirectory())
        defer { fixture.cleanUp() }
        let prefs = fixture.preferences
        prefs.theme = .terminalDark
        prefs.popoverTheme = .ledger
        let host = FirstMouseHostingView(rootView: ThemePickerView(preferences: prefs)
            .frame(width: 1_040))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        settle()
        // At this width all six thumbnails occupy one row.
        for index in [1, 2, 3, 4, 5, 0] {
            let x = host.bounds.width * (CGFloat(index) + 0.5) / 6
            try click(at: NSPoint(x: x, y: host.isFlipped ? 60 : host.bounds.height - 60), in: host)
            settle()
            XCTAssertEqual(prefs.interfaceTheme, InterfaceTheme.allCases[index])
            XCTAssertEqual(prefs.resolvedPopoverTheme, .ledger)
            XCTAssertEqual(prefs.theme, .terminalDark)
        }
        let codex = await fixture.codexFetcher.calls
        let claude = await fixture.claudeFetcher.calls
        XCTAssertEqual(codex, 0)
        XCTAssertEqual(claude, 0)
    }

    func testThemedPartialDataAndSetupArePassive() async throws {
        let fixture = try makeFixture(directory: temporaryDirectory())
        defer { fixture.cleanUp() }
        let store = fixture.store
        let prefs = fixture.preferences
        prefs.claudeCLIUsageEnabled = false
        prefs.language = .simplifiedChinese
        let host = NSHostingController(rootView: QuotaPopoverView(
            store: store, openDashboard: { _ in XCTFail("No navigation on render") }, quit: { XCTFail() },
            referenceDate: reportedAt.addingTimeInterval(900), showFloatingWindow: { XCTFail() }
        ))
        let original = store.snapshot
        for mode in ["weekly-only", "both-waiting", "claude-only", "disabled"] {
            switch mode {
            case "both-waiting":
                prefs.hasChosenIdentityMode = false
                store.setMonitoringEnabled(true, for: .claude)
            case "claude-only": store.setMonitoringEnabled(false, for: .codex)
            case "disabled": store.setMonitoringEnabled(false, for: .claude)
            default: break
            }
            for theme in InterfaceTheme.allCases where theme != .classic {
                prefs.interfaceTheme = theme
                let board = QuotaBoard.current(store: store, popover: true, now: reportedAt.addingTimeInterval(900),
                                               timeZone: .gmt, style: InterfaceStyle(theme, scheme: .light))
                if mode == "weekly-only" {
                    XCTAssertEqual(board.readings.map(\.window.kind), [.weekly])
                    XCTAssertTrue(board.readings.allSatisfy(\.cached))
                    XCTAssertEqual(store.snapshot, original)
                } else {
                    XCTAssertTrue(board.readings.isEmpty)
                }
                settle(for: 0.02)
                let size = host.sizeThatFits(in: NSSize(width: 500, height: 1_200))
                XCTAssertEqual(size.width, 500, accuracy: 1)
                XCTAssertGreaterThan(size.height, 80)
                XCTAssertLessThanOrEqual(size.height, 532)
            }
        }
        let codex = await fixture.codexFetcher.calls
        let claude = await fixture.claudeFetcher.calls
        XCTAssertEqual(codex, 0)
        XCTAssertEqual(claude, 0)
    }
}

extension ProviderViewTests {
    func testReusedPanelReturnsToSummaryAfterClosingMore() async throws {
        let fixture = try makeFixture(directory: temporaryDirectory())
        defer { fixture.cleanUp() }
        fixture.preferences.interfaceTheme = .orbit
        let session = QuotaPopoverSession()
        let host = FirstMouseHostingView(rootView: QuotaPopoverView(
            store: fixture.store, openDashboard: { _ in XCTFail() }, quit: { XCTFail() },
            referenceDate: reportedAt, showFloatingWindow: { XCTFail() }, session: session
        ))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 600),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        settle()
        window.setContentSize(host.fittingSize)
        settle()
        let summary = host.fittingSize.height
        // Press the actual footer and keep the same root and hosting view alive.
        try click(at: NSPoint(x: host.bounds.maxX - 28, y: host.isFlipped ? host.bounds.maxY - 25 : 25), in: host)
        settle(for: 0.12)
        XCTAssertGreaterThan(abs(host.fittingSize.height - summary), 5, "More should change the measured contents")
        session.willClose()
        session.didClose()
        settle(for: 0.12)
        XCTAssertEqual(host.fittingSize.height, summary, accuracy: 1)
        let codex = await fixture.codexFetcher.calls
        let claude = await fixture.claudeFetcher.calls
        XCTAssertEqual(codex, 0)
        XCTAssertEqual(claude, 0)
    }

    func testHistoryWithChartAndFableFitsBeforeScrolling() async throws {
        let directory = try temporaryDirectory()
        let fixture = try makeFixture(directory: directory, claudeReportAge: 30_000, allowsCodexSetupFetch: true)
        defer { fixture.cleanUp() }
        let prefs = fixture.preferences
        prefs.claudeCLIUsageEnabled = false
        prefs.claudeMonitoringEnabled = true
        let local = try writeAutoCaptionCache(in: directory, includeModel: true, includeFiveHour: true)
        let original = try Data(contentsOf: local)
        fixture.claude.start()
        let history = try XCTUnwrap(fixture.claude.historicalReport)
        let now = reportedAt.addingTimeInterval(30_000)
        let store = fixture.store
        for offset in [30, 20, 10, 0] {
            let bucket = QuotaBucketSnapshot(limitID: "codex", limitName: nil, planType: "pro", windows: [
                .init(kind: .weekly, usedPercent: 70 - offset / 10, windowMinutes: 10_080,
                      resetsAt: now.addingTimeInterval(150_000))
            ])
            await fixture.codexFetcher.setResult(QuotaSnapshot(
                buckets: [bucket], defaultLimitID: "codex", fetchedAt: now.addingTimeInterval(-Double(offset) * 60),
                account: nil, codex: nil, resetCreditsAvailableCount: 0
            ))
            store.refresh(trigger: .manual)
            let deadline = Date().addingTimeInterval(5)
            while store.isRefreshing, Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertEqual(store.connectionState, .connected)
        }
        XCTAssertEqual(store.quotaTrends(for: store.viewedBucket)[.weekly]?.isVisible(at: now), true)
        let initialCodex = await fixture.codexFetcher.calls
        let output = try temporaryDirectory()
        print("CODEX94_THEME_ARCHIVE_DIR=\(output.path)")
        let panel = QuotaPopoverView(store: store, openDashboard: { _ in XCTFail() }, quit: { XCTFail() },
                                    referenceDate: now, resetTimeZone: .gmt, showFloatingWindow: { XCTFail() })
        for language in [LanguagePreference.simplifiedChinese, .english] {
            prefs.language = language
            for theme in InterfaceTheme.allCases where theme != .classic {
                prefs.interfaceTheme = theme
                prefs.claudePopoverShowsFable = true
                let board = QuotaBoard.current(store: store, popover: true, now: now, timeZone: .gmt,
                                               style: InterfaceStyle(theme, scheme: .light))
                XCTAssertNil(board.service(.claude))
                let name = "\(theme.rawValue)-\(language.rawValue)"
                for more in [false, true] {
                    let content = ThemedPopoverContents(store: store, board: board, more: more,
                                                        openDashboard: { _ in XCTFail() },
                                                        quit: { XCTFail() }, collapse: { XCTFail() })
                        .environment(\.locale, language.locale)
                    let measurement = ProviderNaturalContentMeasurement { content }
                    settle()
                    let height = measurement.height()
                    print("HISTORY_VIEWPORT \(name) more=\(more) \(height)")
                    XCTAssertGreaterThan(height, 180, name)
                    XCTAssertLessThanOrEqual(height, QuotaPopoverLayout.maximumProviderViewportHeight,
                                             "Keep history, actions and the details disclosure in view: \(name)")
                }
                if language == .simplifiedChinese {
                    let dark = theme == .nightfall || theme == .orbit
                    try render(panel, width: 500, dark: dark, language: language,
                               name: "history-" + name, output: output, scale: 2)
                }
            }
        }
        XCTAssertNil(fixture.claude.snapshot)
        XCTAssertEqual(fixture.claude.historicalReport, history)
        XCTAssertEqual(try Data(contentsOf: local), original)
        let codex = await fixture.codexFetcher.calls
        let claude = await fixture.claudeFetcher.calls
        XCTAssertEqual(codex, initialCodex)
        XCTAssertEqual(claude, 0)
    }

    func testThemedPanelsKeepClaudeHistoryOutOfCurrentReadings() async throws {
        let directory = try temporaryDirectory()
        let fixture = try makeFixture(directory: directory, bothWindows: true, claudeReportAge: 30_000)
        defer { fixture.cleanUp() }
        let prefs = fixture.preferences
        prefs.claudeCLIUsageEnabled = false
        prefs.claudeMonitoringEnabled = true
        let cache = try writeAutoCaptionCache(in: directory, includeModel: true, includeFiveHour: true)
        let before = try Data(contentsOf: cache)
        fixture.claude.start()
        let history = try XCTUnwrap(fixture.claude.historicalReport)
        let date = reportedAt.addingTimeInterval(30_000)
        let output = try temporaryDirectory()
        print("CODEX94_THEME_HISTORY_DIR=\(output.path)")
        let panel = QuotaPopoverView(store: fixture.store, openDashboard: { _ in XCTFail() }, quit: { XCTFail() },
                                     referenceDate: date, showFloatingWindow: { XCTFail() })
        for theme in InterfaceTheme.allCases where theme != .classic {
            prefs.interfaceTheme = theme
            prefs.claudePopoverShowsFable = true
            let board = QuotaBoard.current(store: fixture.store, popover: true, now: date, timeZone: .gmt,
                                           style: InterfaceStyle(theme, scheme: .light))
            XCTAssertNil(board.service(.claude))
            XCTAssertTrue(board.readings.allSatisfy { $0.id.provider == .codex && $0.cached && $0.trend == nil })
            let size = try render(panel, width: 500, dark: false, language: .english,
                                  name: "historical-" + theme.rawValue, output: output)
            XCTAssertEqual(size.width, 500, accuracy: 1)
            XCTAssertLessThanOrEqual(size.height, 532)
            XCTAssertNil(fixture.claude.snapshot)
            XCTAssertEqual(fixture.claude.historicalReport, history)
        }
        XCTAssertEqual(try Data(contentsOf: cache), before)
        let calls = await fixture.claudeFetcher.calls
        XCTAssertEqual(calls, 0)
    }
}

extension ProviderViewTests {
    func testThemedOverviewExposesLowModelWithoutChangingPanelSelection() async throws {
        let directory = try temporaryDirectory()
        let fixture = try makeFixture(directory: directory)
        defer { fixture.cleanUp() }
        let prefs = fixture.preferences
        prefs.codexMonitoringEnabled = false
        prefs.claudeMonitoringEnabled = true
        prefs.claudeCLIUsageEnabled = false
        prefs.interfaceTheme = .glacier
        prefs.language = .simplifiedChinese
        _ = try writeAutoCaptionCache(in: directory, includeModel: true, includeFiveHour: true)
        fixture.claude.start()
        let now = reportedAt.addingTimeInterval(10)
        let board = QuotaBoard.current(store: fixture.store, popover: true, now: now, timeZone: .gmt,
                                       style: InterfaceStyle(.glacier, scheme: .light))
        XCTAssertEqual(board.readings.map(\.remaining), [80, 60])
        let output = try temporaryDirectory()
        print("CODEX94_THEME_MODEL_DIR=\(output.path)")
        let overview = ThemedOverview(store: fixture.store, openSection: { _ in XCTFail() },
                                      referenceDate: now, timeZone: .gmt)
        try render(overview.frame(height: 600).background(ThemeBackdrop(style: board.style)),
                   width: 680, dark: false, language: prefs.language, name: "model-warning", output: output)
        XCTAssertFalse(prefs.claudePopoverShowsFable)
        let calls = await fixture.claudeFetcher.calls
        XCTAssertEqual(calls, 0)
    }
}
