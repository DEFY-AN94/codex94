import XCTest
@testable import Codex94

final class StatusPresentationTests: XCTestCase {
    private let lastSuccess = Date(timeIntervalSince1970: 1_900_000_000)

    func testHistoricalFormattingPreservesRawQuotaSourceAndOriginalTime() throws {
        let now = lastSuccess.addingTimeInterval(30_000)
        let report = ClaudeQuotaReport(source: .localCache, reportedAt: lastSuccess, receivedAt: lastSuccess,
            windows: [.init(kind: .weekly, usedPercentage: 100, resetsAt: lastSuccess.addingTimeInterval(60)),
                      .init(kind: .fiveHour, usedPercentage: 24.5, resetsAt: lastSuccess.addingTimeInterval(60))],
            modelLimits: [.init(modelName: "Synthetic model", usedPercentage: 0, resetsAt: now.addingTimeInterval(300))])
        let history = try XCTUnwrap(ClaudeQuotaHistoryPresentation(report: report, at: now))
        for language in [LanguagePreference.english, .simplifiedChinese] {
            let original = ClaudeQuotaHistoryFormatting.sourceTime(source: .localCache, reportedAt: lastSuccess,
                                                                   language: language, timeZone: TimeZone(secondsFromGMT: 0)!)
            let detail = ClaudeQuotaHistoryFormatting.summary(history, now: now, language: language,
                                                               timeZone: TimeZone(secondsFromGMT: 0)!)
            XCTAssertTrue(detail.contains(original))
            XCTAssertTrue(detail.contains("75.5%"))
            XCTAssertTrue(detail.contains("24.5%"))
            XCTAssertTrue(detail.contains("0%"))
            XCTAssertTrue(detail.contains("100%"), "Recorded values stay real, including a model whose reset is still future")
            XCTAssertTrue(detail.contains(StatusAccessibilityString.localized("claude.history.currentUnknown",
                                                                            language: language, bundle: .main)))
            XCTAssertTrue(detail.contains("Synthetic model"))
            let later = ClaudeQuotaHistoryFormatting.reportTime(history, now: now.addingTimeInterval(3_600),
                                                                language: language, timeZone: TimeZone(secondsFromGMT: 0)!)
            XCTAssertTrue(later.hasPrefix(original), "Rendering later changes relative age, not the original source timestamp")
            let monthLater = ClaudeQuotaHistoryFormatting.summary(
                history, now: lastSuccess.addingTimeInterval(30 * 86_400), language: language,
                timeZone: TimeZone(secondsFromGMT: 0)!
            )
            XCTAssertTrue(monthLater.contains(original), "Long-lived history must retain the source timestamp")
            XCTAssertTrue(monthLater.contains("75.5%") && monthLater.contains("24.5%"))
            XCTAssertTrue(monthLater.contains(language == .english ? "30 days ago" : "30 天前"), monthLater)
            XCTAssertEqual(history.reportedAt, lastSuccess)
        }
    }

    func testHistoricalAgeRejectsClockRollbackAndInvalidOrUnrepresentableIntervals() throws {
        let now = lastSuccess.addingTimeInterval(300)
        let report = ClaudeQuotaReport(source: .statusline, reportedAt: lastSuccess, receivedAt: lastSuccess,
            windows: [.init(kind: .weekly, usedPercentage: 10, resetsAt: lastSuccess.addingTimeInterval(60))])
        let history = try XCTUnwrap(ClaudeQuotaHistoryPresentation(report: report, at: now))
        let unknown = "Age unavailable"
        for invalidNow in [lastSuccess.addingTimeInterval(-1), Date(timeIntervalSince1970: .infinity),
                           Date(timeIntervalSince1970: -.infinity), Date(timeIntervalSince1970: 1e20)] {
            XCTAssertEqual(ClaudeQuotaHistoryFormatting.relativeAge(since: lastSuccess, now: invalidNow, language: .english), unknown)
        }
        XCTAssertEqual(ClaudeQuotaHistoryFormatting.relativeAge(since: Date(timeIntervalSince1970: .nan),
                                                                now: now, language: .english), unknown)
        let original = ClaudeQuotaHistoryFormatting.sourceTime(source: .statusline, reportedAt: lastSuccess, language: .english)
        let rollback = ClaudeQuotaHistoryFormatting.reportTime(history, now: lastSuccess.addingTimeInterval(-1), language: .english)
        XCTAssertTrue(rollback.hasPrefix(original))
        XCTAssertTrue(rollback.contains(unknown))
        XCTAssertFalse(rollback.contains("just now"))
    }

