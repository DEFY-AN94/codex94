import Foundation

/// The cache file can be 16 MiB. Pass only the validated reading back to
/// the main actor. Neither UI state nor a CLI client crosses this boundary.
struct ClaudeLocalReadScheduler: Sendable {
    typealias Read = @Sendable () -> ClaudeLocalUsageCacheReading
    typealias Completion = @MainActor @Sendable (ClaudeLocalUsageCacheReading) -> Void
    let submit: @MainActor @Sendable (@escaping Read, @escaping Completion) -> Task<Void, Never>?

    static var background: Self {
        let worker = ClaudeLocalReadWorker()
        return Self { read, complete in
            Task(priority: .utility) {
                guard let value = await worker.perform(read), !Task.isCancelled else { return }
                complete(value)
            }
        }
    }
}

/// A synchronous file read already in progress cannot be interrupted. Serialize
/// even across stop/start so rapidly toggling the service cannot decode several
/// large files concurrently. Cancelled work waiting for the actor skips I/O.
private actor ClaudeLocalReadWorker {
    func perform(_ read: ClaudeLocalReadScheduler.Read) -> ClaudeLocalUsageCacheReading? {
        guard !Task.isCancelled else { return nil }
        return read()
    }
}

/// Bounded backpressure for launch, manual actions and periodic polling. A burst
/// can replace at most one pending request. Only the latest file observation
/// may publish or authorize CLI work. Stopping invalidates late completions.
@MainActor
final class ClaudeLocalReadQueue {
    enum Purpose: Equatable {
        case clock, passive, poll, refresh(RefreshTrigger), once

        func combining(_ next: Self) -> Self {
            switch (self, next) {
            case (.once, _), (_, .once): .once
            case (_, .refresh): next
            case (.refresh, _): self
            case (.poll, _), (_, .poll): .poll
            case (.passive, _), (_, .passive): .passive
            default: .clock
            }
        }
    }

    private let scheduler: ClaudeLocalReadScheduler
    private var active: (id: UUID, purpose: Purpose)?
    private var pending: Purpose?
    private var recheck = false
    private var task: Task<Void, Never>?
    var isReading: Bool { active != nil }

    init(scheduler: ClaudeLocalReadScheduler) {
        self.scheduler = scheduler
    }

    deinit { task?.cancel() }

    func cancel() {
        task?.cancel()
        task = nil
        active = nil
        pending = nil
        recheck = false
    }

    /// A CLI completion must not overtake a pending local account change.
    func settle() async {
        while let task, !Task.isCancelled { await task.value }
    }

    /// A CLI preference change revokes the previous intent, including a
    /// one-shot click. Keep the file inspection and any forced clock check.
    func replaceIntent(with purpose: Purpose) {
        guard active != nil else { return }
        pending = purpose
    }

    func request(
        _ purpose: Purpose, force: Bool = false,
        read: @escaping @Sendable (Bool) -> ClaudeLocalUsageCacheReading,
        onSuperseded: @escaping @MainActor (ClaudeLocalUsageCacheReading) -> Void = { _ in },
        deliver: @escaping @MainActor (ClaudeLocalUsageCacheReading, Purpose) -> Void
    ) {
        if let active {
            pending = (pending ?? active.purpose).combining(purpose)
            recheck = recheck || force
            return
        }
        let ticket = UUID()
        active = (ticket, purpose)
        task = scheduler.submit({ read(force) }) { [weak self] reading in
            guard let self, active?.id == ticket else { return }
            if pending != nil {
                // A newer request supersedes the data, but cannot undo a
                // logout or account change already observed in this file.
                onSuperseded(reading)
                guard active?.id == ticket else { return }
            }
            active = nil
            task = nil
            if let next = pending {
                // Do not reuse a captured stamp after losing its context.
                let forceNext = force || recheck || reading.outcome != .unchanged
                pending = nil
                recheck = false
                request(next, force: forceNext, read: read, onSuperseded: onSuperseded, deliver: deliver)
            } else {
                deliver(reading, purpose)
            }
        }
    }
}
