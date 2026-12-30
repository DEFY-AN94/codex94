import Combine
import Darwin
import Foundation
import XCTest
@testable import Codex94

@MainActor
final class ClaudeQuotaStoreTests: XCTestCase {
    func testLocalInspectionAndActualChangeTimesStaySeparateFromReportTime() throws {
        let f = try fixture(cliEnabled: false)
        let start = f.clock.read()
        let reset = start.addingTimeInterval(8_000)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: start, resetAt: reset)
        f.store.start()
        f.clock.advance(120)
        f.store.rereadPassiveSources()
        let check = f.store.sourceHealth(at: f.clock.read())
        XCTAssertEqual(check.lastLocalCheckAt, f.clock.read())
        XCTAssertEqual(check.reportedAt, start)
        XCTAssertNil(check.lastQuotaChangeAt)
        XCTAssertFalse(check.checkingLocalReports)
        let changed = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: 20, fetchedAt: changed, resetAt: reset)
        f.store.rereadPassiveSources()
        f.clock.advance(120)
        try writeLocalCache(f, fiveHourUsed: 20, fetchedAt: f.clock.read(), resetAt: reset.addingTimeInterval(-1))
        f.store.rereadPassiveSources()
        XCTAssertEqual(f.store.lastQuotaChangeAt, changed)
        XCTAssertEqual(f.store.reportedAt, f.clock.read())
        f.clock.advance(60)
        try writeLocalCache(f, fiveHourUsed: 80, fetchedAt: f.clock.read(), resetAt: reset,
                            account: "00000000-0000-4000-8000-000000000002")
        f.store.rereadPassiveSources()
        XCTAssertNil(f.store.lastQuotaChangeAt)
        XCTAssertEqual(f.factoryCalls.read(), 0)
    }

    func testAccountRestartDropsPendingReadsAndDoesNotReselectOldFiles() throws {
        let reads = ControlledLocalReads()
        let f = try fixture(cliEnabled: false, localReadScheduler: reads.scheduler)
        let date = f.clock.read()
        let reset = date.addingTimeInterval(8_000)
        try writeLocalCache(f, fiveHourUsed: 90, fetchedAt: date, resetAt: reset)
        try f.cache.capture(passivePayload(session: 1, used: 88, reset: Int(reset.timeIntervalSince1970)), at: date)
        let bytes = try Data(contentsOf: f.localCacheURL)
        f.store.start()
        reads.finish()
        XCTAssertNotNil(f.store.snapshot)
        f.store.readOnceWithCLI()
        f.store.rereadPassiveSources()
        f.store.restartAfterAccountChange()
        XCTAssertTrue(f.store.isCheckingLocalReports)
        XCTAssertNil(f.store.snapshot)
        reads.finish() // cancelled one-shot inspection
        XCTAssertNil(f.store.snapshot)
        reads.finish() // new passive inspection
        XCTAssertFalse(f.store.isCheckingLocalReports)
        XCTAssertTrue(f.store.awaitingAccountReport)
        XCTAssertNil(f.store.reportedAt)
        XCTAssertNil(f.store.historicalReport)
        XCTAssertTrue(f.store.quotaTrends.isEmpty)
        XCTAssertNil(f.store.pendingPassiveConfirmationID)
        XCTAssertEqual(f.store.localCacheState, .beforeAccountChange)
        XCTAssertFalse(f.preferences.claudeCLIUsageEnabled)
        XCTAssertEqual(try Data(contentsOf: f.localCacheURL), bytes)
        f.store.stop()
        f.store.start()
        reads.finish()
        XCTAssertNil(f.store.snapshot)
        f.clock.advance(120)
        try writeLocalCache(f, fiveHourUsed: 30, fetchedAt: f.clock.read(), resetAt: reset,
                            account: "00000000-0000-4000-8000-000000000002")
        f.store.rereadPassiveSources()
        reads.finish()
        XCTAssertFalse(f.store.awaitingAccountReport)
        XCTAssertEqual(f.store.quotaTrends[.fiveHour]?.samples.count, 1)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.remainingPercent, 70)
        XCTAssertEqual(f.factoryCalls.read(), 0)
    }

    func testManualSwitchRetiresDelayedCLIAndRequiresANewBridgeConfirmation() async throws {
        let f = try fixture(cliEnabled: false)
        let date = f.clock.read()
        let reset = Int(date.timeIntervalSince1970) + 7_200
        try f.cache.capture(passivePayload(session: 1, used: 1, reset: reset), at: date)
        f.store.start()
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 1 }
        f.store.restartAfterAccountChange()
        XCTAssertNil(f.store.reportedAt)
        XCTAssertNil(f.store.pendingPassiveConfirmationID)
        f.clock.advance(60)
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 99)))
        try await wait { !f.store.isRetiringCLI }
        XCTAssertNil(f.store.snapshot)
        XCTAssertNil(f.store.lastCLIReadAt)
        try f.cache.capture(passivePayload(session: 1, used: 21, reset: reset), at: f.clock.read())
        f.store.rereadPassiveSources()
        XCTAssertNil(f.store.snapshot)
        let id = try XCTUnwrap(f.store.pendingPassiveConfirmationID)
        f.store.adoptPendingPassiveReport(expectedConfirmationID: id)
        XCTAssertEqual(f.store.source, .statusline)
        XCTAssertEqual(f.factoryCalls.read(), 1)
    }

    func testManualAccountResetNeverStartsOptionalAutomaticCLI() throws {
        let f = try fixture(cliEnabled: true)
        let date = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: 17, fetchedAt: date, resetAt: date.addingTimeInterval(3_600))
        f.store.start()
        f.store.restartAfterAccountChange()
        f.store.rereadPassiveSources()
        XCTAssertTrue(f.preferences.claudeCLIUsageEnabled)
        XCTAssertTrue(f.store.awaitingAccountReport)
        XCTAssertEqual(f.factoryCalls.read(), 0)
    }

    func testPaceUsesReportTimeAndResetsOnAccountAndSourceChanges() throws {
        let f = try fixture(cliEnabled: false)
        let reset = f.clock.read().addingTimeInterval(8_000)
        for index in 0..<3 {
            if index > 0 { f.clock.advance(300) }
            try writeLocalCache(f, fiveHourUsed: 10 + Double(index), fetchedAt: f.clock.read(), resetAt: reset)
            if index == 0 { f.store.start() } else { f.store.rereadPassiveSources() }
            f.store.rereadPassiveSources()
            XCTAssertEqual(f.store.quotaTrends[.fiveHour]?.samples.count, index + 1)
        }
        XCTAssertNotNil(f.store.quotaTrends[.fiveHour]?.estimate(at: f.clock.read()))
        f.clock.advance(300)
        try f.cache.capture(passivePayload(session: 1, used: 13, reset: Int(reset.timeIntervalSince1970)), at: f.clock.read())
        f.store.rereadPassiveSources()
        XCTAssertEqual(f.store.source, .statusline)
        XCTAssertEqual(f.store.quotaTrends[.fiveHour]?.samples.count, 1)
        f.clock.advance(300)
        try writeLocalCache(f, fiveHourUsed: 14, fetchedAt: f.clock.read(), resetAt: reset)
        f.store.rereadPassiveSources()
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertEqual(f.store.quotaTrends[.fiveHour]?.samples.count, 1)
        f.clock.advance(300)
        try writeLocalCache(f, fiveHourUsed: 15, fetchedAt: f.clock.read(), resetAt: reset,
                            account: "00000000-0000-4000-8000-000000000002")
        f.store.rereadPassiveSources()
        XCTAssertEqual(f.store.quotaTrends[.fiveHour]?.samples.count, 1)
        f.store.stop()
        XCTAssertTrue(f.store.quotaTrends.isEmpty)
        XCTAssertEqual(f.factoryCalls.read(), 0)
    }

    func testBackgroundReadOfLargeSyntheticFilePrecedesAutomaticCLIAdmission() async throws {
        let f = try fixture(localReadScheduler: .background)
        let date = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: 42.5, fetchedAt: date, resetAt: date.addingTimeInterval(1_800))
        var data = try Data(contentsOf: f.localCacheURL)
        data.append(Data(repeating: 0x20, count: 2 * 1_048_576))
        try data.write(to: f.localCacheURL, options: .atomic)
        f.store.start()
        XCTAssertNil(f.store.snapshot, "The caller must return before delivering cache contents")
        try await wait { f.store.source == .localCache }
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 57.5)
        XCTAssertEqual(f.store.reportedAt, date)
        XCTAssertEqual(f.factoryCalls.read(), 0, "The fresh file must be considered before launching a CLI")
        XCTAssertEqual(try Data(contentsOf: f.localCacheURL), data)
    }

    func testRestartDoesNotDisplayPreviousQuotaWhileRecheckingIdentity() throws {
        let reads = ControlledLocalReads()
        let f = try fixture(cliEnabled: false, localReadScheduler: reads.scheduler)
        let date = f.clock.read()
        let reset = date.addingTimeInterval(1_800)
        try writeLocalCache(f, fiveHourUsed: 99, fetchedAt: date, resetAt: reset)
        f.store.start()
        reads.finish()
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.remainingPercent, 1)
        f.store.stop()
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: date, resetAt: reset,
                            account: "00000000-0000-4000-8000-000000000002")
        f.store.start()
        XCTAssertNil(f.store.snapshot)
        XCTAssertNil(f.store.source)
        XCTAssertNil(f.store.reportedAt)
        XCTAssertEqual(f.store.connectionState, .idle)
        XCTAssertEqual(f.store.sourceHealth(at: date).dataState, .unavailable)
        reads.finish()
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.remainingPercent, 90)
        XCTAssertEqual(f.store.connectionState, .connected)
        XCTAssertEqual(f.factoryCalls.read(), 0)
    }

    func testDelayedReadAndQueuedOneShotCannotCrossMonitoringRestart() throws {
        let reads = ControlledLocalReads()
        let f = try fixture(cliEnabled: false, localReadScheduler: reads.scheduler)
        let date = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: 99, fetchedAt: date, resetAt: date.addingTimeInterval(1_800))
        f.store.start()
        f.store.readOnceWithCLI()
        f.store.readOnceWithCLI()
        XCTAssertFalse(f.store.canReadOnceWithCLI)
        XCTAssertEqual(reads.count, 1)
        f.store.stop()
        try writeLocalCache(f, fiveHourUsed: 12, fetchedAt: date, resetAt: date.addingTimeInterval(1_800),
                            account: "00000000-0000-4000-8000-000000000002")
        f.store.start()
        reads.finish()
        XCTAssertNil(f.store.snapshot)
        reads.finish()
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.remainingPercent, 88)
        XCTAssertTrue(f.store.canReadOnceWithCLI)
        XCTAssertEqual(f.factoryCalls.read(), 0)
    }

    func testDelayedLocalReadHonorsOneExplicitClickWithoutRepeats() async throws {
        let reads = ControlledLocalReads()
        let f = try fixture(cliEnabled: false, localReadScheduler: reads.scheduler)
        f.store.start()
        f.store.readOnceWithCLI()
        f.store.rereadPassiveSources()
        f.store.readOnceWithCLI()
        reads.finish()
        XCTAssertFalse(f.store.canReadOnceWithCLI)
        XCTAssertEqual(f.factoryCalls.read(), 0)
        reads.finish()
        try await wait { await f.fetcher.count() == 1 }
        await f.fetcher.complete(.failure(.timedOut))
        try await wait { f.store.canReadOnceWithCLI }
        XCTAssertEqual(f.factoryCalls.read(), 1)
        XCTAssertEqual(reads.count, 0)
        XCTAssertFalse(f.preferences.claudeCLIUsageEnabled)
        XCTAssertNil(f.store.nextAutomaticRefreshAt)
    }

    func testInterruptedIdentityRequiresFreshStatuslineConfirmationEvenIfReplacementIsSuperseded() throws {
        for overlapped in [false, true] {
            let reads = ControlledLocalReads()
            let f = try fixture(cliEnabled: false, localReadScheduler: reads.scheduler)
            let date = f.clock.read()
            let reset = date.addingTimeInterval(3_600)
            try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: date, resetAt: reset)
            try f.cache.capture(passivePayload(session: 1, used: 20), at: date)
            f.store.start()
            reads.finish()
            XCTAssertEqual(f.store.source, .localCache)
            try FileManager.default.removeItem(at: f.localCacheURL)
            f.store.rereadPassiveSources()
            reads.finish()
            f.store.adoptPendingPassiveReport(expectedConfirmationID: try XCTUnwrap(f.store.pendingPassiveConfirmationID))
            XCTAssertEqual(f.store.source, .statusline)

            // B is readable after the gap. A second inspection catches an
            // unfinished rewrite either before or after B is delivered.
            try writeLocalCache(f, fiveHourUsed: 50, fetchedAt: date, resetAt: reset,
                                account: "00000000-0000-4000-8000-000000000002")
            f.store.rereadPassiveSources()
            if !overlapped { reads.finish() }
            try writeLocalCacheBytes(f, "{")
            f.store.rereadPassiveSources()
            if overlapped {
                reads.finish()
                XCTAssertNil(f.store.snapshot)
                XCTAssertNil(f.store.source)
            }
            reads.finish()
            XCTAssertEqual(f.store.localCacheState, .invalid)
            if overlapped {
                XCTAssertNil(f.store.snapshot)
                XCTAssertNil(f.store.source)
            } else {
                XCTAssertEqual(f.store.source, .localCache)
                XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.remainingPercent, 50)
            }
            XCTAssertTrue(f.store.passiveReportNeedsConfirmation, "overlapped = \(overlapped)")
            XCTAssertEqual(f.factoryCalls.read(), 0)
        }
    }

    func testInterruptedIdentityRejectsLateOneShotWhenReplacementIsSuperseded() async throws {
        let reads = ControlledLocalReads()
        let f = try fixture(cliEnabled: false, localReadScheduler: reads.scheduler)
        let date = f.clock.read()
        let reset = date.addingTimeInterval(3_600)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: date, resetAt: reset)
        f.store.start()
        reads.finish()
        try FileManager.default.removeItem(at: f.localCacheURL)
        f.store.rereadPassiveSources()
        reads.finish()
        XCTAssertNil(f.store.source)
        f.store.readOnceWithCLI()
        reads.finish()
        try await wait { await f.fetcher.count() == 1 }

        // The request started while the account was unknown. Observing
        // B must retire it even if the queued reread cannot decode B.
        try writeLocalCache(f, fiveHourUsed: 50, fetchedAt: date, resetAt: reset,
                            account: "00000000-0000-4000-8000-000000000002")
        f.store.rereadPassiveSources()
        try writeLocalCacheBytes(f, "{")
        f.store.rereadPassiveSources()
        reads.finish()
        XCTAssertTrue(f.store.isRetiringCLI)
        reads.finish()
        f.clock.advance(1)
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 99)))
        try await wait { !f.store.isRefreshing && !f.store.isRetiringCLI }
        XCTAssertNil(f.store.snapshot)
        XCTAssertNil(f.store.source)
        XCTAssertNil(f.store.lastCLIReadAt)
        XCTAssertEqual(f.factoryCalls.read(), 1)
    }

    func testSupersededLogoutOrAccountChangeStillRetiresThePreviousCLI() async throws {
        for change in ["logout", "missing", "replacement"] {
            let reads = ControlledLocalReads()
            let f = try fixture(cliEnabled: false, localReadScheduler: reads.scheduler)
            let date = f.clock.read()
            let reset = date.addingTimeInterval(3_600)
            try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: date, resetAt: reset)
            try f.cache.capture(passivePayload(session: 1, used: 20), at: date)
            f.store.start()
            reads.finish()
            f.store.readOnceWithCLI()
            reads.finish()
            try await wait { await f.fetcher.count() == 1 }

            // A completed file establishes the boundary. A concurrent reread
            // sees an incomplete rewrite and must not erase that evidence.
            if change == "logout" {
                try writeLocalCacheBytes(f, "{}")
            } else if change == "missing" {
                try FileManager.default.removeItem(at: f.localCacheURL)
            } else {
                try writeLocalCache(f, fiveHourUsed: 50, fetchedAt: date, resetAt: reset,
                                    account: "00000000-0000-4000-8000-000000000002")
            }
            f.store.rereadPassiveSources()
            try writeLocalCacheBytes(f, "{")
            f.store.rereadPassiveSources()
            reads.finish()
            XCTAssertNil(f.store.snapshot, change)
            XCTAssertTrue(f.store.isRetiringCLI, change)
            reads.finish()
            f.clock.advance(1)
            await f.fetcher.complete(.success(report(at: f.clock.read(), used: 99)))
            try await wait { !f.store.isRefreshing && !f.store.isRetiringCLI }
            XCTAssertNil(f.store.snapshot, change)
            XCTAssertNil(f.store.lastCLIReadAt, change)
            XCTAssertTrue(f.store.passiveReportNeedsConfirmation, change)
            XCTAssertEqual(f.factoryCalls.read(), 1)
        }
    }

    func testPassiveAccountChangeClearsTheCLIReadingStateWithoutWaitingForAPoll() async throws {
        let f = try fixture()
        let now = f.clock.read()
        let reset = now.addingTimeInterval(3_600)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: now.addingTimeInterval(-600), resetAt: reset)
        f.store.start()
        try await wait { await f.fetcher.count() == 1 }
        await f.fetcher.complete(.success(report(at: now, used: 20)))
        try await wait { !f.store.isRefreshing }

        // A passive reread retires the idle client without queuing an
        // automatic trigger. No timer fires in this fixture.
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 30, fetchedAt: f.clock.read(), resetAt: reset,
                            account: "00000000-0000-4000-8000-000000000002")
        f.store.rereadPassiveSources()
        XCTAssertTrue(f.store.isRetiringCLI)
        try await wait { !f.store.isRetiringCLI }
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertEqual(f.store.automaticReadState, .recentReport)
        XCTAssertTrue(f.store.canReadOnceWithCLI)
        XCTAssertEqual(f.factoryCalls.read(), 1)
    }

    func testSupersededSameAccountAndTornWritesKeepTheLastAcceptedReport() async throws {
        let reads = ControlledLocalReads()
        let f = try fixture(cliEnabled: false, localReadScheduler: reads.scheduler)
        let date = f.clock.read()
        let reset = date.addingTimeInterval(3_600)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: date, resetAt: reset)
        f.store.start()
        reads.finish()
        f.store.readOnceWithCLI()
        reads.finish()
        try await wait { await f.fetcher.count() == 1 }
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 90, fetchedAt: f.clock.read(), resetAt: reset)
        f.store.rereadPassiveSources()
        try writeLocalCacheBytes(f, "{")
        f.store.rereadPassiveSources()
        reads.finish()
        f.store.rereadPassiveSources()
        reads.finish()
        reads.finish()
        XCTAssertEqual(f.store.localCacheState, .invalid)
        XCTAssertEqual(f.store.reportedAt, date)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.remainingPercent, 90)
        XCTAssertTrue(f.store.isRefreshing)
        XCTAssertFalse(f.store.isRetiringCLI)
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 20)))
        try await wait { f.store.canReadOnceWithCLI }
        XCTAssertEqual(f.store.source, .cliUsage)
        XCTAssertEqual(f.factoryCalls.read(), 1)
    }

    func testDisablingAutomaticCLIRevokesQueuedClickButKeepsLocalInspection() throws {
        let reads = ControlledLocalReads()
        let f = try fixture(localReadScheduler: reads.scheduler)
        let date = f.clock.read()
        f.store.start()
        f.store.readOnceWithCLI()
        f.store.setCLIUsageEnabled(false)
        f.store.rereadPassiveSources()
        try writeLocalCache(f, fiveHourUsed: 25, fetchedAt: date, resetAt: date.addingTimeInterval(60))
        reads.finish()
        reads.finish()
        XCTAssertEqual(reads.count, 0)
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertTrue(f.store.canReadOnceWithCLI)
        XCTAssertEqual(f.store.automaticReadState, .disabled)
        XCTAssertEqual(f.factoryCalls.read(), 0)
    }

    func testSetupRefreshCannotRepublishRetainedBackupBeforeRestartInspection() throws {
        let reads = ControlledLocalReads()
        let f = try fixture(cliEnabled: false, localReadScheduler: reads.scheduler)
        let date = f.clock.read()
        try f.cache.capture(passivePayload(session: 1, used: 99), at: date)
        f.store.start()
        reads.finish()
        XCTAssertEqual(f.store.source, .statusline)
        f.store.stop()
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: f.clock.read(), resetAt: date.addingTimeInterval(500))
        f.store.start()
        f.store.refreshSetupState()
        XCTAssertNil(f.store.snapshot)
        XCTAssertNil(f.store.reportedAt)
        XCTAssertEqual(f.store.sourceHealth(at: f.clock.read()).dataState, .unavailable)
        reads.finish()
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.remainingPercent, 90)
        XCTAssertEqual(f.factoryCalls.read(), 0)
    }

    func testEnablingAutomaticCLIDuringWakeKeepsTheForcedTimeRecheck() throws {
        let reads = ControlledLocalReads()
        let f = try fixture(cliEnabled: false, localReadScheduler: reads.scheduler)
        let date = f.clock.read()
        let future = date.addingTimeInterval(5)
        try writeLocalCache(f, fiveHourUsed: 20, fetchedAt: future, resetAt: date.addingTimeInterval(500))
        f.store.start()
        reads.finish()
        XCTAssertEqual(f.store.localCacheState, .invalid)
        f.clock.advance(5)
        f.store.handleSystemWake(now: f.clock.read())
        f.store.setCLIUsageEnabled(true)
        reads.finish()
        reads.finish()
        XCTAssertEqual(f.store.localCacheState, .valid)
        XCTAssertEqual(f.store.reportedAt, future)
        XCTAssertEqual(f.store.automaticReadState, .recentReport)
        XCTAssertEqual(f.factoryCalls.read(), 0, "An eligible report must prevent an unnecessary CLI session")
    }

    func testWakeAndClockExpireVisibleQuotaBeforeSlowReadCompletes() throws {
        for wake in [true, false] {
            let reads = ControlledLocalReads()
            let f = try fixture(cliEnabled: false, localReadScheduler: reads.scheduler)
            let date = f.clock.read()
            try writeLocalCache(f, fiveHourUsed: 85, fetchedAt: date, resetAt: date.addingTimeInterval(60))
            f.store.start()
            reads.finish()
            XCTAssertNotNil(f.store.snapshot)
            f.clock.advance(60)
            if wake { f.store.handleSystemWake(now: f.clock.read()) }
            else { f.store.handleSystemClockChange(now: f.clock.read()) }
            XCTAssertNil(f.store.snapshot)
            XCTAssertEqual(f.store.historicalReport?.reportedAt, date)
            XCTAssertEqual(f.store.lastIssue, .noData)
            reads.finish()
            XCTAssertNil(f.store.snapshot)
            XCTAssertEqual(f.store.historicalReport?.reportedAt, date)
            XCTAssertEqual(f.factoryCalls.read(), 0)
        }
    }

    func testWakeOnlyExpiresElapsedWindowsAndAgesTheRemainingReportDuringInspection() throws {
        let reads = ControlledLocalReads()
        let f = try fixture(cliEnabled: false, localReadScheduler: reads.scheduler)
        let date = f.clock.read()
        let payload = Data(#"{"session_id":"00000000-0000-0000-0000-000000000001","rate_limits":{"five_hour":{"used_percentage":50,"resets_at":2000000060},"seven_day":{"used_percentage":20,"resets_at":2000003600}}}"#.utf8)
        try f.cache.capture(payload, at: date)
        f.store.start()
        reads.finish()
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.windows.count, 2)
        f.clock.advance(600)
        f.store.handleSystemWake(now: f.clock.read())
        XCTAssertNil(f.store.snapshot?.defaultBucket?.window(.fiveHour))
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.weekly)?.remainingPercent, 80)
        XCTAssertEqual(f.store.lastIssue, .staleData)
        XCTAssertNil(f.store.historicalReport)
        reads.finish()
        XCTAssertEqual(f.store.reportedAt, date)
        XCTAssertTrue(f.notifications.deliveries.isEmpty)
        XCTAssertEqual(f.factoryCalls.read(), 0)
    }

    func testCLIUsageOffNeverCreatesOrCallsFetcherAndKeepsPassiveCacheReadable() async throws {
        let fixture = try fixture(cliEnabled: false)
        let payload = Data(#"{"session_id":"00000000-0000-0000-0000-000000000001","rate_limits":{"five_hour":{"used_percentage":31.5,"resets_at":2000001000}}}"#.utf8)
        try fixture.cache.capture(payload, at: fixture.clock.read())
        let original = try Data(contentsOf: fixture.cache.fileURL)
        fixture.store.start()
        XCTAssertEqual(fixture.store.source, .statusline)
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 68.5)
        for trigger in [RefreshTrigger.launch, .manual, .popover, .background, .quotaReset, .automaticRetry, .preferenceChange, .systemWake] {
            fixture.store.refresh(trigger: trigger)
        }
        fixture.store.popoverWillOpen(now: fixture.clock.read().addingTimeInterval(120))
        fixture.store.handleSystemWake(now: fixture.clock.read())
        fixture.store.handleSystemClockChange(now: fixture.clock.read())
        fixture.clock.advance(1_100)
        try await poll(fixture)
        XCTAssertEqual(fixture.factoryCalls.read(), 0)
        let calls = await fixture.fetcher.count()
        XCTAssertEqual(calls, 0)
        XCTAssertNil(fixture.store.snapshot, "An expired passive report must not invent fresh quota")
        XCTAssertNil(fixture.store.nextAutomaticRefreshAt)
        XCTAssertFalse(fixture.store.isRefreshing)
        XCTAssertEqual(try Data(contentsOf: fixture.cache.fileURL), original)
    }

    func testUnboundReportsRequireConfirmationEvenForAPreviouslySelectedProducer() throws {
        let f = try fixture(cliEnabled: false, legacyInstallation: false)
        let payload = passivePayload(session: 1, used: 20)
        try f.cache.capture(payload, at: f.clock.read())
        f.preferences.setClaudePassiveProducerID(try ClaudeStatuslineParser.producerID(from: payload))
        f.store.start()
        XCTAssertNil(f.store.snapshot, "A saved producer does not bind an uninstalled stream to this configuration")
        XCTAssertTrue(f.store.passiveReportNeedsConfirmation)
        f.store.adoptPendingPassiveReport(expectedConfirmationID: try XCTUnwrap(f.store.pendingPassiveConfirmationID))
        XCTAssertEqual(f.store.source, .statusline)
        f.clock.advance(1)
        try f.cache.capture(passivePayload(session: 1, used: 21), at: f.clock.read())
        f.store.refresh()
        XCTAssertFalse(f.store.passiveReportNeedsConfirmation)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 79)
    }

    func testDifferentConfigurationCannotOverrideLocalDataOnAnyRefreshPath() async throws {
        let f = try fixture(cliEnabled: false, legacyInstallation: false, customConfiguration: true)
        let other = ClaudeStatuslineInstaller(cache: f.cache, executableURL: URL(fileURLWithPath: "/bin/echo"),
            supportDirectory: f.directory.appendingPathComponent("support"), environment: [:], homeDirectory: f.directory,
            stableInstall: true)
        try seedLegacyInstallation(other)
        let began = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: began.addingTimeInterval(20_000))
        try f.cache.capture(passivePayload(session: 1, used: 95), at: began.addingTimeInterval(1))
        f.preferences.setClaudePassiveProducerID(try ClaudeStatuslineParser.producerID(from: passivePayload(session: 1, used: 95)))
        f.clock.advance(1)
        var alerts = NotificationPreferences()
        alerts.isEnabled = true
        f.preferences.claudeNotifications = alerts
        f.store.start()
        XCTAssertEqual(f.store.statuslineSetupState, .differentConfiguration)
        for trigger in [RefreshTrigger.manual, .popover, .background, .systemWake, .preferenceChange] {
            f.clock.advance(1)
            try f.cache.capture(passivePayload(session: 1, used: 96), at: f.clock.read())
            f.store.refresh(trigger: trigger)
            XCTAssertEqual(f.store.source, .localCache)
            XCTAssertEqual(f.store.reportedAt, began)
            XCTAssertFalse(f.store.passiveReportNeedsConfirmation, "A known wrong configuration is not adoptable")
        }
        try await poll(f)
        f.store.handleSystemClockChange(now: f.clock.read())
        f.store.handleSystemWake(now: f.clock.read())
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertNil(f.store.historicalReport)
        XCTAssertTrue(f.notifications.deliveries.isEmpty)
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 1 }
        await f.fetcher.complete(.failure(.timedOut))
        try await wait { !f.store.isRefreshing }
        XCTAssertEqual(f.store.source, .localCache, "A failed one-time read cannot admit the other configuration")
        XCTAssertTrue(f.notifications.deliveries.isEmpty)
        try FileManager.default.removeItem(at: f.localCacheURL)
        f.store.refresh()
        XCTAssertNil(f.store.snapshot)
        XCTAssertEqual(f.store.lastIssue, .configurationConflict,
                       "An actual cross-directory installation remains a visible conflict")
    }

    func testReinstallationInvalidatesRetainedHistoryAndRejectsAnOldCacheGeneration() throws {
        let f = try fixture(cliEnabled: false, legacyInstallation: false)
        let first = try f.installer.previewInstall()
        try f.installer.install(first)
        try f.cache.capture(passivePayload(session: 1, used: 80, reset: 2_000_000_010), at: f.clock.read(),
                            installationID: first.installationID)
        f.store.start()
        XCTAssertEqual(f.store.source, .statusline)
        f.clock.advance(11)
        f.store.handleSystemClockChange(now: f.clock.read())
        XCTAssertNotNil(f.store.historicalReport)
        try f.store.removeStatusline()
        XCTAssertNil(f.store.snapshot)
        XCTAssertNil(f.store.historicalReport, "Retained history cannot outlive the installation that qualified it")
        XCTAssertEqual(f.store.statuslineSetupState, .notInstalled)
        XCTAssertNil(f.store.lastIssue, "Successful removal is not a configuration conflict")
        f.store.refresh()
        XCTAssertNil(f.store.lastIssue, "An intentionally retained retired cache is simply ignored")
        let second = try f.store.previewStatuslineInstall()
        try f.store.installStatusline(second)
        f.store.refresh()
        XCTAssertNil(f.store.source, "Reinstalling does not reinterpret an old cache as new evidence")
        XCTAssertFalse(f.store.passiveReportNeedsConfirmation)
        XCTAssertNil(f.store.lastIssue, "A valid new installation may be waiting for its first report")
        try f.cache.capture(passivePayload(session: 1, used: 30), at: f.clock.read(),
                            installationID: second.installationID)
        f.store.refresh()
        XCTAssertEqual(f.store.source, .statusline)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 70)
    }

    func testPendingConfirmationCannotCrossAnInstallationChange() throws {
        let f = try fixture(cliEnabled: false, legacyInstallation: false)
        try f.cache.capture(passivePayload(session: 1, used: 30), at: f.clock.read())
        f.store.start()
        let confirmationID = try XCTUnwrap(f.store.pendingPassiveConfirmationID)
        let preview = try f.installer.previewInstall()
        try f.installer.install(preview)
        f.store.adoptPendingPassiveReport(expectedConfirmationID: confirmationID)
        XCTAssertNil(f.store.snapshot)
        XCTAssertNil(f.store.historicalReport)
        XCTAssertFalse(f.store.passiveReportNeedsConfirmation)
    }

    func testRemovingAndReinstallingBridgeKeepsSameAccountNotificationBaseline() async throws {
        let f = try fixture(cliEnabled: false, legacyInstallation: false)
        var alerts = NotificationPreferences()
        alerts.isEnabled = true
        alerts.recoveryEnabled = true
        f.preferences.claudeNotifications = alerts
        let began = f.clock.read()
        let reset = began.addingTimeInterval(20_000)
        let first = try f.store.previewStatuslineInstall()
        try f.store.installStatusline(first)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: reset)
        f.store.start()
        f.clock.advance(1)
        try f.cache.capture(passivePayload(session: 1, used: 95, reset: Int(reset.timeIntervalSince1970)),
                            at: f.clock.read(), installationID: first.installationID)
        f.store.refresh()
        try await wait { f.notifications.deliveries.count == 1 }

        try f.store.removeStatusline()
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertEqual(f.store.reportedAt, began, "Removal falls back to the old source observation")
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 96, fetchedAt: f.clock.read(), resetAt: reset)
        try await poll(f)
        XCTAssertEqual(f.notifications.deliveries.count, 1,
                       "An installation retirement cannot rearm the same account's low-quota alert")

        let second = try f.store.previewStatuslineInstall()
        try f.store.installStatusline(second)
        f.clock.advance(1)
        try f.cache.capture(passivePayload(session: 1, used: 97, reset: Int(reset.timeIntervalSince1970)),
                            at: f.clock.read(), installationID: second.installationID)
        try await poll(f)
        XCTAssertEqual(f.store.source, .statusline)
        XCTAssertFalse(f.store.passiveReportNeedsConfirmation)
        XCTAssertEqual(f.notifications.deliveries.count, 1, "The same producer in a new installation retains cycle deduplication")

        // A genuine refill/new cycle must still recover and permit a later alert.
        let nextReset = reset.addingTimeInterval(20_000)
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: f.clock.read(), resetAt: nextReset)
        try await poll(f)
        try await wait { f.notifications.deliveries.count == 2 }
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 95, fetchedAt: f.clock.read(), resetAt: nextReset)
        try await poll(f)
        try await wait { f.notifications.deliveries.count == 3 }

        try f.store.removeStatusline()
        let third = try f.store.previewStatuslineInstall()
        try f.store.installStatusline(third)
        f.clock.advance(1)
        try f.cache.capture(passivePayload(session: 2, used: 10, reset: Int(nextReset.timeIntervalSince1970)),
                            at: f.clock.read(), installationID: third.installationID)
        try await poll(f)
        XCTAssertTrue(f.store.passiveReportNeedsConfirmation, "A different producer still requires explicit adoption")
        f.store.adoptPendingPassiveReport(expectedConfirmationID: try XCTUnwrap(f.store.pendingPassiveConfirmationID))
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(f.notifications.deliveries.count, 3, "Adopting a new stream establishes a baseline, not recovery")
        f.clock.advance(1)
        try f.cache.capture(passivePayload(session: 2, used: 95, reset: Int(nextReset.timeIntervalSince1970)),
                            at: f.clock.read(), installationID: third.installationID)
        try await poll(f)
        try await wait { f.notifications.deliveries.count == 4 }
        XCTAssertEqual(f.notifications.deliveries.last, f.notifications.deliveries.first,
                       "The new producer's later crossing delivers a low-quota alert, not a delayed recovery")
    }

    func testCLIOptionCoexistsWithPassiveDataAndDisablingItKeepsThePassiveReport() async throws {
        let fixture = try fixture()
        let payload = Data(#"{"session_id":"00000000-0000-0000-0000-000000000001","rate_limits":{"five_hour":{"used_percentage":50,"resets_at":2000010000}}}"#.utf8)
        try fixture.cache.capture(payload, at: fixture.clock.read())
        let cachedAt = fixture.clock.read()
        let original = try Data(contentsOf: fixture.cache.fileURL)
        fixture.store.start()
        fixture.store.readOnceWithCLI()
        XCTAssertEqual(fixture.store.source, .statusline, "Passive data is shown while the first CLI read is pending")
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 50)
        XCTAssertTrue(fixture.store.isRefreshing)
        try await wait { await fixture.fetcher.count() == 1 }
        fixture.clock.advance(1)
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 30)))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.source, .cliUsage, "A strictly newer CLI result replaces the passive report")
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 70)
        fixture.store.readOnceWithCLI()
        try await wait { await fixture.fetcher.count() == 2 }
        fixture.store.setCLIUsageEnabled(false)
        XCTAssertFalse(fixture.preferences.claudeCLIUsageEnabled)
        XCTAssertTrue(fixture.store.isEnabled)
        XCTAssertFalse(fixture.store.isRefreshing)
        XCTAssertNil(fixture.store.nextAutomaticRefreshAt)
        XCTAssertEqual(fixture.store.source, .statusline, "Disabling the option drops only the CLI data")
        XCTAssertEqual(fixture.store.reportedAt, cachedAt)
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 50)
        try await wait { fixture.fetcher.shutdowns.read() == 1 }
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 99)))
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(fixture.store.reportedAt, cachedAt, "A retired read cannot complete into the next generation")
        XCTAssertEqual(fixture.store.source, .statusline)
        XCTAssertEqual(try Data(contentsOf: fixture.cache.fileURL), original)
        XCTAssertTrue(fixture.notifications.deliveries.isEmpty)
        fixture.store.refresh()
        let disabledCalls = await fixture.fetcher.count()
        XCTAssertEqual(disabledCalls, 2)
        fixture.store.setCLIUsageEnabled(true)
        fixture.store.readOnceWithCLI()
        XCTAssertEqual(fixture.store.source, .statusline, "Re-enabling the option keeps the passive report visible while it reads")
        XCTAssertNotNil(fixture.store.snapshot)
        try await wait { await fixture.fetcher.count() == 3 }
        XCTAssertEqual(fixture.factoryCalls.read(), 2)
        fixture.clock.advance(1)
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 20)))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.source, .cliUsage)
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 80)
    }

    func testDisablingCLIUsageWithoutPassiveCacheClearsItsPreviousReport() async throws {
        let fixture = try fixture()
        fixture.store.start()
        try await wait { await fixture.fetcher.count() == 1 }
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 10)))
        try await wait { !fixture.store.isRefreshing }
        fixture.store.setCLIUsageEnabled(false)
        XCTAssertNil(fixture.store.snapshot)
        XCTAssertNil(fixture.store.source)
        XCTAssertNil(fixture.store.reportedAt)
        XCTAssertNil(fixture.store.lastIssue)
        XCTAssertNil(fixture.store.nextAutomaticRefreshAt)
        XCTAssertEqual(fixture.store.connectionState, .idle)
        XCTAssertTrue(fixture.preferences.claudeMonitoringEnabled)
    }

    func testCLIOptionChangesKeepNotificationWatermarkAndCycleDeduplication() async throws {
        let f = try fixture()
        var alerts = NotificationPreferences()
        alerts.isEnabled = true
        alerts.recoveryEnabled = true
        f.preferences.claudeNotifications = alerts
        let began = f.clock.read()
        let reset = began.addingTimeInterval(20_000)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: reset)
        f.store.start()
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 1 }
        f.clock.advance(1)
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 95, resetAt: reset)))
        try await wait { !f.store.isRefreshing && f.notifications.deliveries.count == 1 }

        f.store.setCLIUsageEnabled(false)
        XCTAssertEqual(f.store.reportedAt, began, "Source fallback retains the older observation time")
        try await wait { !f.store.isRetiringCLI }
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 96, fetchedAt: f.clock.read(), resetAt: reset)
        try await poll(f)
        XCTAssertEqual(f.notifications.deliveries.count, 1,
                       "The old high reading is not recovery and the new low reading is not a second alert")

        f.store.setCLIUsageEnabled(true)
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 2 }
        f.clock.advance(1)
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 97, resetAt: reset)))
        try await wait { !f.store.isRefreshing }
        f.store.setCLIUsageEnabled(false)
        try await wait { !f.store.isRetiringCLI }
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 98, fetchedAt: f.clock.read(), resetAt: reset)
        try await poll(f)
        XCTAssertEqual(f.notifications.deliveries.count, 1, "Repeated toggles do not rearm the same thresholds")

        let nextReset = reset.addingTimeInterval(20_000)
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: f.clock.read(), resetAt: nextReset)
        try await poll(f)
        try await wait { f.notifications.deliveries.count == 2 }
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 95, fetchedAt: f.clock.read(), resetAt: nextReset)
        try await poll(f)
        try await wait { f.notifications.deliveries.count == 3 }
    }

    func testCLIOptionChangeStillAllowsAnUnsentLowerThreshold() async throws {
        let f = try fixture()
        var alerts = NotificationPreferences()
        alerts.isEnabled = true
        f.preferences.claudeNotifications = alerts
        let began = f.clock.read()
        let reset = began.addingTimeInterval(20_000)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: reset)
        f.store.start()
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 1 }
        f.clock.advance(1)
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 85, resetAt: reset)))
        try await wait { !f.store.isRefreshing && f.notifications.deliveries.count == 1 }
        f.store.setCLIUsageEnabled(false)
        try await wait { !f.store.isRetiringCLI }
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 92, fetchedAt: f.clock.read(), resetAt: reset)
        try await poll(f)
        try await wait { f.notifications.deliveries.count == 2 }
    }

    func testResetUsesExistingPollingAfterGraceAndNeverInventsRecoveredQuota() async throws {
        let fixture = try fixture()
        fixture.preferences.claudeRefreshInterval = .thirtyMinutes
        let began = fixture.clock.read()
        let reset = began.addingTimeInterval(30)
        fixture.store.start()
        try await wait { await fixture.fetcher.count() == 1 }
        let windows = [ClaudeQuotaWindow(kind: .fiveHour, usedPercentage: 90, resetsAt: reset),
                       ClaudeQuotaWindow(kind: .weekly, usedPercentage: 85, resetsAt: reset)]
        await fixture.fetcher.complete(.success(ClaudeQuotaReport(source: .cliUsage, reportedAt: began,
            receivedAt: began, windows: windows)))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.nextAutomaticRefreshAt, began.addingTimeInterval(60))

        fixture.clock.advance(30)
        try await poll(fixture)
        XCTAssertNil(fixture.store.snapshot, "Expired windows disappear without pretending their remaining quota is 100%")
        XCTAssertEqual(fixture.store.lastIssue, .noData)
        var count = await fixture.fetcher.count()
        XCTAssertEqual(count, 1)
        fixture.clock.advance(4)
        try await poll(fixture)
        count = await fixture.fetcher.count()
        XCTAssertEqual(count, 1, "Reset grace has not elapsed")
        fixture.clock.advance(1)
        try await poll(fixture)
        count = await fixture.fetcher.count()
        XCTAssertEqual(count, 1, "Reset grace does not bypass the 60-second automatic minimum")
        fixture.clock.advance(25)
        try await poll(fixture)
        try await wait { await fixture.fetcher.count() == 2 }
        XCTAssertNil(fixture.store.snapshot)
        XCTAssertEqual(fixture.store.nextAutomaticRefreshAt, fixture.clock.read().addingTimeInterval(1_800))
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 77)))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 23)
        fixture.clock.advance(15)
        try await poll(fixture)
        count = await fixture.fetcher.count()
        XCTAssertEqual(count, 2, "Two windows sharing one target need only one accepted read")
    }

    func testManualReadConsumesSimultaneousResetAndBackgroundDeadlineWithoutFailureLoop() async throws {
        let fixture = try fixture()
        fixture.preferences.claudeRefreshInterval = .oneMinute
        let began = fixture.clock.read()
        fixture.store.start()
        try await wait { await fixture.fetcher.count() == 1 }
        await fixture.fetcher.complete(.success(report(at: began, used: 50, resetAt: began.addingTimeInterval(55))))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.nextAutomaticRefreshAt, began.addingTimeInterval(60))
        fixture.clock.advance(60)
        fixture.store.refresh()
        fixture.store.refresh(trigger: .quotaReset)
        fixture.store.refresh(trigger: .background)
        try await poll(fixture)
        try await wait { await fixture.fetcher.count() == 2 }
        await fixture.fetcher.complete(.failure(.timedOut))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.nextAutomaticRefreshAt, began.addingTimeInterval(120))
        for _ in 0..<3 {
            fixture.clock.advance(15)
            try await poll(fixture)
            let count = await fixture.fetcher.count()
            XCTAssertEqual(count, 2, "A failed reset read must not retry every poll")
        }
        fixture.clock.advance(15)
        try await poll(fixture)
        try await wait { await fixture.fetcher.count() == 3 }
        await fixture.fetcher.complete(.failure(.timedOut))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.nextAutomaticRefreshAt, began.addingTimeInterval(240))
    }

    func testReadStartedBeforeResetLeavesExactlyOneFollowupWhenOldReplyFinishesAfterReset() async throws {
        let fixture = try fixture()
        fixture.preferences.claudeRefreshInterval = .thirtyMinutes
        let began = fixture.clock.read()
        let reset = began.addingTimeInterval(30)
        fixture.store.start()
        try await wait { await fixture.fetcher.count() == 1 }
        await fixture.fetcher.complete(.success(report(at: began, used: 70, resetAt: reset)))
        try await wait { !fixture.store.isRefreshing }
        fixture.clock.advance(29)
        let requestStartedAt = fixture.clock.read()
        fixture.store.readOnceWithCLI()
        try await wait { await fixture.fetcher.count() == 2 }
        fixture.clock.advance(6)
        try await poll(fixture)
        var count = await fixture.fetcher.count()
        XCTAssertEqual(count, 2, "The due poll cannot overlap an accepted read")
        await fixture.fetcher.complete(.success(report(at: requestStartedAt, used: 70, resetAt: reset)))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.nextAutomaticRefreshAt, began.addingTimeInterval(95))
        XCTAssertNil(fixture.store.snapshot)
        fixture.clock.advance(60)
        try await poll(fixture)
        try await wait { await fixture.fetcher.count() == 3 }
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 12)))
        try await wait { !fixture.store.isRefreshing }
        fixture.clock.advance(15)
        try await poll(fixture)
        count = await fixture.fetcher.count()
        XCTAssertEqual(count, 3)
    }

    func testFirstCLIReplyWithAlreadyDueResetDoesNotImmediatelyRepeat() async throws {
        for hasWeekly in [false, true] {
            let fixture = try fixture()
            fixture.preferences.claudeRefreshInterval = .thirtyMinutes
            let began = fixture.clock.read()
            fixture.store.start()
            try await wait { await fixture.fetcher.count() == 1 }
            var windows = [ClaudeQuotaWindow(kind: .fiveHour, usedPercentage: 90,
                                            resetsAt: began.addingTimeInterval(-10))]
            if hasWeekly { windows.append(.init(kind: .weekly, usedPercentage: 40, resetsAt: began.addingTimeInterval(10_000))) }
            await fixture.fetcher.complete(.success(.init(source: .cliUsage, reportedAt: began,
                                                         receivedAt: began, windows: windows)))
            try await wait { !fixture.store.isRefreshing }
            XCTAssertNil(fixture.store.snapshot?.defaultBucket?.window(.fiveHour))
            XCTAssertEqual(fixture.store.nextAutomaticRefreshAt, began.addingTimeInterval(1_800))
            fixture.clock.advance(15)
            try await poll(fixture)
            let count = await fixture.fetcher.count()
            XCTAssertEqual(count, 1)
        }
    }

    func testFirstCLIReadCrossingResetKeepsFollowupEvenWhenNoWindowRemainsVisible() async throws {
        let fixture = try fixture()
        fixture.preferences.claudeRefreshInterval = .thirtyMinutes
        let began = fixture.clock.read()
        fixture.store.start()
        try await wait { await fixture.fetcher.count() == 1 }
        fixture.clock.advance(35)
        await fixture.fetcher.complete(.success(report(at: began, used: 99, resetAt: began.addingTimeInterval(30))))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertNil(fixture.store.snapshot)
        XCTAssertEqual(fixture.store.lastIssue, .noData)
        XCTAssertEqual(fixture.store.nextAutomaticRefreshAt, began.addingTimeInterval(95))
        fixture.clock.advance(60)
        try await poll(fixture)
        try await wait { await fixture.fetcher.count() == 2 }
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 40)))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 60)
    }

    func testNewerPassiveReportIsShownButCannotTouchTheCLIResetWatermark() async throws {
        let fixture = try fixture()
        fixture.preferences.claudeRefreshInterval = .thirtyMinutes
        let began = fixture.clock.read()
        let windows = [ClaudeQuotaWindow(kind: .fiveHour, usedPercentage: 90, resetsAt: began.addingTimeInterval(55)),
                       ClaudeQuotaWindow(kind: .weekly, usedPercentage: 20, resetsAt: began.addingTimeInterval(10_000))]
        fixture.store.start()
        try await wait { await fixture.fetcher.count() == 1 }
        await fixture.fetcher.complete(.success(.init(source: .cliUsage, reportedAt: began, receivedAt: began, windows: windows)))
        try await wait { !fixture.store.isRefreshing }
        fixture.clock.advance(60)
        fixture.store.refresh()
        try await wait { await fixture.fetcher.count() == 2 }
        XCTAssertEqual(fixture.store.nextAutomaticRefreshAt, began.addingTimeInterval(1_860))
        let payload = Data(#"{"session_id":"00000000-0000-0000-0000-000000000002","rate_limits":{"five_hour":{"used_percentage":90,"resets_at":2000000055},"seven_day":{"used_percentage":20,"resets_at":2000010000}}}"#.utf8)
        try fixture.cache.capture(payload, at: fixture.clock.read())
        try await poll(fixture)
        XCTAssertEqual(fixture.store.source, .statusline, "A strictly newer passive report is the shown report")
        XCTAssertEqual(fixture.store.nextAutomaticRefreshAt, began.addingTimeInterval(1_860),
                       "Passive reports never alter the CLI's own schedule or reset coverage")
        fixture.clock.advance(5)
        await fixture.fetcher.complete(.success(.init(source: .cliUsage, reportedAt: fixture.clock.read(),
                                                     receivedAt: fixture.clock.read(), windows: windows)))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.source, .cliUsage, "The newer CLI reply takes over again")
        XCTAssertEqual(fixture.store.nextAutomaticRefreshAt, began.addingTimeInterval(1_865),
                       "Switching back to CLI preserves this request's start-time coverage")
        fixture.clock.advance(15)
        try await poll(fixture)
        let count = await fixture.fetcher.count()
        XCTAssertEqual(count, 2)
    }

    func testClockRollbackDoesNotReplayAnAttemptedReset() async throws {
        let fixture = try fixture()
        fixture.preferences.claudeRefreshInterval = .thirtyMinutes
        let began = fixture.clock.read()
        fixture.store.start()
        try await wait { await fixture.fetcher.count() == 1 }
        await fixture.fetcher.complete(.success(report(at: began, used: 70, resetAt: began.addingTimeInterval(30))))
        try await wait { !fixture.store.isRefreshing }
        fixture.clock.advance(60)
        try await poll(fixture)
        try await wait { await fixture.fetcher.count() == 2 }
        await fixture.fetcher.complete(.failure(.timedOut))
        try await wait { !fixture.store.isRefreshing }
        fixture.clock.advance(-20)
        fixture.store.handleSystemClockChange(now: fixture.clock.read())
        XCTAssertEqual(fixture.store.nextAutomaticRefreshAt, began.addingTimeInterval(1_840))
        fixture.clock.advance(20)
        try await poll(fixture)
        let count = await fixture.fetcher.count()
        XCTAssertEqual(count, 2, "The same reset cannot become unconsumed after moving the wall clock back")
    }

    func testLoginFailureAndStopClearPendingResetWork() async throws {
        let fixture = try fixture()
        fixture.preferences.claudeRefreshInterval = .thirtyMinutes
        let began = fixture.clock.read()
        fixture.store.start()
        try await wait { await fixture.fetcher.count() == 1 }
        await fixture.fetcher.complete(.success(report(at: began, used: 70, resetAt: began.addingTimeInterval(30))))
        try await wait { !fixture.store.isRefreshing }
        fixture.clock.advance(600)
        fixture.store.refresh()
        try await wait { await fixture.fetcher.count() == 2 }
        await fixture.fetcher.complete(.failure(.loginRequired))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertNil(fixture.store.nextAutomaticRefreshAt, "Rejected authentication suspends automatic attempts")
        fixture.clock.advance(15)
        try await poll(fixture)
        let count = await fixture.fetcher.count()
        XCTAssertEqual(count, 2)
        XCTAssertNil(fixture.store.snapshot)
        XCTAssertEqual(fixture.store.lastIssue, .loginRequired)
        fixture.store.stop()
        XCTAssertNil(fixture.store.nextAutomaticRefreshAt)
        fixture.clock.advance(1_800)
        await fixture.sleeper.tick()
        fixture.store.refresh(trigger: .quotaReset)
        XCTAssertNil(fixture.store.nextAutomaticRefreshAt)
        let stoppedCount = await fixture.fetcher.count()
        XCTAssertEqual(stoppedCount, 2)
    }

    func testPollingKeepsTheCLIFailureWhileANewerPassiveReportIsShown() async throws {
        let fixture = try fixture()
        fixture.preferences.claudeRefreshInterval = .thirtyMinutes
        fixture.store.start()
        try await wait { await fixture.fetcher.count() == 1 }
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 10)))
        try await wait { !fixture.store.isRefreshing }
        fixture.clock.advance(900)
        try await wait { await fixture.sleeper.count() >= 1 }
        await fixture.sleeper.tick()
        try await wait { await fixture.sleeper.count() >= 2 }
        XCTAssertEqual(fixture.store.lastIssue, .staleData)

        try fixture.cache.capture(passivePayload(session: 2, used: 95), at: fixture.clock.read())
        fixture.store.readOnceWithCLI()
        try await wait { await fixture.fetcher.count() == 2 }
        await fixture.fetcher.complete(.failure(.timedOut))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.lastCLIReadIssue, .timedOut)
        let shown = fixture.store.snapshot
        fixture.clock.advance(15)
        await fixture.sleeper.tick()
        try await wait { await fixture.sleeper.count() >= 3 }
        XCTAssertEqual(fixture.store.snapshot, shown)
        XCTAssertEqual(fixture.store.source, .statusline, "The newer passive report is shown instead of the failed CLI read")
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 5)
        XCTAssertNil(fixture.store.lastIssue, "A CLI failure does not taint current passive data")
        XCTAssertEqual(fixture.store.connectionState, .connected)
        XCTAssertEqual(fixture.store.lastCLIReadIssue, .timedOut, "The CLI's own failure stays reported separately")
    }

    func testLoginFailureDropsCLIDataWhileTheNewerBridgeReportStaysVisible() async throws {
        let fixture = try fixture()
        fixture.store.start()
        try await wait { await fixture.fetcher.count() == 1 }
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 10)))
        try await wait { !fixture.store.isRefreshing }
        fixture.clock.advance(20)
        let json = #"{"session_id":"00000000-0000-0000-0000-000000000002","rate_limits":{"five_hour":{"used_percentage":95,"resets_at":2000010000}}}"#
        try fixture.cache.capture(Data(json.utf8), at: fixture.clock.read())
        fixture.store.readOnceWithCLI()
        try await wait { await fixture.fetcher.count() == 2 }
        await fixture.fetcher.complete(.failure(.loginRequired))
        try await wait { !fixture.store.isRefreshing }
        try await wait { await fixture.sleeper.count() >= 1 }
        await fixture.sleeper.tick()
        try await wait { await fixture.sleeper.count() >= 2 }
        XCTAssertEqual(fixture.store.source, .statusline)
        XCTAssertEqual(fixture.store.reportedAt, fixture.clock.read())
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 5)
        XCTAssertNil(fixture.store.lastIssue)
        XCTAssertEqual(fixture.store.lastCLIReadIssue, .loginRequired)
        fixture.store.setCLIUsageEnabled(false)
        XCTAssertEqual(fixture.store.source, .statusline, "Disabling the failed CLI keeps the bridge report")
        XCTAssertNil(fixture.store.lastCLIReadIssue)
    }

    func testStoppedGenerationCannotReplaceReenabledSnapshot() async throws {
        let fixture = try fixture()
        var notifications = NotificationPreferences()
        notifications.isEnabled = true
        fixture.preferences.claudeNotifications = notifications
        fixture.store.start()
        try await wait { await fixture.fetcher.count() == 1 }
        fixture.store.stop()
        fixture.store.start()
        XCTAssertTrue(fixture.store.isRetiringCLI)
        let retiringCalls = await fixture.fetcher.count()
        XCTAssertEqual(retiringCalls, 1, "Re-enable waits for the old fetch tail, even after shutdown returns")
        fixture.clock.advance(60)
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 99)))
        try await wait { await fixture.fetcher.count() == 2 }
        XCTAssertNil(fixture.store.snapshot)
        XCTAssertTrue(fixture.store.isRefreshing)
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 20)))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 80)
        XCTAssertEqual(fixture.store.connectionState, .connected)
        XCTAssertTrue(fixture.notifications.deliveries.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.cache.fileURL.path))
    }

    func testReenableImmediatelyRemovesWindowsThatExpiredWhileDisabled() async throws {
        let fixture = try fixture()
        fixture.store.start()
        try await wait { await fixture.fetcher.count() == 1 }
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 10)))
        try await wait { !fixture.store.isRefreshing }
        fixture.store.stop()
        fixture.clock.advance(10_001)
        fixture.store.start()
        XCTAssertNil(fixture.store.snapshot)
        XCTAssertEqual(fixture.store.lastIssue, .noData)
        try await wait { await fixture.fetcher.count() == 2 }
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 20)))
        try await wait { !fixture.store.isRefreshing }
    }

    func testEmptyOrExpiredPassiveReportCannotReplaceFreshCLIData() async throws {
        let fixture = try fixture()
        fixture.store.start()
        try await wait { await fixture.fetcher.count() == 1 }
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 10)))
        try await wait { !fixture.store.isRefreshing }
        let original = fixture.store.snapshot
        try await wait { await fixture.sleeper.count() >= 1 }
        for (index, windows) in [[], [ClaudeQuotaWindow(kind: .fiveHour, usedPercentage: 99,
                                                       resetsAt: fixture.clock.read().addingTimeInterval(-1))]].enumerated() {
            fixture.clock.advance(15)
            let passive = ClaudeQuotaReport(source: .statusline, reportedAt: fixture.clock.read(),
                                           receivedAt: fixture.clock.read(), windows: windows)
            let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(passive))
            let raw = try JSONSerialization.data(withJSONObject: ["version": 1, "report": object, "producers": [:]])
            try ClaudeLocalFile.write(raw, to: fixture.cache.fileURL)
            await fixture.sleeper.tick()
            try await wait { await fixture.sleeper.count() >= index + 2 }
            XCTAssertEqual(fixture.store.snapshot, original)
            XCTAssertEqual(fixture.store.source, .cliUsage)
            XCTAssertEqual(fixture.store.connectionState, .connected)
        }
    }

    func testPassiveProducerChangeRequiresFrozenConfirmationWhileSelectedStreamKeepsUpdating() async throws {
        let fixture = try fixture(cliEnabled: false)
        var preferences = NotificationPreferences()
        preferences.isEnabled = true
        fixture.preferences.claudeNotifications = preferences
        try fixture.cache.capture(passivePayload(session: 1, used: 50), at: fixture.clock.read())
        fixture.store.start()
        try await wait { fixture.store.notificationController.authorization == .authorized }
        let selected = fixture.preferences.claudePassiveProducerID
        let originalDate = fixture.store.reportedAt
        fixture.clock.advance(1)
        let pendingDate = fixture.clock.read()
        try fixture.cache.capture(passivePayload(session: 2, used: 99), at: pendingDate)
        fixture.store.refresh()
        XCTAssertTrue(fixture.store.passiveReportNeedsConfirmation)
        XCTAssertEqual(fixture.store.lastIssue, .sourceChanged)
        XCTAssertEqual(fixture.store.reportedAt, originalDate)
        XCTAssertEqual(fixture.preferences.claudePassiveProducerID, selected)
        let confirmationID = try XCTUnwrap(fixture.store.pendingPassiveConfirmationID)

        fixture.clock.advance(1)
        try fixture.cache.capture(passivePayload(session: 3, used: 98), at: fixture.clock.read())
        fixture.store.refresh()
        XCTAssertEqual(fixture.store.pendingPassiveReportedAt, pendingDate, "The report shown for confirmation must stay frozen")
        fixture.clock.advance(1)
        try fixture.cache.capture(passivePayload(session: 1, used: 90), at: fixture.clock.read())
        fixture.store.refresh()
        XCTAssertEqual(fixture.store.reportedAt, fixture.clock.read(), "The selected stream must continue updating")
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 10)
        XCTAssertTrue(fixture.store.passiveReportNeedsConfirmation)
        XCTAssertEqual(fixture.store.pendingPassiveReportedAt, pendingDate)
        XCTAssertTrue(fixture.notifications.deliveries.isEmpty)

        XCTAssertEqual(fixture.store.pendingPassiveConfirmationID, confirmationID)
        fixture.store.adoptPendingPassiveReport(expectedConfirmationID: confirmationID)
        XCTAssertFalse(fixture.store.passiveReportNeedsConfirmation)
        XCTAssertNil(fixture.store.pendingPassiveConfirmationID)
        XCTAssertEqual(fixture.store.reportedAt, pendingDate)
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 1,
                       "Confirmation adopts the displayed producer 2 report, not the current producer 1 cache")
        XCTAssertNotEqual(fixture.preferences.claudePassiveProducerID, selected)
        XCTAssertTrue(fixture.notifications.deliveries.isEmpty, "Adoption establishes a new baseline")
        fixture.store.refresh()
        XCTAssertTrue(fixture.store.passiveReportNeedsConfirmation, "The now different cache source needs a separate confirmation")
        XCTAssertEqual(fixture.factoryCalls.read(), 0)
    }

    func testRestartRequiresConfirmationBeforeAnotherPassiveProducerCanReplaceTheSavedSelection() throws {
        let fixture = try fixture(cliEnabled: false)
        try fixture.cache.capture(passivePayload(session: 1, used: 50), at: fixture.clock.read())
        fixture.store.start()
        let selection = try XCTUnwrap(fixture.preferences.claudePassiveProducerID)
        fixture.store.stop()
        fixture.clock.advance(20)
        try fixture.cache.capture(passivePayload(session: 2, used: 95), at: fixture.clock.read())
        let preferences = PreferencesStore(defaults: fixture.defaults)
        XCTAssertEqual(preferences.claudePassiveProducerID, selection)
        let fetcher = fixture.fetcher, counter = fixture.factoryCalls, clock = fixture.clock
        let restarted = ClaudeQuotaStore(
            preferences: preferences, cache: fixture.cache,
            installer: ClaudeStatuslineInstaller(settingsURL: fixture.directory.appendingPathComponent(".claude/settings.json"),
                cache: fixture.cache, executableURL: URL(fileURLWithPath: "/bin/echo"),
                supportDirectory: fixture.directory.appendingPathComponent("support"), environment: [:],
                homeDirectory: fixture.directory, stableInstall: true),
            localCache: ClaudeLocalUsageCacheReader(fileURL: fixture.localCacheURL),
            localReadScheduler: .immediate,
            fetcherFactory: { counter.increment(); return fetcher },
            notificationController: NotificationController(service: ClaudeStoreTestNotifications()),
            now: { clock.read() }, monotonicNow: { clock.elapsed() }, sleep: { _ in try await Task.sleep(for: .seconds(3_600)) }
        )
        defer { restarted.shutdown() }
        restarted.start()
        XCTAssertNil(restarted.snapshot)
        XCTAssertTrue(restarted.passiveReportNeedsConfirmation)
        XCTAssertEqual(restarted.lastIssue, .sourceChanged)
        XCTAssertEqual(preferences.claudePassiveProducerID, selection)
        let confirmationID = try XCTUnwrap(restarted.pendingPassiveConfirmationID)
        restarted.adoptPendingPassiveReport(expectedConfirmationID: confirmationID)
        XCTAssertNotNil(restarted.snapshot)
        XCTAssertNotEqual(preferences.claudePassiveProducerID, selection)
        XCTAssertEqual(PreferencesStore(defaults: fixture.defaults).claudePassiveProducerID, preferences.claudePassiveProducerID)
        XCTAssertEqual(counter.read(), 0)
    }

    func testUnknownPassiveProvenanceOnlyAuthorizesTheExplicitlyAdoptedReport() throws {
        for producer in [nil, ClaudeStatuslineParser.legacyUnknownProducerID] as [String?] {
            let fixture = try fixture(cliEnabled: false)
            let date = fixture.clock.read()
            let windows = [ClaudeQuotaWindow(kind: .fiveHour, usedPercentage: 30, resetsAt: date.addingTimeInterval(1_000))]
            let report = ClaudeQuotaReport(source: .statusline, reportedAt: date, receivedAt: date,
                                           windows: windows, producerID: producer)
            try writePassiveReport(report, cache: fixture.cache)
            fixture.store.start()
            XCTAssertNil(fixture.store.snapshot)
            XCTAssertTrue(fixture.store.passiveReportNeedsConfirmation)
            let confirmationID = try XCTUnwrap(fixture.store.pendingPassiveConfirmationID)
            fixture.store.adoptPendingPassiveReport(expectedConfirmationID: confirmationID)
            XCTAssertNotNil(fixture.store.snapshot)
            XCTAssertNil(fixture.preferences.claudePassiveProducerID, "An anonymous placeholder is never a stream binding")
            fixture.clock.advance(15)
            try writePassiveReport(.init(source: .statusline, reportedAt: date, receivedAt: fixture.clock.read(),
                                          windows: windows, producerID: producer), cache: fixture.cache)
            fixture.store.refresh()
            XCTAssertFalse(fixture.store.passiveReportNeedsConfirmation)
            XCTAssertEqual(fixture.store.reportedAt, date, "Rereading the same anonymous report must not freshen it")
            try writePassiveReport(.init(source: .statusline, reportedAt: fixture.clock.read(), receivedAt: fixture.clock.read(),
                windows: [.init(kind: .fiveHour, usedPercentage: 95, resetsAt: date.addingTimeInterval(1_000))],
                producerID: producer), cache: fixture.cache)
            fixture.store.refresh()
            XCTAssertTrue(fixture.store.passiveReportNeedsConfirmation)
            XCTAssertEqual(fixture.store.reportedAt, date)
            XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 70)
            XCTAssertEqual(fixture.factoryCalls.read(), 0)
        }
    }

    func testExpiredPendingReportCannotBeAdoptedOrRebindTheSelectedStream() throws {
        let fixture = try fixture(cliEnabled: false)
        let selected = String(repeating: "a", count: 64)
        fixture.preferences.setClaudePassiveProducerID(selected)
        try fixture.cache.capture(passivePayload(session: 2, used: 95, reset: 2_000_000_005), at: fixture.clock.read())
        fixture.store.start()
        XCTAssertTrue(fixture.store.passiveReportNeedsConfirmation)
        let confirmationID = try XCTUnwrap(fixture.store.pendingPassiveConfirmationID)
        fixture.clock.advance(6)
        fixture.store.adoptPendingPassiveReport(expectedConfirmationID: confirmationID)
        XCTAssertFalse(fixture.store.passiveReportNeedsConfirmation)
        XCTAssertNil(fixture.store.snapshot)
        XCTAssertEqual(fixture.store.lastIssue, .staleData)
        XCTAssertEqual(fixture.preferences.claudePassiveProducerID, selected)
        XCTAssertEqual(fixture.factoryCalls.read(), 0)
    }

    func testOldConfirmationCannotAdoptAReplacementStagedDuringTheSameIdentityChangePoll() async throws {
        let f = try fixture(cliEnabled: false)
        let began = f.clock.read(), reset = began.addingTimeInterval(10_000)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: reset)
        try f.cache.capture(passivePayload(session: 1, used: 20), at: began)
        f.store.start()
        let selectedProducer = f.preferences.claudePassiveProducerID
        f.clock.advance(1)
        let pendingTime = f.clock.read()
        try f.cache.capture(passivePayload(session: 2, used: 90), at: pendingTime)
        f.store.refresh()
        let oldConfirmation = try XCTUnwrap(f.store.pendingPassiveConfirmationID)
        // A new producer can report at exactly the same timestamp. Neither the
        // visible boolean nor its date uniquely identifies the confirmed report.
        try f.cache.capture(passivePayload(session: 3, used: 80), at: pendingTime)
        try writeLocalCache(f, fiveHourUsed: 40, fetchedAt: began, resetAt: reset,
                            account: "00000000-0000-4000-8000-000000000002")
        try await poll(f)
        let currentConfirmation = try XCTUnwrap(f.store.pendingPassiveConfirmationID)
        XCTAssertNotEqual(currentConfirmation, oldConfirmation)
        XCTAssertEqual(f.store.pendingPassiveReportedAt, pendingTime)
        XCTAssertTrue(f.store.passiveReportNeedsConfirmation)
        let currentQuota = f.store.snapshot
        f.store.adoptPendingPassiveReport(expectedConfirmationID: oldConfirmation)
        XCTAssertEqual(f.store.pendingPassiveConfirmationID, currentConfirmation)
        XCTAssertTrue(f.store.passiveReportNeedsConfirmation, "Rejecting stale confirmation must not clear the new candidate")
        XCTAssertEqual(f.store.snapshot, currentQuota)
        XCTAssertEqual(f.preferences.claudePassiveProducerID, selectedProducer)
        f.store.adoptPendingPassiveReport(expectedConfirmationID: currentConfirmation)
        XCTAssertNil(f.store.pendingPassiveConfirmationID)
        XCTAssertFalse(f.store.passiveReportNeedsConfirmation)
        XCTAssertEqual(f.store.source, .statusline)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 20)
        XCTAssertNotEqual(f.preferences.claudePassiveProducerID, selectedProducer)
        let adopted = f.store.snapshot
        f.store.adoptPendingPassiveReport(expectedConfirmationID: currentConfirmation)
        XCTAssertEqual(f.store.snapshot, adopted, "A consumed confirmation cannot be replayed")
        XCTAssertEqual(f.factoryCalls.read(), 0)
        XCTAssertTrue(f.notifications.deliveries.isEmpty)
    }

    func testStopRestartInvalidatesConfirmationEvenWhenThePendingReportIsIdentical() throws {
        let f = try fixture(cliEnabled: false)
        f.preferences.setClaudePassiveProducerID(String(repeating: "a", count: 64))
        try f.cache.capture(passivePayload(session: 1, used: 25), at: f.clock.read())
        f.store.start()
        let oldConfirmation = try XCTUnwrap(f.store.pendingPassiveConfirmationID)
        f.store.stop()
        XCTAssertNil(f.store.pendingPassiveConfirmationID)
        f.store.adoptPendingPassiveReport(expectedConfirmationID: oldConfirmation)
        XCTAssertNil(f.store.snapshot)
        f.store.start()
        let currentConfirmation = try XCTUnwrap(f.store.pendingPassiveConfirmationID)
        XCTAssertNotEqual(oldConfirmation, currentConfirmation)
        f.store.adoptPendingPassiveReport(expectedConfirmationID: oldConfirmation)
        XCTAssertNil(f.store.snapshot)
        XCTAssertEqual(f.store.pendingPassiveConfirmationID, currentConfirmation)
        f.store.adoptPendingPassiveReport(expectedConfirmationID: currentConfirmation)
        XCTAssertNotNil(f.store.snapshot)
        XCTAssertNil(f.store.pendingPassiveConfirmationID)
    }

    func testStopDoesNotWaitOnMainActorForCLIThatIgnoresTermination() async throws {
        let fixture = try fixture(fetcherFactory: { root in
            ClaudeCLIUsageClient(executableURL: root.appendingPathComponent("claude"),
                                 runtimeDirectory: root.appendingPathComponent("runtime"), timeout: 20)
        })
        let parentFile = fixture.directory.appendingPathComponent("pid")
        let childFile = fixture.directory.appendingPathComponent("child-pid")
        let script = """
        #!/bin/sh
        if [ "$1" = "--version" ]; then printf '2.1.165 (Claude Code)\\n'; exit 0; fi
        trap '' TERM
        printf '%s' $$ > '\(parentFile.path)'
        sleep 30 &
        printf '%s' $! > '\(childFile.path)'
        wait
        """
        let executable = fixture.directory.appendingPathComponent("claude")
        try script.write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        fixture.store.start()
        try await wait { FileManager.default.fileExists(atPath: childFile.path) }
        let parent = try XCTUnwrap(Int32(try String(contentsOf: parentFile, encoding: .utf8)))
        let child = try XCTUnwrap(Int32(try String(contentsOf: childFile, encoding: .utf8)))
        let clock = ContinuousClock()
        let began = clock.now
        fixture.store.stop()
        XCTAssertLessThan(clock.now - began, .milliseconds(200), "Disable must not wait for SIGTERM grace on MainActor")
        XCTAssertFalse(fixture.store.isRefreshing)
        try await wait { kill(parent, 0) != 0 && kill(child, 0) != 0 }
    }

    func testLocalCacheIsThePrimarySourceAndBackupsReplaceItOnlyWhenStrictlyNewer() async throws {
        let fixture = try fixture(cliEnabled: false)
        let began = fixture.clock.read()
        try writeLocalCache(fixture, fiveHourUsed: 40, fetchedAt: began.addingTimeInterval(-100),
                            resetAt: began.addingTimeInterval(5_000))
        fixture.store.start()
        XCTAssertEqual(fixture.store.source, .localCache)
        XCTAssertEqual(fixture.store.localCacheState, .valid)
        XCTAssertEqual(fixture.store.reportedAt, began.addingTimeInterval(-100))
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 60)
        XCTAssertEqual(fixture.store.connectionState, .connected)
        XCTAssertNil(fixture.store.lastIssue)
        XCTAssertEqual(fixture.factoryCalls.read(), 0)

        try fixture.cache.capture(passivePayload(session: 1, used: 70), at: began.addingTimeInterval(-200))
        fixture.store.refresh()
        XCTAssertEqual(fixture.store.source, .localCache, "An older statusline report does not replace the cache")
        fixture.clock.advance(10)
        try fixture.cache.capture(passivePayload(session: 1, used: 80), at: fixture.clock.read())
        fixture.store.refresh()
        XCTAssertEqual(fixture.store.source, .statusline, "A strictly newer statusline report becomes the shown report")
        XCTAssertEqual(fixture.store.reportedAt, fixture.clock.read())
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 20)

        try writeLocalCache(fixture, fiveHourUsed: 50, fetchedAt: fixture.clock.read(),
                            resetAt: began.addingTimeInterval(5_000))
        fixture.store.refresh()
        XCTAssertEqual(fixture.store.source, .localCache, "Equal observation times keep the primary source")
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 50)
        fixture.clock.advance(10)
        try writeLocalCache(fixture, fiveHourUsed: 55, weeklyUsed: 10, fetchedAt: fixture.clock.read(),
                            resetAt: began.addingTimeInterval(5_000), modelLimits: [("Fable", 33)])
        try await poll(fixture)
        XCTAssertEqual(fixture.store.source, .localCache)
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 45)
        XCTAssertEqual(fixture.store.snapshot?.bucket(id: "claude.model.fable")?.window(.weekly)?.preciseRemainingPercent, 67)
        XCTAssertEqual(fixture.factoryCalls.read(), 0, "Passive sources never create a CLI client")
        XCTAssertNil(fixture.store.nextAutomaticRefreshAt)
    }

    func testLocalCacheAgesIntoCachedStateAndExpiredWindowsDisappearWithoutInventingQuota() async throws {
        let fixture = try fixture(cliEnabled: false)
        let began = fixture.clock.read()
        try writeLocalCache(fixture, fiveHourUsed: 40, fetchedAt: began, resetAt: began.addingTimeInterval(7_200))
        fixture.store.start()
        XCTAssertEqual(fixture.store.connectionState, .connected)
        fixture.clock.advance(599)
        try await poll(fixture)
        XCTAssertEqual(fixture.store.connectionState, .connected, "The strict recent-report boundary has not elapsed")
        fixture.clock.advance(1)
        try await poll(fixture)
        XCTAssertEqual(fixture.store.lastIssue, .staleData)
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 60,
                       "Cached data stays visible with its original time")
        XCTAssertEqual(fixture.store.reportedAt, began)
        guard case .stale = fixture.store.connectionState else { return XCTFail("Aged cache must be marked cached") }
        fixture.clock.advance(6_601)
        try await poll(fixture)
        XCTAssertNil(fixture.store.snapshot, "An expired window disappears instead of showing 100%")
        XCTAssertEqual(fixture.store.lastIssue, .noData)
        XCTAssertEqual(fixture.store.source, .localCache)
        XCTAssertEqual(fixture.store.reportedAt, began)
    }

    func testLocalCacheAccountChangeResetsTheNotificationBaseline() async throws {
        let fixture = try fixture(cliEnabled: false)
        var preferences = NotificationPreferences()
        preferences.isEnabled = true
        preferences.recoveryEnabled = true
        fixture.preferences.claudeNotifications = preferences
        let began = fixture.clock.read()
        let reset = began.addingTimeInterval(20_000)
        try writeLocalCache(fixture, fiveHourUsed: 10, fetchedAt: began, resetAt: reset)
        fixture.store.start()
        try await wait { fixture.store.notificationController.authorization == .authorized }
        XCTAssertTrue(fixture.notifications.deliveries.isEmpty, "The first report establishes a baseline")
        fixture.clock.advance(10)
        try writeLocalCache(fixture, fiveHourUsed: 95, fetchedAt: fixture.clock.read(), resetAt: reset)
        try await poll(fixture)
        try await wait { fixture.notifications.deliveries.count == 1 }
        fixture.clock.advance(10)
        try writeLocalCache(fixture, fiveHourUsed: 10, fetchedAt: fixture.clock.read(), resetAt: reset,
                            account: "00000000-0000-4000-8000-000000000002")
        try await poll(fixture)
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(fixture.notifications.deliveries.count, 1,
                       "Another login's cache is a new baseline, not a recovery of the previous account")
        fixture.clock.advance(10)
        try writeLocalCache(fixture, fiveHourUsed: 95, fetchedAt: fixture.clock.read(), resetAt: reset,
                            account: "00000000-0000-4000-8000-000000000002")
        try await poll(fixture)
        try await wait { fixture.notifications.deliveries.count == 2 }
    }

    func testTierSwitchesBetweenCacheAndStatuslineKeepOneNotificationBaseline() async throws {
        let fixture = try fixture(cliEnabled: false)
        var preferences = NotificationPreferences()
        preferences.isEnabled = true
        fixture.preferences.claudeNotifications = preferences
        let began = fixture.clock.read()
        let reset = began.addingTimeInterval(20_000)
        try writeLocalCache(fixture, fiveHourUsed: 10, fetchedAt: began, resetAt: reset)
        fixture.store.start()
        try await wait { fixture.store.notificationController.authorization == .authorized }
        XCTAssertTrue(fixture.notifications.deliveries.isEmpty, "The first report establishes a baseline")
        fixture.clock.advance(10)
        try fixture.cache.capture(passivePayload(session: 1, used: 95), at: fixture.clock.read())
        fixture.store.refresh()
        XCTAssertEqual(fixture.store.source, .statusline)
        try await wait { fixture.notifications.deliveries.count == 1 }
        fixture.clock.advance(10)
        try writeLocalCache(fixture, fiveHourUsed: 96, fetchedAt: fixture.clock.read(), resetAt: reset)
        try await poll(fixture)
        XCTAssertEqual(fixture.store.source, .localCache)
        fixture.clock.advance(10)
        try fixture.cache.capture(passivePayload(session: 1, used: 97), at: fixture.clock.read())
        try await poll(fixture)
        XCTAssertEqual(fixture.store.source, .statusline)
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(fixture.notifications.deliveries.count, 1,
                       "Same-account tiers share one baseline: no re-seeding and no repeated alert")
    }

    func testAutomaticCLIFailureIsShownWhileThePassiveReportIsOutOfDate() async throws {
        let fixture = try fixture()
        let began = fixture.clock.read()
        try writeLocalCache(fixture, fiveHourUsed: 40, fetchedAt: began.addingTimeInterval(-7_200),
                            resetAt: began.addingTimeInterval(50_000))
        fixture.store.start()
        XCTAssertEqual(fixture.store.source, .localCache)
        XCTAssertEqual(fixture.store.lastIssue, .staleData)
        try await wait { await fixture.fetcher.count() == 1 }
        await fixture.fetcher.complete(.failure(.loginRequired))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.source, .localCache, "Rejected CLI data never hides the cache")
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 60)
        XCTAssertEqual(fixture.store.lastIssue, .loginRequired,
                       "The sign-in failure explains why nothing fresher than the old cache exists")
        guard case .stale = fixture.store.connectionState else { return XCTFail("Old cache data stays marked cached") }
        fixture.clock.advance(10)
        try writeLocalCache(fixture, fiveHourUsed: 45, fetchedAt: fixture.clock.read(),
                            resetAt: began.addingTimeInterval(50_000))
        try await poll(fixture)
        XCTAssertNil(fixture.store.lastIssue, "Current passive data keeps its own state despite the CLI failure")
        XCTAssertEqual(fixture.store.connectionState, .connected)
        XCTAssertEqual(fixture.store.lastCLIReadIssue, .loginRequired, "Services still reports the failed read")
    }

    func testFailedOneTimeReadIsReportedBesideItsButtonOnly() async throws {
        let fixture = try fixture(cliEnabled: false)
        fixture.store.start()
        XCTAssertNil(fixture.store.snapshot)
        XCTAssertNil(fixture.store.lastIssue)
        fixture.store.readOnceWithCLI()
        try await wait { await fixture.fetcher.count() == 1 }
        await fixture.fetcher.complete(.failure(.loginRequired))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.lastCLIReadIssue, .loginRequired)
        XCTAssertNil(fixture.store.lastIssue, "A one-time failure never becomes the card's state")
        XCTAssertEqual(fixture.store.connectionState, .idle)
        try await wait { fixture.fetcher.shutdowns.read() == 1 && !fixture.store.isRetiringCLI }
        fixture.store.readOnceWithCLI()
        try await wait { await fixture.fetcher.count() == 2 }
        await fixture.fetcher.complete(.success(.init(source: .statusline, reportedAt: fixture.clock.read(),
                                                     receivedAt: fixture.clock.read(), windows: [])))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.lastCLIReadIssue, .invalidData)
        XCTAssertNil(fixture.store.lastIssue)
        XCTAssertEqual(fixture.store.connectionState, .idle)
    }

    func testTornCacheRewriteKeepsTheLastReportButAFileWithoutUsageDataDropsIt() async throws {
        let fixture = try fixture(cliEnabled: false)
        let began = fixture.clock.read()
        let reset = began.addingTimeInterval(50_000)
        try writeLocalCache(fixture, fiveHourUsed: 40, fetchedAt: began, resetAt: reset)
        fixture.store.start()
        XCTAssertEqual(fixture.store.localCacheState, .valid)
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 60)

        try writeLocalCacheBytes(fixture, #"{"cachedUsageUtilization": {"fetchedAtMs": 1"#)
        try await poll(fixture)
        XCTAssertEqual(fixture.store.localCacheState, .invalid, "The state describes what is on disk now")
        XCTAssertEqual(fixture.store.source, .localCache, "A rewrite in progress keeps the last good report as a candidate")
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 60)
        XCTAssertNil(fixture.store.lastIssue)

        try writeLocalCacheBytes(fixture, #"{"numStartups": 3}"#)
        try await poll(fixture)
        XCTAssertEqual(fixture.store.localCacheState, .invalid)
        XCTAssertNil(fixture.store.snapshot, "A state file without usage data (for example after /logout) shows no quota")
        XCTAssertNil(fixture.store.source)
        XCTAssertNil(fixture.store.lastIssue)
        XCTAssertEqual(fixture.store.connectionState, .idle)
        try await poll(fixture)
        XCTAssertEqual(fixture.store.localCacheState, .invalid, "An unchanged file keeps its state")

        fixture.clock.advance(10)
        try writeLocalCache(fixture, fiveHourUsed: 20, fetchedAt: fixture.clock.read(), resetAt: reset)
        try await poll(fixture)
        XCTAssertEqual(fixture.store.localCacheState, .valid)
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 80)
        XCTAssertEqual(fixture.store.connectionState, .connected)
    }

    func testStopForgetsTheLocalCacheReadingUntilTheNextStart() throws {
        let fixture = try fixture(cliEnabled: false)
        let began = fixture.clock.read()
        try writeLocalCache(fixture, fiveHourUsed: 40, fetchedAt: began, resetAt: began.addingTimeInterval(5_000))
        fixture.store.start()
        XCTAssertEqual(fixture.store.localCacheState, .valid)
        fixture.store.stop()
        XCTAssertEqual(fixture.store.localCacheState, .absent, "A disabled monitor publishes no cache state")
        fixture.store.start()
        XCTAssertEqual(fixture.store.localCacheState, .valid)
        XCTAssertEqual(fixture.store.source, .localCache)
    }

    func testReadOnceWithCLIRunsWithoutTheOptionAndRetiresItsClient() async throws {
        let fixture = try fixture(cliEnabled: false)
        try fixture.cache.capture(passivePayload(session: 1, used: 50), at: fixture.clock.read())
        fixture.store.start()
        XCTAssertEqual(fixture.store.source, .statusline)
        XCTAssertTrue(fixture.store.canReadOnceWithCLI)
        fixture.store.readOnceWithCLI()
        XCTAssertTrue(fixture.store.isRefreshing)
        XCTAssertFalse(fixture.store.canReadOnceWithCLI)
        XCTAssertEqual(fixture.factoryCalls.read(), 1)
        try await wait { await fixture.fetcher.count() == 1 }
        XCTAssertEqual(fixture.store.source, .statusline, "Passive data stays visible during the one-time read")
        fixture.clock.advance(1)
        await fixture.fetcher.complete(.success(report(at: fixture.clock.read(), used: 30)))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.source, .cliUsage)
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 70)
        XCTAssertEqual(fixture.store.lastCLIReadAt, fixture.clock.read())
        XCTAssertNil(fixture.store.lastCLIReadIssue)
        XCTAssertNil(fixture.store.nextAutomaticRefreshAt, "A one-time read does not schedule automatic CLI reads")
        XCTAssertFalse(fixture.preferences.claudeCLIUsageEnabled)
        try await wait { fixture.fetcher.shutdowns.read() == 1 && !fixture.store.isRetiringCLI }
        XCTAssertTrue(fixture.store.canReadOnceWithCLI)

        fixture.store.readOnceWithCLI()
        XCTAssertEqual(fixture.factoryCalls.read(), 2, "Each one-time read uses a fresh client")
        try await wait { await fixture.fetcher.count() == 2 }
        await fixture.fetcher.complete(.failure(.timedOut))
        try await wait { !fixture.store.isRefreshing }
        XCTAssertEqual(fixture.store.lastCLIReadIssue, .timedOut)
        XCTAssertEqual(fixture.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 70,
                       "A failed one-time read keeps the previous data")
        try await wait { fixture.fetcher.shutdowns.read() == 2 }
        fixture.store.stop()
        fixture.store.readOnceWithCLI()
        XCTAssertEqual(fixture.factoryCalls.read(), 2, "A stopped monitor never launches the CLI")
    }

    func testUnreadableLocalCacheIsReportedOnlyWhenNothingElseIsShown() throws {
        let fixture = try fixture(cliEnabled: false)
        try FileManager.default.createDirectory(at: fixture.localCacheURL, withIntermediateDirectories: true)
        fixture.store.start()
        XCTAssertEqual(fixture.store.localCacheState, .unreadable)
        XCTAssertNil(fixture.store.snapshot)
        XCTAssertEqual(fixture.store.lastIssue, .localCacheUnreadable)
        XCTAssertEqual(fixture.store.connectionState, .unavailable(.quotaUnavailable))
        try fixture.cache.capture(passivePayload(session: 1, used: 50), at: fixture.clock.read())
        fixture.store.refresh()
        XCTAssertEqual(fixture.store.source, .statusline)
        XCTAssertNil(fixture.store.lastIssue, "A readable backup hides the primary source's file problem")
        XCTAssertEqual(fixture.store.connectionState, .connected)
        XCTAssertEqual(fixture.store.localCacheState, .unreadable)
    }

    func testLostLocalIdentityQuarantinesBackupsAndRestoresOnlyANewNotificationBaseline() async throws {
        for loss in ["absent", "unreadable", "invalid"] {
            let f = try fixture(cliEnabled: false)
            var alerts = NotificationPreferences()
            alerts.isEnabled = true
            alerts.recoveryEnabled = true
            f.preferences.claudeNotifications = alerts
            let began = f.clock.read(), reset = began.addingTimeInterval(20_000)
            try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: reset)
            f.store.start()
            try await wait { f.store.notificationController.authorization == .authorized }
            f.clock.advance(1)
            try f.cache.capture(passivePayload(session: 1, used: 20), at: f.clock.read())
            f.store.refresh()
            XCTAssertEqual(f.store.source, .statusline)
            let savedProducer = f.preferences.claudePassiveProducerID
            try FileManager.default.removeItem(at: f.localCacheURL)
            if loss == "unreadable" {
                try FileManager.default.createDirectory(at: f.localCacheURL, withIntermediateDirectories: true)
            } else if loss == "invalid" {
                try writeLocalCacheBytes(f, #"{"numStartups": 3}"#)
            }
            try await poll(f)
            XCTAssertNil(f.store.snapshot, "Identity loss must clear the visible old account in the same poll")
            XCTAssertTrue(f.store.passiveReportNeedsConfirmation)
            XCTAssertEqual(f.preferences.claudePassiveProducerID, savedProducer)
            try await poll(f)
            XCTAssertNil(f.store.snapshot, "The unchanged old bridge cannot secretly seed the restored baseline")
            f.clock.advance(10)
            try writeLocalCache(f, fiveHourUsed: 95, fetchedAt: f.clock.read(), resetAt: reset,
                                account: "00000000-0000-4000-8000-000000000002")
            try await poll(f)
            XCTAssertEqual(f.store.source, .localCache, "The replacement generation must keep polling")
            XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 5)
            XCTAssertTrue(f.store.passiveReportNeedsConfirmation)
            try await Task.sleep(for: .milliseconds(40))
            XCTAssertTrue(f.notifications.deliveries.isEmpty, "B's first low reading establishes a baseline, not a crossing from A")
            f.clock.advance(10)
            try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: f.clock.read(), resetAt: reset,
                                account: "00000000-0000-4000-8000-000000000002")
            try await poll(f)
            try await wait { f.notifications.deliveries.count == 1 }
            XCTAssertEqual(f.factoryCalls.read(), 0)
        }
    }

    func testAccountChangeRejectsLateCLIAndOldBackupsEvenWhenNewCacheLaterExpires() async throws {
        let f = try fixture()
        let began = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: began.addingTimeInterval(10_000))
        try f.cache.capture(passivePayload(session: 1, used: 20), at: began)
        f.store.start()
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 1 }
        let producer = f.preferences.claudePassiveProducerID
        f.clock.advance(10)
        try writeLocalCache(f, fiveHourUsed: 50, fetchedAt: f.clock.read(), resetAt: began.addingTimeInterval(30),
                            account: "00000000-0000-4000-8000-000000000002")
        try await poll(f)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 50)
        XCTAssertTrue(f.store.passiveReportNeedsConfirmation)
        XCTAssertEqual(f.preferences.claudePassiveProducerID, producer)
        await f.fetcher.complete(.success(report(at: f.clock.read().addingTimeInterval(1), used: 99)))
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 50,
                       "The retired A request cannot become B's newer backup")
        f.clock.advance(21)
        try await poll(f)
        XCTAssertNil(f.store.snapshot, "Neither the old bridge nor late CLI may return when B's window expires")
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 40, fetchedAt: f.clock.read(), resetAt: began.addingTimeInterval(10_000),
                            account: "00000000-0000-4000-8000-000000000002")
        try await poll(f)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 60)
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 2 }
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 40)))
        try await wait { !f.store.isRefreshing }
        XCTAssertTrue(f.notifications.deliveries.isEmpty)
    }

    func testTornJSONDoesNotRetireTheCurrentAccountOrItsInFlightCLI() async throws {
        let f = try fixture()
        let began = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: 40, fetchedAt: began, resetAt: began.addingTimeInterval(5_000))
        f.store.start()
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 1 }
        try writeLocalCacheBytes(f, #"{"cachedUsageUtilization": {"#)
        try await poll(f)
        XCTAssertEqual(f.store.localCacheState, .invalid)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 60)
        XCTAssertTrue(f.store.isRefreshing)
        XCTAssertEqual(f.factoryCalls.read(), 1)
        XCTAssertFalse(f.store.passiveReportNeedsConfirmation)
        f.clock.advance(1)
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 30)))
        try await wait { !f.store.isRefreshing }
        XCTAssertEqual(f.store.source, .cliUsage)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 70)
        XCTAssertEqual(f.store.lastCLIReadAt, f.clock.read())
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 35, fetchedAt: f.clock.read(), resetAt: began.addingTimeInterval(5_000),
                            account: "00000000-0000-4000-8000-000000000002")
        try await poll(f)
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertNil(f.store.lastCLIReadAt, "A's historical CLI completion must not label B's source context")
    }

    func testStopRestartCannotReassociateOldBackupsWithTheNextLocalAccount() async throws {
        let f = try fixture(cliEnabled: false)
        let began = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: began.addingTimeInterval(5_000))
        f.store.start()
        f.clock.advance(1)
        try f.cache.capture(passivePayload(session: 1, used: 95), at: f.clock.read())
        f.store.refresh()
        XCTAssertEqual(f.store.source, .statusline)
        let producer = f.preferences.claudePassiveProducerID
        f.store.stop()
        // B's valid observation is older than the old bridge, so a timestamp
        // sort alone would resurrect A after restart.
        try writeLocalCache(f, fiveHourUsed: 40, fetchedAt: began, resetAt: began.addingTimeInterval(5_000),
                            account: "00000000-0000-4000-8000-000000000002")
        f.store.start()
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertTrue(f.store.passiveReportNeedsConfirmation)
        XCTAssertEqual(f.preferences.claudePassiveProducerID, producer)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 60)
        XCTAssertEqual(f.factoryCalls.read(), 0)
    }

    func testExpiredNewerBackupFallsBackWithoutReplayingNotificationObservations() async throws {
        let f = try fixture(cliEnabled: false)
        var alerts = NotificationPreferences()
        alerts.isEnabled = true
        alerts.recoveryEnabled = true
        f.preferences.claudeNotifications = alerts
        let began = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: began.addingTimeInterval(5_000))
        f.store.start()
        try await wait { f.store.notificationController.authorization == .authorized }
        f.clock.advance(1)
        try f.cache.capture(passivePayload(session: 1, used: 95, reset: Int(began.timeIntervalSince1970 + 30)), at: f.clock.read())
        f.store.refresh()
        try await wait { f.notifications.deliveries.count == 1 }
        f.clock.advance(30)
        try await poll(f)
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertEqual(f.store.reportedAt, began, "Fallback preserves the original source time")
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 90)
        try await poll(f)
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertEqual(f.notifications.deliveries.count, 1, "An old high quota is not a fresh recovery observation")
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: f.clock.read(), resetAt: began.addingTimeInterval(5_000))
        try await poll(f)
        try await wait { f.notifications.deliveries.count == 2 }
        XCTAssertEqual(f.factoryCalls.read(), 0)
    }

    func testFutureDatedUnchangedCacheIsRecheckedAtDeadlineAndOnClockOrWake() async throws {
        for trigger in ["poll", "clock", "wake"] {
            let f = try fixture(cliEnabled: false)
            let began = f.clock.read(), future = began.addingTimeInterval(5)
            try writeLocalCache(f, fiveHourUsed: 20, fetchedAt: future, resetAt: began.addingTimeInterval(5_000))
            let bytes = try Data(contentsOf: f.localCacheURL)
            f.store.start()
            XCTAssertEqual(f.store.localCacheState, .invalid)
            XCTAssertNil(f.store.snapshot)
            f.clock.advance(4)
            f.store.handleSystemClockChange(now: f.clock.read())
            XCTAssertEqual(f.store.localCacheState, .invalid, "Five-second tolerance cannot make receivedAt precede fetchedAt")
            XCTAssertNil(f.store.snapshot)
            f.clock.advance(trigger == "poll" ? 15 : 1)
            switch trigger {
            case "clock": f.store.handleSystemClockChange(now: f.clock.read())
            case "wake": f.store.handleSystemWake(now: f.clock.read())
            default: try await poll(f)
            }
            XCTAssertEqual(f.store.localCacheState, .valid, "The identical file becomes usable after the source clock catches up")
            XCTAssertEqual(f.store.reportedAt, future)
            XCTAssertEqual(try Data(contentsOf: f.localCacheURL), bytes)
            XCTAssertEqual(f.factoryCalls.read(), 0)
        }
    }

    func testClockRollbackRevalidatesTheUnchangedFileWithoutFresheningItsTime() async throws {
        let f = try fixture(cliEnabled: false)
        let began = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: 40, fetchedAt: began, resetAt: began.addingTimeInterval(5_000))
        f.store.start()
        let bytes = try Data(contentsOf: f.localCacheURL)
        f.clock.advance(-100)
        f.store.handleSystemClockChange(now: f.clock.read())
        XCTAssertEqual(f.store.localCacheState, .invalid)
        XCTAssertEqual(f.store.reportedAt, began)
        guard case .stale = f.store.connectionState else { return XCTFail("A future report is not current after rollback") }
        f.clock.advance(100)
        try await poll(f)
        XCTAssertEqual(f.store.localCacheState, .valid)
        XCTAssertEqual(f.store.connectionState, .connected)
        XCTAssertEqual(f.store.reportedAt, began)
        XCTAssertEqual(try Data(contentsOf: f.localCacheURL), bytes)
        XCTAssertEqual(f.factoryCalls.read(), 0)
    }

    func testSameTimestampValueChangeDoesNotBecomeANotificationObservation() async throws {
        let f = try fixture(cliEnabled: false)
        var alerts = NotificationPreferences()
        alerts.isEnabled = true
        f.preferences.claudeNotifications = alerts
        let began = f.clock.read(), reset = began.addingTimeInterval(5_000)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: reset)
        f.store.start()
        try await wait { f.store.notificationController.authorization == .authorized }
        try writeLocalCache(f, fiveHourUsed: 95, fetchedAt: began, resetAt: reset)
        try await poll(f)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 5)
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertTrue(f.notifications.deliveries.isEmpty)
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 95, fetchedAt: f.clock.read(), resetAt: reset)
        try await poll(f)
        try await wait { f.notifications.deliveries.count == 1 }
    }

    func testFutureDatedNewAccountClearsOldReportsBeforeItsTimeBecomesUsable() async throws {
        let f = try fixture(cliEnabled: false)
        let began = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: began.addingTimeInterval(10_000))
        try f.cache.capture(passivePayload(session: 1, used: 20), at: began)
        f.store.start()
        try writeLocalCache(f, fiveHourUsed: 95, fetchedAt: began.addingTimeInterval(60),
                            resetAt: began.addingTimeInterval(10_000), account: "00000000-0000-4000-8000-000000000002")
        try await poll(f)
        XCTAssertNil(f.store.snapshot)
        XCTAssertEqual(f.store.localCacheState, .invalid)
        XCTAssertTrue(f.store.passiveReportNeedsConfirmation)
        f.clock.advance(60)
        try await poll(f)
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 5)
        XCTAssertTrue(f.notifications.deliveries.isEmpty)
    }

    func testUnchangedPollsDoNotPublishButAgeAndResetBoundariesStillDo() async throws {
        let f = try fixture(cliEnabled: false)
        let began = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: 40, fetchedAt: began, resetAt: began.addingTimeInterval(4_000))
        f.store.start()
        let publications = ClaudeStoreTestCounter()
        let subscription = f.store.objectWillChange.sink { publications.increment() }
        defer { subscription.cancel() }
        for _ in 0..<3 { f.clock.advance(15); try await poll(f) }
        XCTAssertEqual(publications.read(), 0, "Identical local data and projection should not invalidate the whole dashboard")
        f.clock.advance(3_556)
        try await poll(f)
        XCTAssertEqual(f.store.lastIssue, .staleData)
        let afterAge = publications.read()
        XCTAssertGreaterThan(afterAge, 0)
        try await poll(f)
        XCTAssertEqual(publications.read(), afterAge)
        f.clock.advance(400)
        try await poll(f)
        XCTAssertNil(f.store.snapshot)
        XCTAssertEqual(f.store.lastIssue, .noData)
        XCTAssertGreaterThan(publications.read(), afterAge)
    }

    func testFullyExpiredAcceptedReportPublishesHistoryWithoutQuotaOrNotificationObservation() async throws {
        let f = try fixture(cliEnabled: false)
        var alerts = NotificationPreferences()
        alerts.isEnabled = true
        alerts.recoveryEnabled = true
        f.preferences.claudeNotifications = alerts
        let began = f.clock.read(), reset = began.addingTimeInterval(10)
        try writeLocalCache(f, fiveHourUsed: 100, weeklyUsed: 17.25, fetchedAt: began, resetAt: reset,
                            modelLimits: [("Fable", 33.5)])
        let originalBytes = try Data(contentsOf: f.localCacheURL)
        f.store.start()
        try await wait { f.store.notificationController.authorization == .authorized }
        XCTAssertNotNil(f.store.snapshot?.automaticResolvedWindow)
        XCTAssertNil(f.store.historicalReport)
        f.clock.advance(10)
        try await poll(f)
        let history = try XCTUnwrap(f.store.historicalReport)
        XCTAssertEqual(history.source, .localCache)
        XCTAssertEqual(history.reportedAt, began)
        XCTAssertEqual(history.windows.map(\.usedPercentage), [100, 17.25])
        XCTAssertEqual(history.windows.map(\.resetsAt), [reset, reset])
        XCTAssertEqual(history.modelLimits.map(\.usedPercentage), [33.5])
        XCTAssertNil(f.store.snapshot, "Historical values must not re-enter current quota or Auto selection")
        XCTAssertEqual(f.store.lastIssue, .noData)
        XCTAssertNil(f.store.nextAutomaticRefreshAt)
        let publications = ClaudeStoreTestCounter()
        let subscription = f.store.$historicalReport.dropFirst().sink { _ in publications.increment() }
        defer { subscription.cancel() }
        for _ in 0..<3 { f.clock.advance(15); try await poll(f) }
        XCTAssertEqual(f.store.historicalReport, history)
        XCTAssertEqual(publications.read(), 0, "Unchanged history must not publish on each poll")
        XCTAssertTrue(f.notifications.deliveries.isEmpty)
        XCTAssertEqual(f.factoryCalls.read(), 0)
        XCTAssertEqual(try Data(contentsOf: f.localCacheURL), originalBytes)
        XCTAssertFalse(FileManager.default.fileExists(atPath: f.cache.fileURL.path))
    }

    func testColdLocalHistoryKeepsSourceTimeAcrossClockChangesRestartAndNewReports() async throws {
        let f = try fixture(cliEnabled: false)
        let began = f.clock.read(), fetched = began.addingTimeInterval(-100)
        try writeLocalCache(f, fiveHourUsed: 61.5, fetchedAt: fetched, resetAt: began.addingTimeInterval(-1))
        f.store.start()
        let history = try XCTUnwrap(f.store.historicalReport)
        XCTAssertEqual(history.reportedAt, fetched)
        XCTAssertEqual(history.windows.first?.usedPercentage, 61.5)
        XCTAssertNil(f.store.snapshot)
        let hiddenHistory = ClaudeStoreTestCounter()
        let subscription = f.store.$historicalReport.dropFirst().sink { value in
            if value == nil { hiddenHistory.increment() }
        }
        f.store.handleSystemWake(now: began.addingTimeInterval(-0.005))
        XCTAssertEqual(f.store.historicalReport, history)
        XCTAssertEqual(hiddenHistory.read(), 0, "A wake event a few milliseconds before local receipt must not transiently clear history")
        f.clock.advance(-1)
        f.store.handleSystemClockChange(now: f.clock.read())
        XCTAssertEqual(f.store.historicalReport, history,
                       "The original receivedAt may now be future, while source time and reset remain in the past")
        f.clock.advance(1)
        f.store.handleSystemClockChange(now: f.clock.read())
        XCTAssertEqual(f.store.historicalReport, history)
        XCTAssertEqual(hiddenHistory.read(), 0)
        subscription.cancel()
        f.store.stop()
        XCTAssertNil(f.store.historicalReport, "Disabled monitoring immediately hides history")
        f.clock.advance(10)
        f.store.start()
        XCTAssertEqual(f.store.historicalReport, history, "Rereading the same upstream cache does not change its source time")
        try writeLocalCache(f, fiveHourUsed: 20, fetchedAt: f.clock.read(), resetAt: f.clock.read().addingTimeInterval(20))
        try await poll(f)
        XCTAssertNil(f.store.historicalReport)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 80)
        let updatedAt = f.clock.read()
        f.clock.advance(20)
        try await poll(f)
        XCTAssertEqual(f.store.historicalReport?.reportedAt, updatedAt)
        XCTAssertEqual(f.store.historicalReport?.windows.first?.usedPercentage, 20)
        XCTAssertEqual(f.factoryCalls.read(), 0)
    }

    func testPendingStatuslineCannotReplaceAcceptedHistoryAndColdExpiredReportsRemainUnaccepted() async throws {
        let f = try fixture(cliEnabled: false)
        let began = f.clock.read()
        try f.cache.capture(passivePayload(session: 1, used: 45.5, reset: Int(began.timeIntervalSince1970 + 10)), at: began)
        f.store.start()
        XCTAssertNil(f.store.historicalReport)
        f.clock.advance(10)
        try await poll(f)
        let accepted = try XCTUnwrap(f.store.historicalReport)
        XCTAssertEqual(accepted.source, .statusline)
        XCTAssertEqual(accepted.windows.first?.usedPercentage, 45.5)
        try f.cache.capture(passivePayload(session: 2, used: 95), at: f.clock.read())
        f.store.refresh()
        let oldConfirmation = try XCTUnwrap(f.store.pendingPassiveConfirmationID)
        XCTAssertEqual(f.store.historicalReport, accepted, "A pending candidate cannot replace an already accepted historical report")
        XCTAssertTrue(f.store.passiveReportNeedsConfirmation)
        f.store.stop()
        XCTAssertNil(f.store.historicalReport)
        f.store.adoptPendingPassiveReport(expectedConfirmationID: oldConfirmation)
        XCTAssertNil(f.store.historicalReport)
        f.store.start()
        let newConfirmation = try XCTUnwrap(f.store.pendingPassiveConfirmationID)
        XCTAssertNotEqual(newConfirmation, oldConfirmation)
        f.store.adoptPendingPassiveReport(expectedConfirmationID: oldConfirmation)
        XCTAssertEqual(f.store.historicalReport, accepted)
        XCTAssertNil(f.store.snapshot)
        XCTAssertEqual(f.store.pendingPassiveConfirmationID, newConfirmation,
                       "An obsolete dialog cannot replace history with the pending report")

        let cold = try fixture(cliEnabled: false)
        cold.store.start()
        XCTAssertNil(cold.store.historicalReport, "No prior accepted report means no history")
        let expired = ClaudeQuotaReport(source: .statusline, reportedAt: began.addingTimeInterval(-100), receivedAt: began,
            windows: [.init(kind: .fiveHour, usedPercentage: 45.5, resetsAt: began.addingTimeInterval(-1))],
            producerID: String(repeating: "a", count: 64))
        try writePassiveReport(expired, cache: cold.cache)
        cold.store.refresh()
        XCTAssertNil(cold.store.historicalReport, "Cold expired statusline data must not bypass the existing acceptance rule")
        XCTAssertNil(cold.store.snapshot)
        XCTAssertEqual(cold.factoryCalls.read(), 0)
    }

    func testIdentityLossImmediatelyClearsHistoryAndLateCLICannotRestoreIt() async throws {
        let f = try fixture()
        let began = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: 80, fetchedAt: began.addingTimeInterval(-100), resetAt: began.addingTimeInterval(-1))
        f.store.start()
        try await wait { await f.fetcher.count() == 1 }
        XCTAssertEqual(f.store.historicalReport?.windows.first?.usedPercentage, 80)
        try FileManager.default.removeItem(at: f.localCacheURL)
        try await poll(f)
        XCTAssertNil(f.store.historicalReport)
        XCTAssertNil(f.store.snapshot)
        await f.fetcher.complete(.success(report(at: began, used: 99, resetAt: began.addingTimeInterval(10))))
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertNil(f.store.snapshot, "The retired CLI result would be current if accepted")
        XCTAssertNil(f.store.historicalReport)
        f.clock.advance(10)
        try await poll(f)
        XCTAssertNil(f.store.historicalReport, "The rejected late result must not become history when its window expires")
        f.store.setCLIUsageEnabled(false)
        try writeLocalCache(f, fiveHourUsed: 25, fetchedAt: began.addingTimeInterval(-50), resetAt: began.addingTimeInterval(-1),
                            account: "00000000-0000-4000-8000-000000000002")
        try await poll(f)
        XCTAssertEqual(f.store.historicalReport?.windows.first?.usedPercentage, 25)
        XCTAssertEqual(f.store.historicalReport?.reportedAt, began.addingTimeInterval(-50))
        XCTAssertNil(f.store.snapshot)
        XCTAssertTrue(f.notifications.deliveries.isEmpty)
    }

    func testDisablingCLIAlsoDropsItsHistoricalReportWithoutPersistingIt() async throws {
        let f = try fixture()
        let began = f.clock.read()
        f.store.start()
        try await wait { await f.fetcher.count() == 1 }
        await f.fetcher.complete(.success(report(at: began, used: 75, resetAt: began.addingTimeInterval(10))))
        try await wait { !f.store.isRefreshing }
        f.clock.advance(10)
        try await poll(f)
        XCTAssertEqual(f.store.historicalReport?.source, .cliUsage)
        XCTAssertEqual(f.store.historicalReport?.windows.first?.usedPercentage, 75)
        XCTAssertNil(f.store.snapshot)
        f.store.setCLIUsageEnabled(false)
        XCTAssertNil(f.store.historicalReport)
        XCTAssertNil(f.store.snapshot)
        XCTAssertNil(f.store.nextAutomaticRefreshAt)
        XCTAssertFalse(FileManager.default.fileExists(atPath: f.cache.fileURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: f.localCacheURL.path))
    }

    func testOneTimeReadCoalescesClicksAndNeverRetriesAfterTimeoutWhileAutomaticCLIIsOff() async throws {
        let f = try fixture(cliEnabled: false)
        f.store.start()
        for _ in 0..<4 { f.store.readOnceWithCLI() }
        try await wait { await f.fetcher.count() == 1 }
        for _ in 0..<3 {
            f.clock.advance(600)
            f.store.readOnceWithCLI()
            f.store.refresh(trigger: .popover)
            f.store.handleSystemWake(now: f.clock.read())
            try await poll(f)
        }
        let pendingCalls = await f.fetcher.count()
        XCTAssertEqual(pendingCalls, 1)
        XCTAssertFalse(f.store.canReadOnceWithCLI)
        await f.fetcher.complete(.failure(.timedOut))
        try await wait { !f.store.isRefreshing && !f.store.isRetiringCLI }
        for _ in 0..<4 {
            f.clock.advance(3_600)
            try await poll(f)
            f.store.refresh(trigger: .quotaReset)
            f.store.popoverWillOpen(now: f.clock.read())
            f.store.handleSystemWake(now: f.clock.read())
        }
        let afterTimeout = await f.fetcher.count()
        XCTAssertEqual(afterTimeout, 1, "Timeout and later timer/reset/wake events cannot repeat a one-time read")
        XCTAssertEqual(f.factoryCalls.read(), 1)
        XCTAssertFalse(f.preferences.claudeCLIUsageEnabled)
        XCTAssertNil(f.store.nextAutomaticRefreshAt)
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 2 }
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 30)))
        try await wait { !f.store.isRefreshing && !f.store.isRetiringCLI }
        XCTAssertEqual(f.factoryCalls.read(), 2, "Only another explicit click starts a new one-time client")
    }

    func testFinishedOneTimeReadKeepsTheButtonClosedUntilShutdownCompletes() async throws {
        let pool = ClaudeRetirementTestPool()
        let f = try fixture(cliEnabled: false, fetcherFactory: { _ in pool.make() })
        addTeardownBlock { pool.releaseAndFinishAll() }
        f.store.start()
        f.store.readOnceWithCLI()
        try await wait { pool.client(0)?.fetches.read() == 1 }
        let first = try XCTUnwrap(pool.client(0))
        first.complete(.success(report(at: f.clock.read(), used: 30)))
        try await wait { first.shutdownStarted.read() == 1 }
        XCTAssertFalse(f.store.isRefreshing)
        XCTAssertTrue(f.store.isRetiringCLI)
        XCTAssertFalse(f.store.canReadOnceWithCLI)
        for _ in 0..<3 {
            f.store.readOnceWithCLI()
            f.store.refresh(trigger: .background)
            f.store.handleSystemWake(now: f.clock.read())
        }
        XCTAssertEqual(pool.count, 1)
        first.allowShutdown()
        try await wait { !f.store.isRetiringCLI }
        XCTAssertTrue(f.store.canReadOnceWithCLI)
        XCTAssertEqual(pool.count, 1, "Clicks rejected while retiring cannot become deferred one-time reads")
        f.store.readOnceWithCLI()
        try await wait { pool.client(1)?.fetches.read() == 1 }
        XCTAssertEqual(pool.maximumActive, 1)
        let second = try XCTUnwrap(pool.client(1))
        second.complete(.success(report(at: f.clock.read(), used: 20)))
        try await wait { !f.store.isRefreshing && !f.store.isRetiringCLI }
        XCTAssertEqual(pool.active, 0)
        XCTAssertNil(f.store.nextAutomaticRefreshAt)
        XCTAssertFalse(first.shutdownTimedOut)
    }

    func testRetirementWaitsForBothShutdownAndFetchTailBeforeOneCoalescedAutomaticRead() async throws {
        for shutdownFirst in [true, false] {
            let pool = ClaudeRetirementTestPool()
            let f = try fixture(cliEnabled: false, fetcherFactory: { _ in pool.make() })
            addTeardownBlock { pool.releaseAndFinishAll() }
            f.store.start()
            f.store.readOnceWithCLI()
            try await wait { pool.client(0)?.fetches.read() == 1 }
            let first = try XCTUnwrap(pool.client(0))
            let start = ContinuousClock.now
            f.store.setCLIUsageEnabled(true)
            XCTAssertLessThan(start.duration(to: ContinuousClock.now), .milliseconds(200), "Retirement cannot block MainActor")
            try await wait { first.shutdownStarted.read() == 1 }
            for _ in 0..<3 {
                f.store.setCLIUsageEnabled(false)
                f.store.setCLIUsageEnabled(true)
                f.store.refresh(trigger: .background)
                f.store.handleSystemWake(now: f.clock.read())
                f.store.readOnceWithCLI()
            }
            XCTAssertTrue(f.store.isRetiringCLI)
            XCTAssertFalse(f.store.canReadOnceWithCLI)
            XCTAssertEqual(pool.count, 1, "No replacement may even be constructed while cleanup owns the gate")
            if shutdownFirst {
                first.allowShutdown()
                try await wait { first.shutdownFinished.read() == 1 }
            } else {
                first.complete(.success(report(at: f.clock.read(), used: 99)))
                try await wait { first.fetchReturned.read() == 1 }
            }
            XCTAssertTrue(f.store.isRetiringCLI, "Completing just one half must not release the gate")
            XCTAssertEqual(pool.count, 1)
            f.clock.advance(60)
            if shutdownFirst { first.complete(.success(report(at: f.clock.read(), used: 99))) }
            else { first.allowShutdown() }
            try await wait { pool.client(1)?.fetches.read() == 1 }
            let second = try XCTUnwrap(pool.client(1))
            XCTAssertFalse(f.store.isRetiringCLI)
            XCTAssertNil(f.store.snapshot, "The retired generation's late success cannot publish")
            XCTAssertEqual(pool.count, 2, "Rapid automatic-mode intents coalesce into one replacement")
            XCTAssertEqual(pool.maximumActive, 1)
            second.complete(.success(report(at: f.clock.read(), used: 20)))
            try await wait { !f.store.isRefreshing }
            XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 80)
            f.store.stop()
            try await wait { !f.store.isRetiringCLI }
            XCTAssertEqual(pool.active, 0)
            XCTAssertFalse(first.shutdownTimedOut)
            XCTAssertTrue(f.notifications.deliveries.isEmpty)
        }
    }

    func testStopAndShutdownDiscardTheAutomaticIntentWaitingForAnOldFetchTail() async throws {
        for terminal in [false, true] {
            let pool = ClaudeRetirementTestPool()
            let f = try fixture(cliEnabled: false, fetcherFactory: { _ in pool.make() })
            addTeardownBlock { pool.releaseAndFinishAll() }
            f.store.start()
            f.store.readOnceWithCLI()
            try await wait { pool.client(0)?.fetches.read() == 1 }
            let first = try XCTUnwrap(pool.client(0))
            f.store.setCLIUsageEnabled(true)
            try await wait { first.shutdownStarted.read() == 1 }
            first.allowShutdown()
            try await wait { first.shutdownFinished.read() == 1 }
            XCTAssertTrue(f.store.isRetiringCLI, "The old async tail is still outstanding")
            if terminal { f.store.shutdown() } else { f.store.stop() }
            first.complete(.success(report(at: f.clock.read(), used: 99)))
            try await wait { !f.store.isRetiringCLI }
            f.store.refresh(trigger: .background)
            f.store.readOnceWithCLI()
            XCTAssertEqual(pool.count, 1)
            XCTAssertEqual(pool.active, 0)
            XCTAssertNil(f.store.snapshot)
            XCTAssertNil(f.store.nextAutomaticRefreshAt)
            XCTAssertFalse(first.shutdownTimedOut)
        }
    }

    func testThreeSourceRoundTripKeepsUnsentThresholdsAndIgnoresEqualTimeRecovery() async throws {
        let f = try fixture()
        var alerts = NotificationPreferences()
        alerts.isEnabled = true
        alerts.recoveryEnabled = true
        f.preferences.claudeNotifications = alerts
        let began = f.clock.read(), reset = began.addingTimeInterval(20_000)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: reset)
        f.store.start()
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 1 }
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertTrue(f.notifications.deliveries.isEmpty)

        f.clock.advance(1)
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 85, resetAt: reset)))
        try await wait { !f.store.isRefreshing && f.notifications.deliveries.count == 1 }
        XCTAssertEqual(f.store.source, .cliUsage)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 15)
        f.store.setCLIUsageEnabled(false)
        try await wait { !f.store.isRetiringCLI }
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertEqual(f.store.reportedAt, began, "The older high reading is not a recovery observation")

        f.clock.advance(1)
        let bridgeDate = f.clock.read()
        try f.cache.capture(passivePayload(session: 1, used: 95, reset: Int(reset.timeIntervalSince1970)), at: bridgeDate)
        try await poll(f)
        try await wait { f.notifications.deliveries.count == 2 }
        let criticalAlert = try XCTUnwrap(f.notifications.deliveries.last)
        XCTAssertEqual(f.store.source, .statusline)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 5,
                       "The previously unsent critical threshold survives the CLI-to-passive transition")

        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: bridgeDate, resetAt: reset)
        try await poll(f)
        XCTAssertEqual(f.store.source, .localCache, "The primary source wins an equal-time tie")
        XCTAssertEqual(f.store.reportedAt, bridgeDate)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 90)
        XCTAssertEqual(f.notifications.deliveries.count, 2,
                       "Different values at the same observation time cannot create a recovery")

        f.store.setCLIUsageEnabled(true)
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 2 }
        f.clock.advance(1)
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 96, resetAt: reset)))
        try await wait { !f.store.isRefreshing }
        XCTAssertEqual(f.store.source, .cliUsage)
        f.store.setCLIUsageEnabled(false)
        try await wait { !f.store.isRetiringCLI }
        try await poll(f)
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertEqual(f.store.reportedAt, bridgeDate)
        XCTAssertEqual(f.notifications.deliveries.count, 2,
                       "Neither another CLI low reading nor fallback may replay either threshold")
        XCTAssertNil(f.store.historicalReport)
        XCTAssertNil(f.store.nextAutomaticRefreshAt)
        let calls = await f.fetcher.count()
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(f.factoryCalls.read(), 2)

        let nextReset = reset.addingTimeInterval(20_000)
        f.clock.advance(1)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: f.clock.read(), resetAt: nextReset)
        try await poll(f)
        try await wait { f.notifications.deliveries.count == 3 }
        f.clock.advance(1)
        try f.cache.capture(passivePayload(session: 1, used: 95, reset: Int(nextReset.timeIntervalSince1970)), at: f.clock.read())
        try await poll(f)
        try await wait { f.notifications.deliveries.count == 4 }
        XCTAssertEqual(f.store.source, .statusline)
        XCTAssertEqual(f.notifications.deliveries.last, criticalAlert,
                       "A genuine new cycle still permits the same critical alert")
        XCTAssertFalse(f.preferences.claudeCLIUsageEnabled)
    }

    func testInstallationChangeInvalidatesPendingAdoptionAfterCLIFailureAndLocalHistory() async throws {
        let f = try fixture(cliEnabled: false, legacyInstallation: false)
        var alerts = NotificationPreferences()
        alerts.isEnabled = true
        alerts.recoveryEnabled = true
        f.preferences.claudeNotifications = alerts
        let began = f.clock.read(), localReset = began.addingTimeInterval(10)
        try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: localReset)
        f.store.start()
        try await wait { f.store.notificationController.authorization == .authorized }
        f.clock.advance(1)
        try f.cache.capture(passivePayload(session: 1, used: 95), at: f.clock.read())
        f.store.refresh()
        let oldConfirmation = try XCTUnwrap(f.store.pendingPassiveConfirmationID)
        XCTAssertEqual(f.store.source, .localCache)
        XCTAssertEqual(f.store.reportedAt, began)

        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 1 }
        await f.fetcher.complete(.failure(.timedOut))
        try await wait { !f.store.isRefreshing && !f.store.isRetiringCLI }
        XCTAssertEqual(f.store.lastCLIReadIssue, .timedOut)
        XCTAssertNil(f.store.lastIssue, "The failed one-time read does not replace valid local data")
        XCTAssertEqual(f.store.pendingPassiveConfirmationID, oldConfirmation)
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 90)

        f.clock.advance(10)
        try await poll(f)
        let history = try XCTUnwrap(f.store.historicalReport)
        XCTAssertEqual(history.source, .localCache)
        XCTAssertEqual(history.reportedAt, began)
        XCTAssertNil(f.store.snapshot)
        XCTAssertEqual(f.store.pendingPassiveConfirmationID, oldConfirmation,
                       "The pending report must not silently replace accepted history")

        let installation = try f.store.previewStatuslineInstall()
        try f.store.installStatusline(installation)
        XCTAssertFalse(f.store.passiveReportNeedsConfirmation)
        XCTAssertNil(f.store.pendingPassiveConfirmationID)
        f.store.adoptPendingPassiveReport(expectedConfirmationID: oldConfirmation)
        f.store.refresh()
        XCTAssertEqual(f.store.historicalReport, history)
        XCTAssertNil(f.store.snapshot, "The old dialog and unbound disk report cannot cross the new installation")
        XCTAssertNil(f.preferences.claudePassiveProducerID)
        XCTAssertTrue(f.notifications.deliveries.isEmpty)

        f.clock.advance(1)
        try f.cache.capture(passivePayload(session: 1, used: 50), at: f.clock.read(),
                            installationID: installation.installationID)
        try await poll(f)
        XCTAssertEqual(f.store.source, .statusline)
        XCTAssertEqual(f.store.reportedAt, f.clock.read())
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 50)
        XCTAssertNil(f.store.historicalReport)
        XCTAssertFalse(f.store.passiveReportNeedsConfirmation)
        f.clock.advance(1)
        try f.cache.capture(passivePayload(session: 1, used: 95), at: f.clock.read(),
                            installationID: installation.installationID)
        try await poll(f)
        try await wait { f.notifications.deliveries.count == 1 }
        XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 5)
        XCTAssertEqual(f.store.lastCLIReadIssue, .timedOut, "The last explicit attempt remains separate from the selected source")
        let calls = await f.fetcher.count()
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(f.factoryCalls.read(), 1)
        XCTAssertFalse(f.preferences.claudeCLIUsageEnabled)
        XCTAssertNil(f.store.nextAutomaticRefreshAt)
    }

    func testMonitoringRestartKeepsNewAccountHistoryWhileBothCLIRetirementHalvesFinish() async throws {
        for shutdownFirst in [true, false] {
            let pool = ClaudeRetirementTestPool()
            let f = try fixture(fetcherFactory: { _ in pool.make() })
            addTeardownBlock { pool.releaseAndFinishAll() }
            var alerts = NotificationPreferences()
            alerts.isEnabled = true
            alerts.recoveryEnabled = true
            f.preferences.claudeNotifications = alerts
            let began = f.clock.read()
            try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: began.addingTimeInterval(10_000))
            f.store.start()
            f.store.readOnceWithCLI()
            try await wait { pool.client(0)?.fetches.read() == 1 }
            let first = try XCTUnwrap(pool.client(0))
            XCTAssertEqual(f.store.source, .localCache)
            f.store.stop()
            try await wait { first.shutdownStarted.read() == 1 }

            f.clock.advance(1)
            let replacementDate = f.clock.read()
            try writeLocalCache(f, fiveHourUsed: 40, fetchedAt: replacementDate,
                                resetAt: replacementDate.addingTimeInterval(10),
                                account: "00000000-0000-4000-8000-000000000002")
            f.store.start()
            XCTAssertEqual(f.store.source, .localCache)
            XCTAssertEqual(f.store.reportedAt, replacementDate)
            XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 60)
            XCTAssertTrue(f.store.isRetiringCLI)
            XCTAssertFalse(f.store.canReadOnceWithCLI)
            XCTAssertEqual(pool.count, 1)

            f.clock.advance(11)
            try await poll(f)
            let history = try XCTUnwrap(f.store.historicalReport)
            XCTAssertEqual(history.source, .localCache)
            XCTAssertEqual(history.reportedAt, replacementDate)
            XCTAssertNil(f.store.snapshot, "Passive expiry keeps progressing while CLI cleanup is blocked")
            for _ in 0..<3 {
                f.store.refresh(trigger: .manual)
                f.store.readOnceWithCLI()
            }
            if shutdownFirst {
                first.allowShutdown()
                try await wait { first.shutdownFinished.read() == 1 }
            } else {
                first.complete(.success(report(at: f.clock.read(), used: 99)))
                try await wait { first.fetchReturned.read() == 1 }
            }
            try await poll(f)
            XCTAssertTrue(f.store.isRetiringCLI)
            XCTAssertEqual(pool.count, 1, "One completed half cannot admit a replacement after monitoring restarts")
            XCTAssertEqual(f.store.historicalReport, history)
            XCTAssertNil(f.store.snapshot)
            XCTAssertTrue(f.notifications.deliveries.isEmpty)

            if shutdownFirst { first.complete(.success(report(at: f.clock.read(), used: 99))) }
            else { first.allowShutdown() }
            try await wait { pool.client(1)?.fetches.read() == 1 }
            let second = try XCTUnwrap(pool.client(1))
            XCTAssertEqual(pool.count, 2, "Restart and repeated refreshes coalesce into one new automatic read")
            XCTAssertEqual(pool.maximumActive, 1)
            XCTAssertEqual(f.store.historicalReport, history)
            XCTAssertNil(f.store.snapshot, "The old account's late success cannot replace the new account's history")
            XCTAssertNil(f.store.lastCLIReadAt)
            XCTAssertNil(f.store.lastCLIReadIssue)
            f.clock.advance(1)
            second.complete(.success(report(at: f.clock.read(), used: 95)))
            try await wait { !f.store.isRefreshing && f.notifications.deliveries.count == 1 }
            XCTAssertEqual(f.store.source, .cliUsage)
            XCTAssertEqual(f.store.reportedAt, f.clock.read())
            XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, 5)
            XCTAssertNil(f.store.historicalReport)
            XCTAssertEqual(second.fetches.read(), 1)
            f.store.stop()
            try await wait { !f.store.isRetiringCLI }
            XCTAssertEqual(pool.active, 0)
            XCTAssertFalse(first.shutdownTimedOut)
        }
    }

    func testFixedSeedPassiveEventCombinationsPreserveHistoryAndNotificationContinuity() async throws {
        enum Event: String { case local, statusline, reread, manual, wake, clockChange, poll }
        // Deliberately bounded permutations, not an open-ended random walk. Each
        // source write is strictly newer, so the expected observation is known
        // without reproducing the production source-selection implementation.
        for seed in [UInt64(0x94), 0x418, 0x420] {
            let f = try fixture(cliEnabled: false)
            var alerts = NotificationPreferences()
            alerts.isEnabled = true
            alerts.recoveryEnabled = true
            f.preferences.claudeNotifications = alerts
            let began = f.clock.read()
            var reset = began.addingTimeInterval(40)
            try writeLocalCache(f, fiveHourUsed: 10, fetchedAt: began, resetAt: reset)
            f.store.start()
            try await wait { f.store.notificationController.authorization == .authorized }
            var generator = seed
            var step = 0
            var expectedSource = ClaudeQuotaSource.localCache
            var expectedDate = began
            var expectedRemaining = 90.0
            var expectedNotifications = 0
            var isHistory = false
            let prefix = "seed=0x" + String(seed, radix: 16)
            await assertPassiveSequenceState(f, source: expectedSource, reportedAt: expectedDate,
                remaining: expectedRemaining, history: isHistory, notifications: 0, context: prefix + " step=0 start")

            for round in 0..<2 {
                var events: [Event] = [.local, .statusline, .reread, .manual, .wake, .clockChange, .poll]
                for index in stride(from: events.count - 1, through: 1, by: -1) {
                    generator = generator &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                    events.swapAt(index, Int((generator >> 32) % UInt64(index + 1)))
                }
                for event in events {
                    step += 1
                    f.clock.advance(1)
                    let context = "\(prefix) step=\(step) round=\(round) event=\(event.rawValue)"
                    switch event {
                    case .local, .statusline:
                        expectedSource = event == .local ? .localCache : .statusline
                        expectedDate = f.clock.read()
                        expectedRemaining = 5
                        isHistory = false
                        if event == .local {
                            try writeLocalCache(f, fiveHourUsed: 95, fetchedAt: expectedDate, resetAt: reset)
                        } else {
                            try f.cache.capture(passivePayload(session: 1, used: 95, reset: Int(reset.timeIntervalSince1970)),
                                                at: expectedDate)
                        }
                        f.store.rereadPassiveSources()
                        if expectedNotifications == 0 {
                            expectedNotifications = 1
                            try await wait { f.notifications.deliveries.count == 1 }
                        }
                    case .reread: f.store.rereadPassiveSources()
                    case .manual: f.store.refresh(trigger: .manual)
                    case .wake: f.store.handleSystemWake(now: f.clock.read())
                    case .clockChange: f.store.handleSystemClockChange(now: f.clock.read())
                    case .poll: try await poll(f)
                    }
                    await assertPassiveSequenceState(f, source: expectedSource, reportedAt: expectedDate,
                        remaining: expectedRemaining, history: isHistory, notifications: expectedNotifications,
                        context: context)
                }

                step += 1
                f.clock.advance(reset.timeIntervalSince(f.clock.read()))
                f.store.rereadPassiveSources()
                isHistory = true
                await assertPassiveSequenceState(f, source: expectedSource, reportedAt: expectedDate,
                    remaining: expectedRemaining, history: true, notifications: 1,
                    context: "\(prefix) step=\(step) round=\(round) event=expire-at-reset")
                reset = reset.addingTimeInterval(40)
            }

            // Expiry and source switches must not mute a genuine recovery or
            // its next crossing. These positive events also expose any earlier
            // extra delivery rather than allowing a final no-notification check.
            for used in [10.0, 95.0] {
                step += 1
                f.clock.advance(1)
                expectedDate = f.clock.read()
                try writeLocalCache(f, fiveHourUsed: used, fetchedAt: expectedDate, resetAt: reset)
                f.store.rereadPassiveSources()
                expectedNotifications += 1
                let deliveryCount = expectedNotifications
                try await wait { f.notifications.deliveries.count == deliveryCount }
                await assertPassiveSequenceState(f, source: .localCache, reportedAt: expectedDate,
                    remaining: 100 - used, history: false, notifications: deliveryCount,
                    context: "\(prefix) step=\(step) event=\(used == 10 ? "refill" : "new-crossing")")
            }
        }
    }

    func testAdvancingWallClockDoesNotMoveOverdueAutomaticWorkPastEveryPoll() async throws {
        let f = try fixture()
        f.preferences.claudeRefreshInterval = .oneMinute
        f.store.start()
        try await wait { await f.fetcher.count() == 1 }
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 40)))
        try await wait { !f.store.isRefreshing }
        f.clock.advance(601)
        f.clock.setReadStep(0.001)
        try await poll(f)
        try await wait { await f.fetcher.count() == 2 }
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 45)))
        try await wait { !f.store.isRefreshing }
    }

    func testRecentAcceptedPassiveDataSkipsAutomaticCLIUntilOriginalTimeExpires() async throws {
        let f = try fixture()
        f.preferences.claudeRefreshInterval = .oneMinute
        let began = f.clock.read()
        try f.cache.capture(passivePayload(session: 1, used: 40), at: began)
        f.store.start()
        for _ in 0..<9 {
            f.clock.advance(60)
            try f.cache.capture(passivePayload(session: 1, used: 40), at: f.clock.read())
            try await poll(f)
            f.store.refresh(trigger: .popover)
        }
        XCTAssertEqual(f.factoryCalls.read(), 0)
        XCTAssertEqual(f.store.reportedAt, began, "Duplicate receipt is not a new observation")
        XCTAssertEqual(f.store.nextAutomaticRefreshAt, began.addingTimeInterval(600))
        f.clock.advance(60)
        try await poll(f)
        try await wait { await f.fetcher.count() == 1 }
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 45)))
        try await wait { !f.store.isRefreshing }
    }

    func testWeeklyOnlyFreshReportAndThirtyMinuteCadenceDoNotCauseMissingWindowReads() async throws {
        let f = try fixture()
        f.preferences.claudeRefreshInterval = .thirtyMinutes
        let began = f.clock.read()
        try writeLocalCache(f, fiveHourUsed: nil, weeklyUsed: 40, fetchedAt: began,
                            resetAt: began.addingTimeInterval(20_000))
        f.store.start()
        XCTAssertEqual(f.factoryCalls.read(), 0)
        f.clock.advance(600)
        try await poll(f)
        XCTAssertEqual(f.store.lastIssue, .staleData)
        XCTAssertEqual(f.factoryCalls.read(), 0, "A display age boundary does not shorten the chosen cadence")
        XCTAssertEqual(f.store.nextAutomaticRefreshAt, began.addingTimeInterval(1_800))
        f.clock.advance(1_200)
        try await poll(f)
        try await wait { await f.fetcher.count() == 1 }
        let weekly = ClaudeQuotaReport(source: .cliUsage, reportedAt: f.clock.read(), receivedAt: f.clock.read(),
            windows: [.init(kind: .weekly, usedPercentage: 41, resetsAt: began.addingTimeInterval(20_000))])
        await f.fetcher.complete(.success(weekly))
        try await wait { !f.store.isRefreshing }
        f.clock.advance(15)
        try await poll(f)
        let calls = await f.fetcher.count()
        XCTAssertEqual(calls, 1)
        XCTAssertNil(f.store.snapshot?.defaultBucket?.window(.fiveHour))
    }

    func testAutomaticCooldownUsesElapsedTimeAndSurvivesOptionAndIntervalChanges() async throws {
        let f = try fixture()
        f.store.start()
        try await wait { await f.fetcher.count() == 1 }
        f.clock.advance(20)
        await f.fetcher.complete(.failure(.timedOut))
        try await wait { !f.store.isRefreshing }
        f.clock.moveWallClock(8_000)
        f.store.handleSystemClockChange(now: f.clock.read())
        f.store.refresh(trigger: .systemWake)
        XCTAssertEqual(f.store.automaticReadState, .cooldown)
        XCTAssertEqual(f.store.nextAutomaticRefreshAt, f.clock.read().addingTimeInterval(60))
        f.store.setCLIUsageEnabled(false)
        try await wait { !f.store.isRetiringCLI }
        f.store.setRefreshInterval(.oneMinute)
        f.store.setCLIUsageEnabled(true)
        for trigger in [RefreshTrigger.popover, .systemWake, .quotaReset, .background] { f.store.refresh(trigger: trigger) }
        var calls = await f.fetcher.count()
        XCTAssertEqual(calls, 1)
        f.clock.advance(59)
        try await poll(f)
        calls = await f.fetcher.count()
        XCTAssertEqual(calls, 1)
        f.clock.advance(1)
        try await poll(f)
        try await wait { await f.fetcher.count() == 2 }
        await f.fetcher.complete(.failure(.timedOut))
        try await wait { !f.store.isRefreshing }
        XCTAssertEqual(f.store.nextAutomaticRefreshAt, f.clock.read().addingTimeInterval(120))
    }

    func testExplicitReadBypassesRecentDataAndSharesFailureGateWithoutBackgroundError() async throws {
        let f = try fixture()
        try writeLocalCache(f, fiveHourUsed: 40, fetchedAt: f.clock.read(), resetAt: f.clock.read().addingTimeInterval(20_000))
        f.store.start()
        XCTAssertEqual(f.factoryCalls.read(), 0)
        f.store.readOnceWithCLI()
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 1 }
        await f.fetcher.complete(.failure(.timedOut))
        try await wait { !f.store.isRefreshing }
        XCTAssertEqual(f.store.lastCLIReadIssue, .timedOut)
        XCTAssertNil(f.store.lastIssue, "An explicit failure remains independent of accepted passive data")
        XCTAssertEqual(f.store.automaticReadState, .cooldown)
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 2 }
        f.clock.advance(1)
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 45)))
        try await wait { !f.store.isRefreshing }
        f.store.refresh(trigger: .background)
        let calls = await f.fetcher.count()
        XCTAssertEqual(calls, 2, "Explicit success does not immediately provoke another automatic read")
        XCTAssertTrue(f.preferences.claudeCLIUsageEnabled)
    }

    func testLoginSuspendsAutomaticReadsUntilAnExplicitSuccessfulRead() async throws {
        let f = try fixture()
        f.store.start()
        try await wait { await f.fetcher.count() == 1 }
        await f.fetcher.complete(.failure(.loginRequired))
        try await wait { !f.store.isRefreshing }
        XCTAssertEqual(f.store.automaticReadState, .suspended)
        XCTAssertNil(f.store.nextAutomaticRefreshAt)
        f.clock.advance(10_000)
        try await poll(f)
        f.store.refresh(trigger: .systemWake)
        let calls = await f.fetcher.count()
        XCTAssertEqual(calls, 1)
        f.store.readOnceWithCLI()
        try await wait { await f.fetcher.count() == 2 }
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 20)))
        try await wait { !f.store.isRefreshing }
        XCTAssertNotEqual(f.store.automaticReadState, .suspended)
        XCTAssertNotNil(f.store.nextAutomaticRefreshAt)
    }

    func testNewWeeklyPassiveReportCannotSatisfyAnExpiredFiveHourResetTarget() async throws {
        let f = try fixture()
        f.preferences.claudeRefreshInterval = .thirtyMinutes
        let began = f.clock.read()
        f.store.start()
        try await wait { await f.fetcher.count() == 1 }
        await f.fetcher.complete(.success(report(at: began, used: 90, resetAt: began.addingTimeInterval(55))))
        try await wait { !f.store.isRefreshing }
        f.clock.advance(60)
        let payload = Data(#"{"session_id":"00000000-0000-0000-0000-000000000001","rate_limits":{"seven_day":{"used_percentage":40,"resets_at":2000020000}}}"#.utf8)
        try f.cache.capture(payload, at: f.clock.read())
        try await poll(f)
        try await wait { await f.fetcher.count() == 2 }
        let weekly = ClaudeQuotaReport(source: .cliUsage, reportedAt: f.clock.read(), receivedAt: f.clock.read(),
            windows: [.init(kind: .weekly, usedPercentage: 40, resetsAt: began.addingTimeInterval(20_000))])
        await f.fetcher.complete(.success(weekly))
        try await wait { !f.store.isRefreshing }
        f.clock.advance(15)
        try await poll(f)
        let calls = await f.fetcher.count()
        XCTAssertEqual(calls, 2, "A successful weekly-only observation ends the attempt without a missing-5h loop")
    }

    func testPendingDifferentProducerCannotSuppressAutomaticReadOfOldAcceptedData() async throws {
        let f = try fixture()
        let began = f.clock.read()
        try f.cache.capture(passivePayload(session: 1, used: 40), at: began)
        f.store.start()
        f.clock.advance(601)
        try f.cache.capture(passivePayload(session: 2, used: 50), at: f.clock.read())
        f.store.refresh(trigger: .background)
        XCTAssertTrue(f.store.passiveReportNeedsConfirmation)
        try await wait { await f.fetcher.count() == 1 }
        await f.fetcher.complete(.success(report(at: f.clock.read(), used: 45)))
        try await wait { !f.store.isRefreshing }
    }

    private func assertPassiveSequenceState(
        _ f: Fixture, source: ClaudeQuotaSource, reportedAt: Date, remaining: Double,
        history: Bool, notifications: Int, context: String,
        file: StaticString = #filePath, line: UInt = #line
    ) async {
        let calls = await f.fetcher.count()
        XCTAssertEqual(calls, 0, context, file: file, line: line)
        XCTAssertEqual(f.factoryCalls.read(), 0, context, file: file, line: line)
        XCTAssertFalse(f.preferences.claudeCLIUsageEnabled, context, file: file, line: line)
        XCTAssertFalse(f.store.isRefreshing, context, file: file, line: line)
        XCTAssertNil(f.store.nextAutomaticRefreshAt, context, file: file, line: line)
        XCTAssertFalse(f.store.passiveReportNeedsConfirmation, context, file: file, line: line)
        XCTAssertEqual(f.store.source, source, context, file: file, line: line)
        XCTAssertEqual(f.store.reportedAt, reportedAt, context, file: file, line: line)
        XCTAssertEqual(f.notifications.deliveries.count, notifications, context, file: file, line: line)
        if history {
            XCTAssertNil(f.store.snapshot, context, file: file, line: line)
            XCTAssertEqual(f.store.historicalReport?.source, source, context, file: file, line: line)
            XCTAssertEqual(f.store.historicalReport?.reportedAt, reportedAt, context, file: file, line: line)
            XCTAssertEqual(f.store.historicalReport?.windows.map(\.usedPercentage), [100 - remaining],
                           context, file: file, line: line)
        } else {
            XCTAssertNil(f.store.historicalReport, context, file: file, line: line)
            XCTAssertEqual(f.store.snapshot?.fetchedAt, reportedAt, context, file: file, line: line)
            XCTAssertEqual(f.store.snapshot?.defaultBucket?.window(.fiveHour)?.preciseRemainingPercent, remaining,
                           context, file: file, line: line)
        }
    }

    private func writeLocalCacheBytes(_ fixture: Fixture, _ contents: String) throws {
        try FileManager.default.createDirectory(at: fixture.localCacheURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: fixture.localCacheURL)
        try Data(contents.utf8).write(to: fixture.localCacheURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fixture.localCacheURL.path)
    }

    private func writeLocalCache(
        _ fixture: Fixture, fiveHourUsed: Double?, weeklyUsed: Double? = nil, fetchedAt: Date, resetAt: Date,
        account: String = "00000000-0000-4000-8000-000000000001", modelLimits: [(String, Double)] = []
    ) throws {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let reset = formatter.string(from: resetAt)
        var windows: [String] = []
        if let fiveHourUsed { windows.append("\"five_hour\": {\"utilization\": \(fiveHourUsed), \"resets_at\": \"\(reset)\"}") }
        if let weeklyUsed { windows.append("\"seven_day\": {\"utilization\": \(weeklyUsed), \"resets_at\": \"\(reset)\"}") }
        let limits = modelLimits.map {
            "{\"kind\": \"weekly_scoped\", \"percent\": \($0.1), \"resets_at\": \"\(reset)\", \"scope\": {\"model\": {\"display_name\": \"\($0.0)\"}}}"
        }
        windows.append("\"limits\": [" + limits.joined(separator: ", ") + "]")
        let json = """
        {"oauthAccount": {"emailAddress": "private@example.com"}, "cachedUsageUtilization": {
          "accountUuid": "\(account)", "fetchedAtMs": \(Int64(fetchedAt.timeIntervalSince1970 * 1_000)),
          "utilization": {\(windows.joined(separator: ", "))}}}
        """
        try FileManager.default.createDirectory(at: fixture.localCacheURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: fixture.localCacheURL)
        try Data(json.utf8).write(to: fixture.localCacheURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fixture.localCacheURL.path)
    }

    private struct Fixture {
        let directory: URL
        let store: ClaudeQuotaStore
        let preferences: PreferencesStore
        let defaults: UserDefaults
        let cache: ClaudeStatuslineCache
        let installer: ClaudeStatuslineInstaller
        let fetcher: ClaudeStoreTestFetcher
        let sleeper: ClaudeStoreTestSleeper
        let clock: ClaudeStoreTestClock
        let notifications: ClaudeStoreTestNotifications
        let factoryCalls: ClaudeStoreTestCounter
        let localCacheURL: URL
    }

    private func fixture(cliEnabled: Bool = true, legacyInstallation: Bool = true,
                         customConfiguration: Bool = false,
                         localReadScheduler: ClaudeLocalReadScheduler = .immediate,
                         fetcherFactory: (@Sendable (URL) -> any ClaudeQuotaFetching)? = nil) throws -> Fixture {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ClaudeStoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let suite = "Codex94.ClaudeStoreTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let preferences = PreferencesStore(defaults: defaults)
        preferences.claudeMonitoringEnabled = true
        preferences.claudeCLIUsageEnabled = cliEnabled
        let cache = ClaudeStatuslineCache(fileURL: root.appendingPathComponent("support/statusline-quota.json"))
        let environment = customConfiguration ? ["CLAUDE_CONFIG_DIR": root.appendingPathComponent("custom-profile").path] : [:]
        let installer = ClaudeStatuslineInstaller(cache: cache,
            executableURL: URL(fileURLWithPath: "/bin/echo"), supportDirectory: root.appendingPathComponent("support"),
            environment: environment, homeDirectory: root, stableInstall: true)
        if legacyInstallation { try seedLegacyInstallation(installer) }
        let fetcher = ClaudeStoreTestFetcher()
        let sleeper = ClaudeStoreTestSleeper()
        let clock = ClaudeStoreTestClock()
        let notifications = ClaudeStoreTestNotifications()
        let factoryCalls = ClaudeStoreTestCounter()
        let factory: @Sendable () -> any ClaudeQuotaFetching = {
            factoryCalls.increment()
            if let fetcherFactory { return fetcherFactory(root) }
            return fetcher
        }
        let localCacheURL = ClaudeLocalUsageCacheReader.defaultFileURL(environment: environment, homeDirectory: root)
        let store = ClaudeQuotaStore(preferences: preferences, cache: cache, installer: installer,
            localCache: ClaudeLocalUsageCacheReader(fileURL: localCacheURL),
            localReadScheduler: localReadScheduler,
            fetcherFactory: factory, notificationController: NotificationController(service: notifications),
            now: { clock.read() }, monotonicNow: { clock.elapsed() }, sleep: { try await sleeper.sleep($0) })
        addTeardownBlock { [store] in
            await MainActor.run { store.shutdown() }
            await fetcher.finishAll()
            await sleeper.finishAll()
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        return Fixture(directory: root, store: store, preferences: preferences, defaults: defaults, cache: cache,
                       installer: installer, fetcher: fetcher,
                       sleeper: sleeper, clock: clock, notifications: notifications, factoryCalls: factoryCalls,
                       localCacheURL: localCacheURL)
    }

    /// Existing source-selection tests model a previously installed default
    /// connection. Its old cache has no installation generation metadata.
    private func seedLegacyInstallation(_ installer: ClaudeStatuslineInstaller) throws {
        let preview = try installer.previewInstall()
        try installer.install(preview)
        let current = try JSONDecoder().decode(ClaudeStatuslineInstaller.Manifest.self,
                                              from: Data(contentsOf: installer.manifestURL))
        let command = String(preview.bridgeCommand.dropLast(preview.installationID.count + 3))
        let line = try JSONSerialization.data(withJSONObject: ["type": "command", "command": command], options: [.sortedKeys, .prettyPrinted])
        let legacy = ClaudeStatuslineInstaller.Manifest(version: current.version, settingsPath: current.settingsPath,
            cachePath: current.cachePath, installedCommand: command, installedStatusline: line,
            previousStatusline: current.previousStatusline, originalCommand: current.originalCommand,
            backupPath: current.backupPath)
        try ClaudeLocalFile.write(try JSONEncoder().encode(legacy), to: installer.manifestURL)
        try ClaudeLocalFile.write(try JSONSerialization.data(withJSONObject: ["statusLine": ["type": "command", "command": command]]),
                                  to: installer.settingsURL)
    }

    private func passivePayload(session: Int, used: Double, reset: Int = 2_000_010_000) -> Data {
        Data("{\"session_id\":\"00000000-0000-0000-0000-\(String(format: "%012d", session))\",\"rate_limits\":{\"five_hour\":{\"used_percentage\":\(used),\"resets_at\":\(reset)}}}".utf8)
    }

    private func writePassiveReport(_ report: ClaudeQuotaReport, cache: ClaudeStatuslineCache) throws {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(report))
        let data = try JSONSerialization.data(withJSONObject: ["version": 1, "report": object, "producers": [:]])
        try ClaudeLocalFile.write(data, to: cache.fileURL)
    }

    private func report(at date: Date, used: Double, resetAt: Date? = nil) -> ClaudeQuotaReport {
        ClaudeQuotaReport(source: .cliUsage, reportedAt: date, receivedAt: date,
            windows: [.init(kind: .fiveHour, usedPercentage: used, resetsAt: resetAt ?? date.addingTimeInterval(10_000))])
    }

    private func poll(_ fixture: Fixture) async throws {
        try await wait { await fixture.sleeper.count() > 0 }
        let before = await fixture.sleeper.count()
        await fixture.sleeper.tick()
        try await wait { await fixture.sleeper.count() > before }
    }

    private func wait(_ condition: () async -> Bool) async throws {
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Synthetic Claude state did not settle")
    }
}