    func testAllConnectionIssuesMapToExpectedRecoveryDestination() {
        let expectations: [(ConnectionIssue, ConnectionRecoveryDestination)] = [
            (.codexNotFound, .connection),
            (.codexNotExecutable, .connection),
            (.invalidCodexVersion, .connection),
            (.processLaunchFailed, .connection),
            (.notLoggedIn, .connection),
            (.initializationTimedOut, .diagnostics),
            (.requestTimedOut, .diagnostics),
            (.totalTimedOut, .diagnostics),
            (.serverExited, .diagnostics),
            (.malformedResponse, .diagnostics),
            (.responseTooLarge, .diagnostics),
            (.serverError, .diagnostics),
            (.missingResult, .diagnostics),
            (.quotaUnavailable, .diagnostics),
            (.unsupportedQuotaWindow, .diagnostics),
            (.cacheFailure, .diagnostics),
            (.unknown, .diagnostics)
        ]

        XCTAssertEqual(expectations.count, ConnectionIssue.allCases.count)
        XCTAssertEqual(Set(expectations.map { $0.0 }), Set(ConnectionIssue.allCases))
        for (issue, expectedDestination) in expectations {
            XCTAssertEqual(issue.recoveryDestination, expectedDestination, issue.rawValue)
        }
    }

    func testRecoveryDestinationsUseExistingDashboardSections() {
        XCTAssertEqual(ConnectionRecoveryDestination.connection.dashboardSection, .connection)
        XCTAssertEqual(ConnectionRecoveryDestination.diagnostics.dashboardSection, .diagnostics)
        XCTAssertEqual(
            DashboardSection.primarySections,
            [.overview, .usage, .providers, .connection, .display, .startup, .diagnostics]
        )
    }

    func testStatusWithoutAnIssueHasNoRecoveryDestination() {
        let states: [ConnectionState] = [.idle, .refreshing, .connected]
        for state in states {
            let presentation = makePresentation(
                state: state,
                lastSuccessfulFetch: state == .connected ? lastSuccess : nil
            )
            XCTAssertNil(presentation.issue?.recoveryDestination)
        }
    }

    @MainActor
    func testOrdinaryDashboardOpenPreservesDefaultAndSelectedSection() {
        let windowState = DashboardWindowState()
        XCTAssertEqual(windowState.selection, .overview)

        windowState.select(section: nil)
        XCTAssertEqual(windowState.selection, .overview)

        windowState.selection = .about
        windowState.select(section: nil)
        XCTAssertEqual(windowState.selection, .about)

        windowState.selection = nil
        windowState.select(section: nil)
        XCTAssertNil(windowState.selection)
    }

    @MainActor
    func testDirectedDashboardOpenSelectsSectionForNewAndExistingState() {
        let windowState = DashboardWindowState()

        windowState.select(section: ConnectionRecoveryDestination.diagnostics.dashboardSection)
        XCTAssertEqual(windowState.selection, .diagnostics)

        windowState.selection = .display
        windowState.select(section: ConnectionRecoveryDestination.connection.dashboardSection)
        XCTAssertEqual(windowState.selection, .connection)

        for section in DashboardSection.allCases {
            windowState.select(section: section)
            XCTAssertEqual(windowState.selection, section)
            windowState.select(section: nil)
            XCTAssertEqual(windowState.selection, section)
        }
    }

    @MainActor
    func testRecoverySelectionDoesNotRequestWindowResizeOrChangeSizeState() {
        let windowState = DashboardWindowState()
        let initialWidth = windowState.currentWidth
        let initialHeight = windowState.currentHeight
        let initialPreset = windowState.selectedPreset
        var resizeRequests: [DashboardWindowSizePreset] = []
        windowState.setResizeHandler { resizeRequests.append($0) }

        windowState.select(section: .diagnostics)
        windowState.select(section: nil)
        windowState.select(section: .connection)

        XCTAssertTrue(resizeRequests.isEmpty)
        XCTAssertEqual(windowState.currentWidth, initialWidth)
        XCTAssertEqual(windowState.currentHeight, initialHeight)
        XCTAssertEqual(windowState.selectedPreset, initialPreset)
    }

