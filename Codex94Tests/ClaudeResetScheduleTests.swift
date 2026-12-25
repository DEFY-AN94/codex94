import XCTest
@testable import Codex94

final class ClaudeResetScheduleTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 2_000_000_000)

    func testEarlyAttemptAndWeeklyObservationDoNotConsumeFiveHourDeadline() {
        var schedule = ClaudeResetSchedule()
        let reset = base.addingTimeInterval(20)
        let due = reset.addingTimeInterval(RefreshPolicy.quotaResetDelay)
        schedule.update(from: report(.fiveHour, at: base, reset: reset),
                        requestStartedAt: due.addingTimeInterval(-0.01))
        let nextReset = due.addingTimeInterval(5_000)
        let weekly = report(.weekly, at: due, reset: nextReset)
        XCTAssertTrue(schedule.coversDueTargets(with: weekly, at: due.addingTimeInterval(-0.01)))
        XCTAssertFalse(schedule.coversDueTargets(with: weekly, at: due))
        schedule.satisfy(with: weekly, at: due)
        XCTAssertEqual(schedule.nextRefreshAt, due)
        let lateReceipt = report(.fiveHour, at: reset.addingTimeInterval(-1), reset: nextReset)
        XCTAssertFalse(schedule.coversDueTargets(with: lateReceipt, at: due))
        let fresh = report(.fiveHour, at: reset, reset: nextReset)
        XCTAssertTrue(schedule.coversDueTargets(with: fresh, at: due))
        schedule.satisfy(with: fresh, at: due)
        XCTAssertNil(schedule.nextRefreshAt)
    }

    func testAttemptSurvivesClockRollbackButNotProducerChange() {
        var schedule = ClaudeResetSchedule()
        let value = report(.weekly, at: base, reset: base)
        let due = base.addingTimeInterval(RefreshPolicy.quotaResetDelay)
        schedule.update(from: value)
        schedule.recordAttempt(through: due)
        schedule.recordAttempt(through: base)
        schedule.update(from: value)
        XCTAssertNil(schedule.nextRefreshAt)
        schedule.update(from: report(.weekly, at: base, reset: base, producer: "other"))
        XCTAssertEqual(schedule.nextRefreshAt, due)
        schedule.update(from: report(.weekly, at: base, reset: .init(timeIntervalSince1970: .infinity)))
        XCTAssertNil(schedule.nextRefreshAt)
    }

    private func report(_ kind: QuotaWindowKind, at date: Date, reset: Date, producer: String? = nil) -> ClaudeQuotaReport {
        ClaudeQuotaReport(source: .cliUsage, reportedAt: date, receivedAt: date,
                          windows: [.init(kind: kind, usedPercentage: 40, resetsAt: reset)], producerID: producer)
    }
}