private actor ClaudeStoreTestFetcher: ClaudeQuotaFetching {
    nonisolated let shutdowns = ClaudeStoreTestCounter()
    private var total = 0
    private var pending: [CheckedContinuation<ClaudeQuotaReport, Error>] = []
    func count() -> Int { total }
    nonisolated func shutdown() { shutdowns.increment() }
    func fetch() async throws -> ClaudeQuotaReport {
        total += 1
        return try await withCheckedThrowingContinuation { pending.append($0) }
    }
    func complete(_ value: Result<ClaudeQuotaReport, ClaudeQuotaIssue>) {
        guard !pending.isEmpty else { return }
        switch value {
        case let .success(report): pending.removeFirst().resume(returning: report)
        case let .failure(issue): pending.removeFirst().resume(throwing: issue)
        }
    }
    func finishAll() { let values = pending; pending.removeAll(); values.forEach { $0.resume(throwing: CancellationError()) } }
}

private final class ClaudeStoreTestCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func increment() { lock.withLock { value += 1 } }
    func read() -> Int { lock.withLock { value } }
}

private actor ClaudeStoreTestSleeper {
    private var total = 0
    private var pending: [CheckedContinuation<Void, Never>] = []
    func count() -> Int { total }
    func sleep(_ delay: TimeInterval) async throws {
        total += 1
        await withCheckedContinuation { pending.append($0) }
    }
    func tick() {
        // One synthetic timer tick releases existing waits, including canceled
        // generations. A newly rearmed timer belongs to the next tick.
        let waits = pending
        pending.removeAll()
        waits.forEach { $0.resume() }
    }
    func finishAll() { let values = pending; pending.removeAll(); values.forEach { $0.resume() } }
}