    func testQuotaLevelThresholds() {
        let expectations: [(Int?, QuotaLevel)] = [
            (nil, .unknown),
            (0, .critical),
            (19, .critical),
            (20, .warning),
            (49, .warning),
            (50, .healthy),
            (100, .healthy)
        ]

        for (remainingPercent, expected) in expectations {
            XCTAssertEqual(
                QuotaLevel(remainingPercent: remainingPercent),
                expected,
                "remainingPercent=\(String(describing: remainingPercent))"
            )
        }
    }

    func testConnectionBadgeMatrixAndCachedDataRemainUnchanged() {
        let expectations: [(ConnectionState, Bool, Date?, ConnectionBadge, Bool)] = [
            (.idle, false, nil, .none, false),
            (.refreshing, false, nil, .refreshing, false),
            (.refreshing, true, nil, .refreshing, false),
            (.connected, false, lastSuccess, .none, false),
            (.connected, true, lastSuccess, .refreshing, false),
            (
                .stale(lastSuccess: lastSuccess, issue: .requestTimedOut),
                false,
                lastSuccess,
                .stale,
                true
            ),
            (
                .stale(lastSuccess: lastSuccess, issue: .requestTimedOut),
                true,
                lastSuccess,
                .refreshing,
                true
            ),
            (.unavailable(.notLoggedIn), false, nil, .unavailable, false),
            (.unavailable(.notLoggedIn), true, nil, .refreshing, false)
        ]

        for (state, isRefreshing, timestamp, expectedBadge, expectedCached) in expectations {
            let presentation = makePresentation(
                state: state,
                isRefreshing: isRefreshing,
                lastSuccessfulFetch: timestamp
            )
            XCTAssertEqual(presentation.connectionBadge, expectedBadge)
            XCTAssertEqual(presentation.usesCachedData, expectedCached)
        }
    }

    func testFreshnessMatrixUsesSnapshotTimestamp() {
        let expectations: [(ConnectionState, Bool, Date?, FreshnessDetail)] = [
            (.idle, false, nil, .none),
            (.connected, false, lastSuccess, .updated(lastSuccess)),
            (.connected, true, lastSuccess, .lastSuccess(lastSuccess)),
            (
                .stale(lastSuccess: lastSuccess, issue: .requestTimedOut),
                false,
                lastSuccess,
                .updated(lastSuccess)
            ),
            (
                .stale(lastSuccess: lastSuccess, issue: .requestTimedOut),
                true,
                lastSuccess,
                .lastSuccess(lastSuccess)
            ),
            (.unavailable(.notLoggedIn), false, nil, .noSuccessfulData),
            (.unavailable(.notLoggedIn), true, nil, .noSuccessfulDataYet),
            (.refreshing, false, nil, .noSuccessfulDataYet)
        ]

        for (state, isRefreshing, timestamp, expectedFreshness) in expectations {
            let presentation = makePresentation(
                state: state,
                isRefreshing: isRefreshing,
                lastSuccessfulFetch: timestamp
            )
            XCTAssertEqual(presentation.freshness, expectedFreshness)
        }
    }

    func testQuotaLevelIsIndependentFromConnectionState() {
        let stale = ConnectionState.stale(
            lastSuccess: lastSuccess,
            issue: .requestTimedOut
        )
        let expectations: [(Int, QuotaLevel)] = [
            (80, .healthy),
            (40, .warning),
            (10, .critical)
        ]

        for (remainingPercent, expectedLevel) in expectations {
            let connected = makePresentation(
                remainingPercent: remainingPercent,
                state: .connected,
                lastSuccessfulFetch: lastSuccess
            )
            let cached = makePresentation(
                remainingPercent: remainingPercent,
                state: stale,
                lastSuccessfulFetch: lastSuccess
            )
            let retryingCached = makePresentation(
                remainingPercent: remainingPercent,
                state: stale,
                isRefreshing: true,
                lastSuccessfulFetch: lastSuccess
            )

            XCTAssertEqual(connected.quotaLevel, expectedLevel)
            XCTAssertEqual(cached.quotaLevel, expectedLevel)
            XCTAssertEqual(retryingCached.quotaLevel, expectedLevel)
            XCTAssertEqual(cached.connectionBadge, .stale)
            XCTAssertEqual(retryingCached.connectionBadge, .refreshing)
        }
    }

    func testUnavailableWithoutQuotaStaysUnknownAndPreservesIssue() {
        let presentation = makePresentation(
            remainingPercent: nil,
            state: .unavailable(.notLoggedIn),
            lastSuccessfulFetch: nil
        )

        XCTAssertEqual(presentation.quotaLevel, .unknown)
        XCTAssertEqual(presentation.connectionBadge, .unavailable)
        XCTAssertFalse(presentation.usesCachedData)
        XCTAssertFalse(presentation.isIdle)
        XCTAssertNil(presentation.lastSuccess)
        XCTAssertEqual(presentation.freshness, .noSuccessfulData)
        XCTAssertEqual(presentation.issue, .notLoggedIn)
    }

