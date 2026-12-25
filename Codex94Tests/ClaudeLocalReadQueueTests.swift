import Foundation
import XCTest
@testable import Codex94

extension ClaudeLocalReadScheduler {
    /// Deterministic timing for existing state-machine tests. Use the production
    /// reader with their isolated files and run the same completion inline.
    static let immediate = Self { read, complete in
        complete(read())
        return nil
    }
}

@MainActor
final class ControlledLocalReads {
    private var completions: [@MainActor () -> Void] = []
    var count: Int { completions.count }

    var scheduler: ClaudeLocalReadScheduler {
        ClaudeLocalReadScheduler { [weak self] read, complete in
            let result = read()
            self?.completions.append { complete(result) }
            return nil
        }
    }

    func finish() {
        guard !completions.isEmpty else { return XCTFail("No pending read") }
        completions.removeFirst()()
    }
}

@MainActor
final class ClaudeLocalReadQueueTests: XCTestCase {
    func testProductionSchedulerMovesWorkOffMainAndDeliversOnMain() async {
        let queue = ClaudeLocalReadQueue(scheduler: .background)
        var result: ClaudeLocalUsageCacheReading.Outcome?
        queue.request(.passive, read: { _ in
            .init(outcome: Thread.isMainThread ? .unreadable : .absent, stamp: nil)
        }) { reading, purpose in
            MainActor.assertIsolated()
            XCTAssertEqual(purpose, .passive)
            result = reading.outcome
        }
        XCTAssertNil(result)
        await queue.settle()
        XCTAssertEqual(result, .absent)
    }

    func testSettleWaitsForTheSupersedingBackgroundRead() async {
        let queue = ClaudeLocalReadQueue(scheduler: .background)
        var delivered: [ClaudeLocalReadQueue.Purpose] = []
        func submit(_ purpose: ClaudeLocalReadQueue.Purpose, force: Bool = false) {
            queue.request(purpose, force: force, read: { forced in
                .init(outcome: forced ? .absent : .unchanged, stamp: nil)
            }) { reading, completed in
                XCTAssertEqual(reading.outcome, .absent)
                delivered.append(completed)
            }
        }
        // Both requests arrive in the same main-actor turn, before delivery.
        submit(.poll)
        submit(.refresh(.systemWake), force: true)
        XCTAssertTrue(queue.isReading)
        await queue.settle()
        XCTAssertFalse(queue.isReading)
        XCTAssertEqual(delivered, [.refresh(.systemWake)])
    }

    func testBurstRechecksOnceAndPreservesExplicitReadAndClockRevalidation() async {
        let controlled = ControlledLocalReads()
        let queue = ClaudeLocalReadQueue(scheduler: controlled.scheduler)
        var deliveries: [ClaudeLocalReadQueue.Purpose] = []
        func request(_ purpose: ClaudeLocalReadQueue.Purpose, force: Bool = false) {
            queue.request(purpose, force: force, read: { forced in
                .init(outcome: forced ? .invalid : .unchanged, stamp: nil)
            }) { value, completed in
                XCTAssertEqual(value.outcome, .invalid)
                deliveries.append(completed)
            }
        }
        request(.refresh(.launch))
        request(.clock, force: true)
        request(.once)
        for _ in 0..<100 { request(.passive) }
        request(.poll)
        XCTAssertEqual(controlled.count, 1)
        controlled.finish()
        XCTAssertTrue(deliveries.isEmpty)
        XCTAssertEqual(controlled.count, 1)
        controlled.finish()
        XCTAssertEqual(deliveries, [.once])
        XCTAssertEqual(controlled.count, 0)
    }

    func testCancelledCompletionCannotConsumeTheNextRequest() async {
        let controlled = ControlledLocalReads()
        let queue = ClaudeLocalReadQueue(scheduler: controlled.scheduler)
        var delivered = false
        queue.request(.once, read: { _ in .init(outcome: .absent, stamp: nil) }) { _, _ in
            XCTFail("The retired request must never start a CLI")
        }
        queue.cancel()
        queue.request(.passive, read: { _ in .init(outcome: .invalid, stamp: nil) }) { value, purpose in
            XCTAssertEqual(purpose, .passive)
            XCTAssertEqual(value.outcome, .invalid)
            delivered = true
        }
        controlled.finish()
        XCTAssertFalse(delivered)
        controlled.finish()
        XCTAssertTrue(delivered)
    }
}