private final class ClaudeStoreTestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value = Date(timeIntervalSince1970: 2_000_000_000)
    private var uptime: TimeInterval = 0
    private var readStep: TimeInterval = 0
    func read() -> Date {
        lock.withLock { let result = value; value = value.addingTimeInterval(readStep); return result }
    }
    func setReadStep(_ value: TimeInterval) { lock.withLock { readStep = value } }
    func elapsed() -> TimeInterval { lock.withLock { uptime } }
    func advance(_ seconds: TimeInterval) {
        lock.withLock { value = value.addingTimeInterval(seconds); uptime += max(0, seconds) }
    }
    func moveWallClock(_ seconds: TimeInterval) { lock.withLock { value = value.addingTimeInterval(seconds) } }
}

@MainActor
private final class ClaudeStoreTestNotifications: QuotaNotificationServing {
    private(set) var deliveries: [String] = []
    func authorization() async -> NotificationAuthorization { .authorized }
    func requestAuthorization() async throws -> Bool { XCTFail("No real permissions in tests"); return false }
    func deliver(title: String, body: String) async throws { deliveries.append(title + " " + body) }
}

/// Separate completion controls prove that process shutdown and an async fetch
/// tail are both required. All processes here are counters, not executable CLIs.
private final class ClaudeRetirementTestPool: @unchecked Sendable {
    private let lock = NSLock()
    private var clients: [ClaudeRetirementTestFetcher] = []
    private var activeCount = 0
    private var peakCount = 0
    var count: Int { lock.withLock { clients.count } }
    var active: Int { lock.withLock { activeCount } }
    var maximumActive: Int { lock.withLock { peakCount } }
    func client(_ index: Int) -> ClaudeRetirementTestFetcher? {
        lock.withLock { clients.indices.contains(index) ? clients[index] : nil }
    }
    func make() -> ClaudeRetirementTestFetcher {
        lock.withLock {
            let value = ClaudeRetirementTestFetcher(holdShutdown: clients.isEmpty,
                began: { [weak self] in self?.begin() }, ended: { [weak self] in self?.end() })
            clients.append(value)
            return value
        }
    }
    private func begin() { lock.withLock { activeCount += 1; peakCount = max(peakCount, activeCount) } }
    private func end() { lock.withLock { activeCount -= 1 } }
    func releaseAndFinishAll() {
        let values = lock.withLock { clients }
        values.forEach { $0.allowShutdown(); $0.complete(.failure(.unavailable)) }
    }
}

