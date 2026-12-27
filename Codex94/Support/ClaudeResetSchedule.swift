import Foundation

/// One CLI stream's reset deadlines. A read attempt and a newer observation of
/// the corresponding window are separate reasons to retire a deadline.
struct ClaudeResetSchedule: Sendable {
    private var resetContext: ResetContext?
    private var resetTargets: [ResetTarget] = []
    private var resetAttemptedAt: Date?
    private var resetSatisfiedThrough: [QuotaWindowKind: Date] = [:]

    private struct ResetContext: Equatable, Sendable {
        let source: ClaudeQuotaSource
        let producerID: String?
    }

    private struct ResetTarget: Equatable, Sendable {
        let kind: QuotaWindowKind
        let resetAt: Date
        var dueAt: Date { resetAt.addingTimeInterval(RefreshPolicy.quotaResetDelay) }

        func isCovered(by report: ClaudeQuotaReport, at date: Date) -> Bool {
            report.reportedAt >= resetAt && report.windows.contains { window in
                window.kind == kind && window.resetsAt.map { $0 > resetAt && $0 > date } == true
            }
        }
    }

    private func pendingResetTargets() -> [ResetTarget] {
        resetTargets.filter { target in
            (resetAttemptedAt.map { target.dueAt > $0 } ?? true)
                && (resetSatisfiedThrough[target.kind].map { target.resetAt > $0 } ?? true)
        }
    }

    private func dueResetTargets(at date: Date) -> [ResetTarget] {
        pendingResetTargets().filter { $0.dueAt <= date }
    }

    var nextRefreshAt: Date? { pendingResetTargets().map(\.dueAt).min() }

    mutating func update(from value: ClaudeQuotaReport, requestStartedAt: Date? = nil) {
        let context = ResetContext(source: value.source, producerID: value.producerID)
        if resetContext != context {
            resetContext = context
            resetAttemptedAt = nil
            resetSatisfiedThrough.removeAll()
        }
        resetTargets = value.windows.compactMap { window in
            guard let reset = window.resetsAt, reset.timeIntervalSince1970.isFinite,
                  reset.addingTimeInterval(RefreshPolicy.quotaResetDelay).timeIntervalSince1970.isFinite else { return nil }
            return ResetTarget(kind: window.kind, resetAt: reset)
        }.sorted { $0.dueAt < $1.dueAt }
        if let requestStartedAt { recordAttempt(through: requestStartedAt) }
    }

    mutating func recordAttempt(through requestStartedAt: Date) {
        guard resetContext != nil else { return }
        // This is an attempt watermark, not proof of a new quota observation.
        // A read begun before a target cannot consume it merely by finishing late.
        resetAttemptedAt = max(resetAttemptedAt ?? requestStartedAt, requestStartedAt)
    }

    mutating func satisfy(with value: ClaudeQuotaReport?, at date: Date) {
        guard let value else { return }
        for target in dueResetTargets(at: date) where target.isCovered(by: value, at: date) {
            resetSatisfiedThrough[target.kind] = max(resetSatisfiedThrough[target.kind] ?? target.resetAt, target.resetAt)
        }
    }

    func coversDueTargets(with report: ClaudeQuotaReport, at date: Date) -> Bool {
        dueResetTargets(at: date).allSatisfy { $0.isCovered(by: report, at: date) }
    }
}
