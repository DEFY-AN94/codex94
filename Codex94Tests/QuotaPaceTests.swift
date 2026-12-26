import XCTest
@testable import Codex94

final class QuotaPaceTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_999_999_980) // minute boundary
    private var history = QuotaPaceHistory()

    @discardableResult
    private func observe(_ seconds: TimeInterval, _ used: Double, reset: TimeInterval? = 18_000,
                         provider: QuotaProviderID = .codex, id: String = "default",
                         kind: QuotaWindowKind = .fiveHour, plan: String? = nil) throws -> QuotaTrend? {
        let window = try XCTUnwrap(QuotaWindowSnapshot(
            kind: kind, fractionalUsedPercent: used, windowMinutes: kind == .weekly ? 10_080 : 300,
            resetsAt: reset.map { base.addingTimeInterval($0) }
        ))
        let bucket = QuotaBucketSnapshot(limitID: id, limitName: nil, planType: plan, windows: [window])
        history.observe(.init(buckets: [bucket], defaultLimitID: id, fetchedAt: base.addingTimeInterval(seconds),
                              account: nil, codex: nil, provider: provider))
        return history.trends(for: bucket)[kind]
    }

    func testChangingOrLosingPlanDoesNotCountAsConsumptionInTheSameCycle() throws {
        try observe(0, 10, plan: "plus")
        XCTAssertEqual(try observe(300, 12, plan: "plus")?.samples.count, 2)
        let upgraded = try XCTUnwrap(observe(600, 15, plan: "pro"))
        XCTAssertEqual(upgraded.samples.count, 1)
        XCTAssertNil(upgraded.estimate(at: base.addingTimeInterval(600)))
        XCTAssertEqual(try observe(900, 17, plan: "pro")?.samples.count, 2)
        XCTAssertEqual(try observe(1_200, 19)?.samples.count, 1)
        XCTAssertEqual(try observe(1_500, 20, plan: "pro")?.samples.count, 1)
    }

    func testFractionalOnePointThresholdDoesNotDependOnBinaryRounding() throws {
        for (last, shouldEstimate) in [(36.4, true), (36.399_999, false)] {
            history.reset()
            try observe(0, 35.4, provider: .claude)
            try observe(300, 35.9, provider: .claude)
            let trend = try XCTUnwrap(observe(600, last, provider: .claude))
            let estimate = trend.estimate(at: base.addingTimeInterval(600))
            XCTAssertEqual(estimate != nil, shouldEstimate)
            if shouldEstimate {
                XCTAssertEqual(try XCTUnwrap(estimate).pointsPerHour, 6, accuracy: 0.000_001)
            }
        }
    }

    func testRateUsesFractionsAndExhaustionIsAnchoredToLastObservation() throws {
        try observe(0, 70)
        try observe(300, 71.25)
        let trend = try XCTUnwrap(observe(600, 72.5))
        let estimate = try XCTUnwrap(trend.estimate(at: base.addingTimeInterval(601)))
        XCTAssertEqual(estimate.pointsPerHour, 15, accuracy: 0.0001)
        XCTAssertEqual(estimate.exhaustion, base.addingTimeInterval(7_200))
        XCTAssertEqual(trend.estimate(at: base.addingTimeInterval(1_100)), estimate)
        XCTAssertNil(trend.estimate(at: base.addingTimeInterval(1_200)), "The last report is ten minutes old")
        XCTAssertNil(trend.estimate(at: base.addingTimeInterval(599)))
    }

    func testResetWinsAtAnExactTieAndExpiredForecastIsNeverShown() throws {
        try observe(0, 70, reset: 900)
        try observe(300, 80, reset: 900)
        let trend = try XCTUnwrap(observe(600, 90, reset: 900))
        let estimate = try XCTUnwrap(trend.estimate(at: base.addingTimeInterval(600)))
        XCTAssertNil(estimate.exhaustion)
        XCTAssertFalse(trend.isVisible(at: base.addingTimeInterval(900)))
        try observe(0, 70)
        try observe(300, 80)
        let atRisk = try XCTUnwrap(observe(600, 90))
        XCTAssertNotNil(atRisk.estimate(at: base.addingTimeInterval(899)))
        XCTAssertNil(atRisk.estimate(at: base.addingTimeInterval(900)), "Never report a past estimate as ground truth")
    }

    func testInsufficientEvidenceFlatDataSingleBurstNoiseAndExhaustion() throws {
        try observe(0, 10)
        let early = try XCTUnwrap(observe(300, 13))
        XCTAssertTrue(early.isVisible(at: base.addingTimeInterval(300)))
        XCTAssertNil(early.estimate(at: base.addingTimeInterval(300)))
        let short = try XCTUnwrap(observe(599, 16))
        XCTAssertNil(short.estimate(at: base.addingTimeInterval(599)))
        for values in [[10.0, 10, 10], [10, 60, 60], [10, 10.1, 10.3], [10, 80, 100]] {
            history.reset()
            try observe(0, values[0])
            try observe(300, values[1])
            let value = try XCTUnwrap(observe(600, values[2]))
            XCTAssertNil(value.estimate(at: base.addingTimeInterval(600)))
        }
    }

    func testReplaysRefillsClockRollbackCycleAndScopeChanges() throws {
        try observe(0, 10)
        try observe(300, 20)
        XCTAssertEqual(try observe(300, 20)?.samples.count, 2)
        XCTAssertEqual(try observe(300, 21)?.samples.count, 1)
        XCTAssertEqual(try observe(400, 12)?.samples.count, 1)
        XCTAssertEqual(try observe(380, 14)?.samples.count, 1)
        XCTAssertEqual(try observe(600, 17, reset: 25_000)?.samples.count, 1)
        XCTAssertEqual(try observe(900, 19, reset: 25_000, provider: .claude)?.samples.count, 1)
        XCTAssertEqual(try observe(1_200, 25, reset: 25_000, provider: .claude, id: "second")?.samples.count, 1)
        XCTAssertEqual(try observe(1_500, 30, reset: 25_000, provider: .claude, id: "second", kind: .weekly)?.samples.count, 1)
        XCTAssertNil(try observe(1_800, 40, reset: nil))
        XCTAssertNil(try observe(1_800, 40, reset: 1_800))
        try observe(1_900, 45)
        XCTAssertEqual(try observe(4_001, 50)?.samples.count, 1)
    }

    func testRapidReadsStayBoundedAndUnrelatedBucketsDoNotSurvive() throws {
        for i in 0..<1_000 { try observe(Double(i * 5), Double(i) * 0.01) }
        let trend = try XCTUnwrap(observe(5_000, 10))
        XCTAssertLessThanOrEqual(trend.samples.count, 61)
        XCTAssertLessThanOrEqual(trend.span, 3_600)
        XCTAssertGreaterThan(trend.span, 3_500)
        XCTAssertEqual(try observe(5_100, 11, id: "other")?.samples.count, 1)
        XCTAssertEqual(try observe(5_400, 12)?.samples.count, 1)
    }

    func testClaudeTracksOnlySharedWindowsAndCodexBoundsIndependentBuckets() throws {
        let reset = base.addingTimeInterval(20_000)
        let buckets = (0...32).map { index in
            QuotaBucketSnapshot(limitID: "id-\(index)", limitName: nil, planType: nil, windows: [
                QuotaWindowSnapshot(kind: .weekly, usedPercent: index, windowMinutes: 10_080, resetsAt: reset)
            ])
        }
        func snapshot(_ provider: QuotaProviderID) -> QuotaSnapshot {
            .init(buckets: buckets, defaultLimitID: "id-0", fetchedAt: base,
                  account: nil, codex: nil, provider: provider)
        }
        history.observe(snapshot(.codex))
        XCTAssertEqual(history.trends(for: buckets[0])[.weekly]?.samples.last?.remaining, 100)
        XCTAssertEqual(history.trends(for: buckets[31])[.weekly]?.samples.last?.remaining, 69)
        XCTAssertTrue(history.trends(for: buckets[32]).isEmpty)
        history.observe(snapshot(.claude))
        XCTAssertEqual(history.trends(for: buckets[0])[.weekly]?.samples.count, 1)
        XCTAssertTrue(history.trends(for: buckets[1]).isEmpty)
    }

    func testInvalidCodexNumbersDoNotProduceAClampedTrend() {
        for percent in [Int.min, -1, 101, Int.max] {
            let window = QuotaWindowSnapshot(kind: .weekly, usedPercent: percent, windowMinutes: 10_080,
                                             resetsAt: base.addingTimeInterval(5_000))
            let bucket = QuotaBucketSnapshot(limitID: "one", limitName: nil, planType: nil, windows: [window])
            history.observe(.init(buckets: [bucket], defaultLimitID: "one", fetchedAt: base, account: nil, codex: nil))
            XCTAssertTrue(history.trends(for: bucket).isEmpty)
        }
    }
}