    func testStaleRetryKeepsCachedContextWhileShowingRefresh() {
        let presentation = makePresentation(
            state: .stale(lastSuccess: lastSuccess, issue: .totalTimedOut),
            isRefreshing: true,
            lastSuccessfulFetch: lastSuccess
        )

        XCTAssertEqual(presentation.quotaLevel, .healthy)
        XCTAssertEqual(presentation.connectionBadge, .refreshing)
        XCTAssertTrue(presentation.usesCachedData)
        XCTAssertFalse(presentation.isIdle)
        XCTAssertEqual(presentation.lastSuccess, lastSuccess)
        XCTAssertEqual(presentation.freshness, .lastSuccess(lastSuccess))
        XCTAssertEqual(presentation.issue, .totalTimedOut)
    }

    func testIdleAndConnectedRemainDistinctWithoutVisibleBadge() {
        let idle = makePresentation(
            remainingPercent: nil,
            state: .idle,
            lastSuccessfulFetch: nil
        )
        let connected = makePresentation(
            state: .connected,
            lastSuccessfulFetch: lastSuccess
        )

        XCTAssertEqual(idle.connectionBadge, .none)
        XCTAssertTrue(idle.isIdle)
        XCTAssertEqual(idle.freshness, .none)
        XCTAssertEqual(connected.connectionBadge, .none)
        XCTAssertFalse(connected.isIdle)
        XCTAssertEqual(connected.freshness, .updated(lastSuccess))
    }

    func testMenuBarAccessibilitySummaryUsesEnglishQuotaConnectionAndFreshness() {
        let now = lastSuccess.addingTimeInterval(27 * 60)
        let presentation = makePresentation(
            remainingPercent: 32,
            state: .connected,
            lastSuccessfulFetch: lastSuccess
        )

        XCTAssertEqual(
            StatusAccessibilityString.quotaSummary(
                bucketName: "Codex",
                window: window(.weekly, remainingPercent: 32),
                presentation: presentation,
                now: now,
                language: .english
            ),
            "Codex, Weekly quota, 32% remaining, Reset time unavailable, Connected, updated 27 minutes ago"
        )
    }

    func testMenuBarAccessibilitySummaryUsesChineseRefreshingCachedContext() {
        let now = lastSuccess.addingTimeInterval(27 * 60)
        let presentation = makePresentation(
            remainingPercent: 100,
            state: .stale(lastSuccess: lastSuccess, issue: .requestTimedOut),
            isRefreshing: true,
            lastSuccessfulFetch: lastSuccess
        )

        XCTAssertEqual(
            StatusAccessibilityString.quotaSummary(
                bucketName: "GPT-5.3-Codex-Spark",
                window: window(.fiveHour, remainingPercent: 100),
                presentation: presentation,
                now: now,
                language: .simplifiedChinese
            ),
            "GPT-5.3-Codex-Spark, 5 小时额度, 剩余 100%, 重置时间不可用, 正在刷新, 缓存数据, 上次成功于 27 分钟前"
        )
    }

    func testMenuBarAccessibilitySummaryDistinguishesUnavailableAndRefreshingNoData() {
        let unavailable = makePresentation(
            remainingPercent: nil,
            state: .unavailable(.requestTimedOut),
            lastSuccessfulFetch: nil
        )
        let refreshing = makePresentation(
            remainingPercent: nil,
            state: .refreshing,
            isRefreshing: true,
            lastSuccessfulFetch: nil
        )

        XCTAssertEqual(
            StatusAccessibilityString.quotaSummary(
                bucketName: "Codex",
                window: nil,
                presentation: unavailable,
                now: lastSuccess,
                language: .english
            ),
            "Codex, Quota unavailable, Unavailable, no successful data"
        )
        XCTAssertEqual(
            StatusAccessibilityString.quotaSummary(
                bucketName: "Codex",
                window: nil,
                presentation: refreshing,
                now: lastSuccess,
                language: .english
            ),
            "Codex, Quota unavailable, Refreshing, no successful data yet"
        )
    }

