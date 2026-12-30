import Foundation

/// A bounded, run-local series of observations for a single quota cycle.
/// No account, credentials, raw reports or model names are copied into the samples.
struct QuotaTrend: Equatable, Sendable {
    private static let maximumSampleAge: TimeInterval = 10 * 60
    private static let resetTolerance: TimeInterval = 1

    struct Sample: Equatable, Sendable, Identifiable {
        let date: Date
        let remaining: Double
        var id: Date { date }
    }

    struct Estimate: Equatable, Sendable {
        let pointsPerHour: Double
        /// Nil when the current pace would reach the reset with quota left.
        let exhaustion: Date?
    }

    enum Assessment: Equatable, Sendable {
        case collecting(count: Int, minutes: Int)
        case noDecline, oneDecline, smallDecline, empty
        case stale, waitingForResetReport, waitingForUpdate, clockMismatch
        case ready(Estimate)

        var estimate: Estimate? {
            guard case let .ready(value) = self else { return nil }
            return value
        }
    }

    // Compare with the first reset of the series so successive one-second
    // shifts cannot accumulate. Expiry and forecasts use the latest report.
    private var resetAnchor: Date
    private(set) var reset: Date
    let windowMinutes: Int?
    private(set) var samples: [Sample] = []

    init(reset: Date, windowMinutes: Int?) {
        resetAnchor = reset
        self.reset = reset
        self.windowMinutes = windowMinutes
    }

    var span: TimeInterval {
        guard let first = samples.first, let last = samples.last else { return 0 }
        return last.date.timeIntervalSince(first.date)
    }

    fileprivate mutating func append(_ sample: Sample, reset newReset: Date) {
        let sameCycle = sample.date < min(resetAnchor, reset)
            && abs(newReset.timeIntervalSince(resetAnchor)) <= Self.resetTolerance
        reset = newReset
        if let previous = samples.last {
            if sameCycle && previous == sample { return }
            // A correction, refill, clock rollback or long gap starts a new baseline.
            let gap = sample.date.timeIntervalSince(previous.date)
            if !sameCycle || gap <= 0 || gap > 35 * 60 || sample.remaining > previous.remaining {
                resetAnchor = newReset
                samples.removeAll()
            } else if floor(sample.date.timeIntervalSince1970 / 60) == floor(previous.date.timeIntervalSince1970 / 60) {
                // Repeated manual refreshes cannot overweight a busy minute.
                samples.removeLast()
            }
        }
        samples.removeAll { sample.date.timeIntervalSince($0.date) > 3_600 }
        samples.append(sample)
    }

    func isVisible(at now: Date) -> Bool {
        guard let last = samples.last, span >= 60, now < reset else { return false }
        let age = now.timeIntervalSince(last.date)
        return age >= 0 && age < Self.maximumSampleAge
    }

    func estimate(at now: Date) -> Estimate? {
        assessment(at: now).estimate
    }

    /// The explanation and the number must always come from the same decision.
    /// Project from the report's timestamp, never from the time the UI was opened.
    func assessment(at now: Date) -> Assessment {
        guard now < reset else { return .waitingForResetReport }
        guard let first = samples.first, let last = samples.last else { return .waitingForUpdate }
        let age = now.timeIntervalSince(last.date)
        guard age >= 0 else { return .clockMismatch }
        guard age < Self.maximumSampleAge else { return .stale }
        guard last.remaining > 0 else { return .empty }
        guard samples.count >= 3, span >= 600 else {
            return .collecting(count: samples.count, minutes: Int(span / 60))
        }
        let drops = zip(samples, samples.dropFirst()).count { $0.remaining > $1.remaining }
        guard drops >= 2 else { return drops == 0 ? .noDecline : .oneDecline }
        let consumed = first.remaining - last.remaining
        // Subtracting fractional readings from 100 can put an exact
        // one-point change (35.4 to 36.4) just below the threshold.
        guard consumed >= 1 - 100.0.ulp else { return .smallDecline }
        let exhaustion = last.date.addingTimeInterval(last.remaining * span / consumed)
        guard exhaustion > now else { return .waitingForUpdate }
        return .ready(Estimate(pointsPerHour: consumed * 3_600 / span,
                               exhaustion: exhaustion < reset ? exhaustion : nil))
    }
}

struct QuotaPaceHistory: Sendable {
    private struct BucketKey: Hashable {
        let limitID: String
        let planType: String?

        init(_ bucket: QuotaBucketSnapshot) {
            limitID = bucket.limitID
            planType = bucket.planType
        }
    }

    private var provider: QuotaProviderID?
    private var buckets: [BucketKey: [QuotaWindowKind: QuotaTrend]] = [:]

    mutating func reset() {
        buckets.removeAll()
        provider = nil
    }

    /// Call only for accepted live observations. Dropping a bucket or a window
    /// also drops its history. Bound work independently of provider payload size.
    mutating func observe(_ snapshot: QuotaSnapshot) {
        let date = snapshot.fetchedAt
        guard date.timeIntervalSince1970.isFinite else { reset(); return }
        if provider != snapshot.provider { reset() }
        provider = snapshot.provider
        var next: [BucketKey: [QuotaWindowKind: QuotaTrend]] = [:]
        for bucket in snapshot.buckets.prefix(32) {
            // Claude's model-specific rows have no trend display. Retain only
            // the shared windows instead of keeping unused model histories.
            if snapshot.provider == .claude, bucket.limitID != snapshot.defaultLimitID { continue }
            // A plan change may change the quota denominator even when the
            // service reuses the same bucket ID and reset date.
            let key = BucketKey(bucket)
            var windows: [QuotaWindowKind: QuotaTrend] = [:]
            for window in bucket.windows {
                guard let reset = window.resetsAt, reset.timeIntervalSince1970.isFinite, reset > date,
                      (0...100).contains(window.usedPercent) else { continue }
                var trend = QuotaTrend(reset: reset, windowMinutes: window.windowMinutes)
                if let previous = buckets[key]?[window.kind], previous.windowMinutes == window.windowMinutes {
                    trend = previous
                }
                trend.append(.init(date: date, remaining: window.preciseRemainingPercent), reset: reset)
                windows[window.kind] = trend
            }
            if !windows.isEmpty { next[key] = windows }
        }
        buckets = next
    }

    func trends(for bucket: QuotaBucketSnapshot?) -> [QuotaWindowKind: QuotaTrend] {
        guard let bucket, let trends = buckets[BucketKey(bucket)] else { return [:] }
        return trends.filter { kind, trend in
            guard let window = bucket.window(kind) else { return false }
            // Only the last observed window may display this series.
            return window.resetsAt == trend.reset && window.windowMinutes == trend.windowMinutes
                && trend.samples.last?.remaining == window.preciseRemainingPercent
        }
    }
}