private final class ClaudeRetirementTestFetcher: ClaudeQuotaFetching, @unchecked Sendable {
    let fetches = ClaudeStoreTestCounter()
    let fetchReturned = ClaudeStoreTestCounter()
    let shutdownStarted = ClaudeStoreTestCounter()
    let shutdownFinished = ClaudeStoreTestCounter()
    private let gate: DispatchSemaphore
    private let lock = NSLock()
    private let began: @Sendable () -> Void
    private let ended: @Sendable () -> Void
    private var pending: CheckedContinuation<ClaudeQuotaReport, Error>?
    private var didShutDown = false
    private var timedOut = false
    var shutdownTimedOut: Bool { lock.withLock { timedOut } }
    init(holdShutdown: Bool, began: @escaping @Sendable () -> Void, ended: @escaping @Sendable () -> Void) {
        gate = DispatchSemaphore(value: holdShutdown ? 0 : 1)
        self.began = began
        self.ended = ended
    }
    func fetch() async throws -> ClaudeQuotaReport {
        began()
        defer { fetchReturned.increment() }
        return try await withCheckedThrowingContinuation { continuation in
            lock.withLock { pending = continuation }
            fetches.increment()
        }
    }
    func complete(_ value: Result<ClaudeQuotaReport, ClaudeQuotaIssue>) {
        let continuation = lock.withLock { let value = pending; pending = nil; return value }
        guard let continuation else { return }
        switch value {
        case let .success(report): continuation.resume(returning: report)
        case let .failure(issue): continuation.resume(throwing: issue)
        }
    }
    func allowShutdown() { gate.signal() }
    func shutdown() {
        let first = lock.withLock { if didShutDown { return false }; didShutDown = true; return true }
        guard first else { return }
        shutdownStarted.increment()
        let result = gate.wait(timeout: .now() + 10)
        lock.withLock { timedOut = result == .timedOut }
        if fetches.read() > 0 { ended() }
        shutdownFinished.increment()
    }
}