    func testMenuBarAccessibilitySummaryClampsFutureTimestampToJustNow() {
        let future = lastSuccess.addingTimeInterval(60)
        let presentation = makePresentation(
            remainingPercent: 80,
            state: .connected,
            lastSuccessfulFetch: future
        )

        let label = StatusAccessibilityString.quotaSummary(
            bucketName: "Codex",
            window: window(.weekly, remainingPercent: 80),
            presentation: presentation,
            now: lastSuccess,
            language: .english
        )

        XCTAssertEqual(
            label,
            "Codex, Weekly quota, 80% remaining, Reset time unavailable, Connected, updated just now"
        )
        XCTAssertFalse(label.contains("limit-id"))
        XCTAssertFalse(label.contains("@"))
        XCTAssertFalse(label.contains("/Users/"))
    }

    func testAutomaticAttemptTextUsesLocalClockWithSecondsInBothLanguages() throws {
        let instant = Date(timeIntervalSince1970: 0)
        let kathmandu = try XCTUnwrap(TimeZone(secondsFromGMT: 5 * 3_600 + 45 * 60))
        XCTAssertEqual(ConnectionRecoveryText.nextAttempt(
            at: instant, language: .english, timeZone: kathmandu
        ), "Next automatic attempt: 05:45:00")
        XCTAssertEqual(ConnectionRecoveryText.nextAttempt(
            at: instant, language: .simplifiedChinese, timeZone: kathmandu
        ), "下次自动尝试：05:45:00")
        XCTAssertNil(ConnectionRecoveryText.nextAttempt(at: nil, language: .english))
        XCTAssertNil(QuotaFormatting.automaticRefreshTime(at: Date(timeIntervalSince1970: .infinity)))
    }

    func testAutomaticAttemptClockUsesTheDeadlineDSTOffset() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let parser = ISO8601DateFormatter()
        let before = try XCTUnwrap(parser.date(from: "2033-03-13T09:59:59Z"))
        let after = before.addingTimeInterval(1)
        XCTAssertEqual(QuotaFormatting.automaticRefreshTime(at: before, timeZone: zone), "01:59:59")
        XCTAssertEqual(QuotaFormatting.automaticRefreshTime(at: after, timeZone: zone), "03:00:00")
    }

    func testRecoveryContextUsesExistingReasonAndDoesNotPromiseWorkWhileRefreshing() throws {
        let utc = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let next = Date(timeIntervalSince1970: 5)
        let cached = makePresentation(
            state: .stale(lastSuccess: lastSuccess, issue: .requestTimedOut),
            lastSuccessfulFetch: lastSuccess
        )
        XCTAssertEqual(ConnectionRecoveryText.context(
            presentation: cached, nextAutomaticRefreshAt: next, language: .english, timeZone: utc
        ), "Codex timed out, Next automatic attempt: 00:00:05")
        XCTAssertEqual(ConnectionRecoveryText.context(
            presentation: cached, nextAutomaticRefreshAt: next, language: .simplifiedChinese, timeZone: utc
        ), "Codex 响应超时, 下次自动尝试：00:00:05")
        XCTAssertEqual(ConnectionRecoveryText.context(
            presentation: cached, nextAutomaticRefreshAt: nil, language: .english, timeZone: utc
        ), "Codex timed out")
        for presentation in [
            makePresentation(state: .connected, lastSuccessfulFetch: lastSuccess),
            makePresentation(state: .stale(lastSuccess: lastSuccess, issue: .unknown), lastSuccessfulFetch: lastSuccess),
            makePresentation(state: .stale(lastSuccess: lastSuccess, issue: .requestTimedOut),
                             isRefreshing: true, lastSuccessfulFetch: lastSuccess)
        ] {
            XCTAssertNil(ConnectionRecoveryText.context(
                presentation: presentation, nextAutomaticRefreshAt: next, language: .english
            ))
        }
    }

    private func makePresentation(
        remainingPercent: Int? = 80,
        state: ConnectionState,
        isRefreshing: Bool = false,
        lastSuccessfulFetch: Date?
    ) -> StatusPresentation {
        StatusPresentation(
            remainingPercent: remainingPercent,
            connectionState: state,
            isRefreshing: isRefreshing,
            lastSuccessfulFetch: lastSuccessfulFetch
        )
    }

    private func window(
        _ kind: QuotaWindowKind,
        remainingPercent: Int
    ) -> QuotaWindowSnapshot {
        QuotaWindowSnapshot(
            kind: kind,
            usedPercent: 100 - remainingPercent,
            windowMinutes: kind == .fiveHour ? 300 : 10_080,
            resetsAt: nil
        )
    }
}
