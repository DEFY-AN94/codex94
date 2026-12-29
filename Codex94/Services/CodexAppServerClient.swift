import Darwin
import Foundation
import OSLog

protocol QuotaFetching: Sendable {
    func fetch(executable: LocatedCodex, identityMode: IdentityMode) async throws -> QuotaSnapshot
    func shutdown()
    func cancelCurrentRequest()
}

extension QuotaFetching {
    func shutdown() {}
    func cancelCurrentRequest() {}
}

struct AppServerTimeouts: Sendable {
    var initialize: TimeInterval = 8
    // Token usage keeps its own request and transaction limits.
    var request: TimeInterval = 5
    var total: TimeInterval = 15
    var quotaRequest: TimeInterval = 10
    var quotaTotal: TimeInterval = 20
    var optionalAccount: TimeInterval = 2
    var terminationGrace: TimeInterval = 1
    var maximumLineBytes: Int = 1_048_576
}

final class CodexAppServerClient: QuotaFetching, TokenUsageFetching, @unchecked Sendable {
    private let runtimeDirectory: URL
    private let timeouts: AppServerTimeouts
    private let environment: [String: String]
    private let clientVersion: String
    private let workerQueue: DispatchQueue
    // Internal queue acknowledgement permits deterministic cancellation tests;
    // production leaves it nil and always uses the owned serial queue.
    private let requestEnqueued: (@Sendable () -> Void)?
    private let processLifecycle = ManagedSubprocessLifecycle()
    private let logger = Logger(subsystem: "com.defyan94.codex94", category: "rpc")

    init(
        runtimeDirectory: URL? = nil,
        timeouts: AppServerTimeouts = AppServerTimeouts(),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        clientVersion: String = AppMetadata.current.version,
        workerQueue: DispatchQueue? = nil,
        requestEnqueued: (@Sendable () -> Void)? = nil
    ) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.runtimeDirectory = runtimeDirectory
            ?? base.appendingPathComponent("Codex94/Runtime", isDirectory: true)
        self.timeouts = timeouts
        self.environment = environment
        self.clientVersion = clientVersion
        self.workerQueue = workerQueue ?? DispatchQueue(label: "com.defyan94.codex94.app-server")
        self.requestEnqueued = requestEnqueued
    }

    func fetch(executable: LocatedCodex, identityMode: IdentityMode) async throws -> QuotaSnapshot {
        try Task.checkCancellation()
        let ticket = processLifecycle.captureLaunchTicket()
        return try await withCheckedThrowingContinuation { continuation in
            workerQueue.async { [self] in
                do {
                    continuation.resume(returning: try fetchSynchronously(
                        executable: executable,
                        identityMode: identityMode,
                        ticket: ticket
                    ))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            requestEnqueued?()
        }
    }

    func fetchUsage(executable: LocatedCodex) async throws -> TokenUsageSnapshot {
        try Task.checkCancellation()
        let ticket = processLifecycle.captureLaunchTicket()
        return try await withCheckedThrowingContinuation { continuation in
            workerQueue.async { [self] in
                do {
                    continuation.resume(returning: try fetchUsageSynchronously(executable: executable, ticket: ticket))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            requestEnqueued?()
        }
    }

    func shutdown() {
        processLifecycle.shutdown(gracePeriod: timeouts.terminationGrace)
    }

    func cancelCurrentRequest() {
        processLifecycle.cancelActive(gracePeriod: timeouts.terminationGrace)
    }

    private func checkNotShutDown() throws {
        if processLifecycle.hasShutDown { throw ConnectionIssue.serverExited }
    }

    private func withInitializedServer<Result>(
        executable: LocatedCodex,
        ticket: ManagedSubprocessLifecycle.LaunchTicket,
        totalTimeout: TimeInterval,
        operation: (FileHandle, JSONLineChannel, Date) throws -> Result
    ) throws -> Result {
        try FileManager.default.createDirectory(
            at: runtimeDirectory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: runtimeDirectory.path
        )

        let input = Pipe()
        let output = Pipe()

        let startedAt = Date()
        let totalDeadline = startedAt.addingTimeInterval(totalTimeout)
        logger.info("stage=start source=\(executable.source.rawValue, privacy: .public)")

        let process: ManagedSubprocess
        do {
            process = try processLifecycle.launch(ticket: ticket) {
                try ManagedSubprocess.launch(
                    executableURL: executable.executableURL,
                    arguments: ["-s", "read-only", "-a", "never", "app-server", "--stdio"],
                    currentDirectoryURL: runtimeDirectory,
                    environment: CodexExecutableLocator.sanitizedEnvironment(from: environment),
                    standardInput: input,
                    standardOutput: output
                )
            }
        } catch ManagedSubprocessLifecycleError.shutDown {
            throw ConnectionIssue.serverExited
        } catch ManagedSubprocessLifecycleError.cancelled {
            throw CancellationError()
        } catch {
            logger.error("stage=launch result=failed")
            throw ConnectionIssue.processLaunchFailed
        }

        let channel = JSONLineChannel(
            descriptor: output.fileHandleForReading.fileDescriptor,
            maximumLineBytes: timeouts.maximumLineBytes
        )

        defer {
            try? input.fileHandleForWriting.close()
            processLifecycle.stopIfActive(
                process,
                gracePeriod: timeouts.terminationGrace
            )
            let milliseconds = Int(Date().timeIntervalSince(startedAt) * 1_000)
            logger.info(
                "stage=finish duration_ms=\(milliseconds, privacy: .public) bytes=\(channel.bytesRead, privacy: .public)"
            )
        }

        try measuredStage(.initialize) {
            let initializeID = 1
            try write([
                "id": initializeID,
                "method": "initialize",
                "params": [
                    "clientInfo": [
                        "name": "codex94",
                        "title": "Codex94",
                        "version": clientVersion
                    ],
                    "capabilities": [
                        "experimentalApi": true
                    ]
                ]
            ], to: input.fileHandleForWriting)

            _ = try response(
                id: initializeID,
                channel: channel,
                deadline: requestDeadline(seconds: timeouts.initialize, totalDeadline: totalDeadline),
                timeoutIssue: totalDeadline.timeIntervalSinceNow <= timeouts.initialize
                    ? .totalTimedOut
                    : .initializationTimedOut
            )
        }

        try write(["method": "initialized"], to: input.fileHandleForWriting)

        return try operation(input.fileHandleForWriting, channel, totalDeadline)
    }

    private func fetchSynchronously(
        executable: LocatedCodex,
        identityMode: IdentityMode,
        ticket: ManagedSubprocessLifecycle.LaunchTicket
    ) throws -> QuotaSnapshot {
        try withInitializedServer(
            executable: executable, ticket: ticket, totalTimeout: timeouts.quotaTotal
        ) { input, channel, totalDeadline in
            // Validate quota before spending any time on optional account metadata.
            let (limitsResult, quota) = try measuredStage(.rateLimits) {
                try write([
                    "id": 2,
                    "method": "account/rateLimits/read"
                ], to: input)
                let result = try response(
                    id: 2,
                    channel: channel,
                    deadline: requestDeadline(seconds: timeouts.quotaRequest, totalDeadline: totalDeadline),
                    timeoutIssue: .requestTimedOut
                )
                let quotaFetchedAt = Date()
                let snapshot = try RateLimitsParser.parse(
                    limitsResult: result,
                    accountResult: nil,
                    executable: executable,
                    fetchedAt: quotaFetchedAt
                )
                return (result, snapshot)
            }
            try checkNotShutDown()
            guard identityMode == .quotaAndAccount else { return quota }

            var accountResult: [String: Any]?
            var accountReadIssue: ConnectionIssue?
            do {
                accountResult = try measuredStage(.account) {
                    try write([
                        "id": 3,
                        "method": "account/read",
                        "params": ["refreshToken": false]
                    ], to: input)
                    let result = try response(
                        id: 3,
                        channel: channel,
                        deadline: requestDeadline(
                            seconds: timeouts.optionalAccount,
                            totalDeadline: totalDeadline
                        ),
                        timeoutIssue: .requestTimedOut
                    )
                    if result["requiresOpenaiAuth"] as? Bool == true,
                       result["account"] is NSNull {
                        throw ConnectionIssue.notLoggedIn
                    }
                    return result
                }
            } catch let issue as ConnectionIssue {
                // Explicit authentication failures still invalidate the fetch. A failed
                // optional read never attaches an account from an earlier snapshot.
                if issue == .notLoggedIn { throw issue }
                accountReadIssue = issue
            }
            try checkNotShutDown()

            return try RateLimitsParser.parse(
                limitsResult: limitsResult,
                accountResult: accountResult,
                executable: executable,
                fetchedAt: quota.fetchedAt,
                accountReadIssue: accountReadIssue
            )
        }
    }

    private func fetchUsageSynchronously(
        executable: LocatedCodex,
        ticket: ManagedSubprocessLifecycle.LaunchTicket
    ) throws -> TokenUsageSnapshot {
        try withInitializedServer(
            executable: executable, ticket: ticket, totalTimeout: timeouts.total
        ) { input, channel, totalDeadline in
            try measuredStage(.usage) {
                try write(["id": 2, "method": "account/usage/read"], to: input)
                let result = try response(
                    id: 2,
                    channel: channel,
                    deadline: requestDeadline(seconds: timeouts.request, totalDeadline: totalDeadline),
                    timeoutIssue: .requestTimedOut,
                    tokenUsageRequest: true
                )
                return try TokenUsageParser.parse(result: result, fetchedAt: Date())
            }
        }
    }

    private enum Stage: String {
        case initialize, rateLimits, account, usage
    }

    private func measuredStage<Result>(
        _ stage: Stage,
        operation: () throws -> Result
    ) rethrows -> Result {
        let startedAt = ProcessInfo.processInfo.systemUptime
        var outcome = "success"
        defer {
            let milliseconds = Int((ProcessInfo.processInfo.systemUptime - startedAt) * 1_000)
            if outcome == "success" {
                logger.info(
                    "stage=\(stage.rawValue, privacy: .public) duration_ms=\(milliseconds, privacy: .public) outcome=\(outcome, privacy: .public)"
                )
            } else {
                logger.error(
                    "stage=\(stage.rawValue, privacy: .public) duration_ms=\(milliseconds, privacy: .public) outcome=\(outcome, privacy: .public)"
                )
            }
        }
        do {
            return try operation()
        } catch {
            // Only fixed error categories reach logs, never the server's message or payload.
            switch error {
            case let issue as ConnectionIssue: outcome = issue.rawValue
            case let issue as TokenUsageIssue:
                switch issue {
                case .unsupported: outcome = "unsupported"
                case .notLoggedIn: outcome = "notLoggedIn"
                case .unavailable: outcome = "unavailable"
                case .invalidData: outcome = "invalidData"
                }
            default: outcome = "unknown"
            }
            throw error
        }
    }

    private func write(_ object: [String: Any], to handle: FileHandle) throws {
        do {
            var data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
            data.append(0x0A)
            try handle.write(contentsOf: data)
        } catch {
            throw ConnectionIssue.serverExited
        }
    }

    private func response(
        id: Int,
        channel: JSONLineChannel,
        deadline: Date,
        timeoutIssue: ConnectionIssue,
        tokenUsageRequest: Bool = false
    ) throws -> [String: Any] {
        while true {
            let object = try channel.readObject(deadline: deadline, timeoutIssue: timeoutIssue)
            guard let dictionary = object as? [String: Any] else {
                throw ConnectionIssue.malformedResponse
            }

            guard let responseID = AppServerInteger.value(dictionary["id"]) else {
                continue
            }
            guard responseID == id else {
                continue
            }
            if let error = dictionary["error"] as? [String: Any] {
                if tokenUsageRequest, AppServerInteger.value(error["code"]) == -32601 {
                    throw TokenUsageIssue.unsupported
                }
                let message = (error["message"] as? String)?.lowercased() ?? ""
                if message.contains("not logged in")
                    || message.contains("authentication required")
                    || message.contains("login required") {
                    if tokenUsageRequest { throw TokenUsageIssue.notLoggedIn }
                    throw ConnectionIssue.notLoggedIn
                }
                throw ConnectionIssue.serverError
            }
            guard dictionary.keys.contains("result") else {
                throw ConnectionIssue.missingResult
            }
            guard let result = dictionary["result"] as? [String: Any] else {
                throw ConnectionIssue.missingResult
            }
            return result
        }
    }

    private func requestDeadline(seconds: TimeInterval, totalDeadline: Date) -> Date {
        min(Date().addingTimeInterval(seconds), totalDeadline)
    }
}

/// Envelope ids, error codes and quota fields keep the wire shapes existing
/// replays rely on: JSON numbers, fractions truncated toward zero and decimal
/// strings. StrictJSONInteger refuses all but the first, so it cannot be used.
/// A JSON Boolean is never 0/1, and a number Int cannot hold is absent rather
/// than wrapped into a plausible id, percentage, duration or date.
private enum AppServerInteger {
    static func value(_ value: Any?) -> Int? {
        if let string = value as? String { return Int(string) }
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        // A Double of 2^63 converts "exactly" to Int.max although Int cannot hold
        // it; only a number that prints as Int.max really is that integer.
        if let exact = Int(exactly: number),
           exact != .max || number.stringValue == String(Int.max) { return exact }
        // Only a real fraction is truncated. From 2^53 a Double has none, so
        // whatever the exact conversion refused does not fit; NaN fails too.
        let double = number.doubleValue
        guard double.magnitude < 0x1p53 else { return nil }
        return Int(double.rounded(.towardZero))
    }
}

private final class JSONLineChannel {
    let descriptor: Int32
    let maximumLineBytes: Int
    private var buffer = Data()
    private(set) var bytesRead = 0

    init(descriptor: Int32, maximumLineBytes: Int) {
        self.descriptor = descriptor
        self.maximumLineBytes = maximumLineBytes
    }

    func readObject(deadline: Date, timeoutIssue: ConnectionIssue) throws -> Any {
        let line = try readLine(deadline: deadline, timeoutIssue: timeoutIssue)
        do {
            return try JSONSerialization.jsonObject(with: line)
        } catch {
            throw ConnectionIssue.malformedResponse
        }
    }

    private func readLine(deadline: Date, timeoutIssue: ConnectionIssue) throws -> Data {
        while true {
            if let newlineIndex = buffer.firstIndex(of: 0x0A) {
                var line = buffer.prefix(upTo: newlineIndex)
                buffer.removeSubrange(...newlineIndex)
                if line.last == 0x0D { line = line.dropLast() }
                guard !line.isEmpty else { continue }
                return Data(line)
            }

            guard buffer.count <= maximumLineBytes else {
                throw ConnectionIssue.responseTooLarge
            }

            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else { throw timeoutIssue }

            var pollDescriptor = pollfd(fd: descriptor, events: Int16(POLLIN | POLLHUP), revents: 0)
            let timeoutMilliseconds = Int32(min(Double(Int32.max), ceil(remaining * 1_000)))
            let pollResult = Darwin.poll(&pollDescriptor, 1, timeoutMilliseconds)

            if pollResult == 0 { throw timeoutIssue }
            if pollResult < 0 {
                if errno == EINTR { continue }
                throw ConnectionIssue.serverExited
            }

            var bytes = [UInt8](repeating: 0, count: 8_192)
            let count = Darwin.read(descriptor, &bytes, bytes.count)
            if count == 0 { throw ConnectionIssue.serverExited }
            if count < 0 {
                if errno == EINTR { continue }
                throw ConnectionIssue.serverExited
            }

            buffer.append(contentsOf: bytes.prefix(Int(count)))
            bytesRead += Int(count)
            guard buffer.count <= maximumLineBytes else {
                throw ConnectionIssue.responseTooLarge
            }
        }
    }
}

enum RateLimitsParser {
    static func parse(
        limitsResult: [String: Any],
        accountResult: [String: Any]?,
        executable: LocatedCodex,
        fetchedAt: Date,
        accountReadIssue: ConnectionIssue? = nil
    ) throws -> QuotaSnapshot {
        let account = parseAccount(accountResult)
        let legacyLimits = limitsResult["rateLimits"] as? [String: Any]
        let legacyLimitID = legacyLimits.map {
            opaqueIdentifier($0["limitId"]) ?? "codex"
        }

        var bucketsByID: [String: QuotaBucketSnapshot] = [:]
        var unsupportedMinutes = legacyLimits.flatMap(unsupportedWindow)
        if let limitsByID = limitsResult["rateLimitsByLimitId"] as? [String: Any] {
            for mapKey in limitsByID.keys.sorted() {
                guard let rawLimits = limitsByID[mapKey] as? [String: Any] else { continue }
                guard !mapKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    continue
                }
                bucketsByID[mapKey] = bucket(from: rawLimits, limitID: mapKey)
                if unsupportedMinutes == nil { unsupportedMinutes = unsupportedWindow(in: rawLimits) }
            }
        }

        if let legacyLimits, let legacyLimitID {
            let fallback = bucket(from: legacyLimits, limitID: legacyLimitID)
            if let preferred = bucketsByID[legacyLimitID] {
                bucketsByID[legacyLimitID] = merge(preferred: preferred, fallback: fallback)
            } else {
                bucketsByID[legacyLimitID] = fallback
            }
        }

        let defaultLimitID: String
        if let legacyLimitID {
            defaultLimitID = legacyLimitID
        } else if bucketsByID["codex"] != nil {
            defaultLimitID = "codex"
        } else if let firstID = bucketsByID.keys.sorted().first {
            defaultLimitID = firstID
        } else {
            throw ConnectionIssue.quotaUnavailable
        }

        bucketsByID = bucketsByID.filter {
            $0.key == defaultLimitID || !$0.value.windows.isEmpty
        }
        let buckets = bucketsByID.values
            .map { bucket in
                QuotaBucketSnapshot(
                    limitID: bucket.limitID,
                    limitName: bucket.limitName,
                    planType: bucket.planType ?? account?.planType,
                    windows: bucket.windows
                )
            }
            .sorted {
                let lhsIsDefault = $0.limitID == defaultLimitID
                let rhsIsDefault = $1.limitID == defaultLimitID
                if lhsIsDefault != rhsIsDefault { return lhsIsDefault }
                return $0.limitID < $1.limitID
            }

        let snapshot = QuotaSnapshot(
            buckets: buckets,
            defaultLimitID: defaultLimitID,
            fetchedAt: fetchedAt,
            account: account,
            codex: executable,
            resetCreditsAvailableCount: resetCreditsAvailableCount(in: limitsResult),
            accountReadIssue: accountReadIssue,
            unsupportedWindowMinutes: unsupportedMinutes
        )
        guard snapshot.displayableBuckets.contains(where: { !$0.windows.isEmpty }) else {
            throw unsupportedMinutes == nil ? ConnectionIssue.quotaUnavailable : .unsupportedQuotaWindow
        }
        return snapshot
    }

    private static func resetCreditsAvailableCount(in result: [String: Any]) -> Int? {
        guard let credits = result["rateLimitResetCredits"] as? [String: Any] else { return nil }
        // The server's total is authoritative; detail entries may be truncated.
        return StrictJSONInteger.nonnegative(credits["availableCount"])
    }

    /// A malformed field isn't evidence of a new window. Keep at most one
    /// example duration even when several Codex buckets use new formats.
    private static func unsupportedWindow(in limits: [String: Any]) -> Int? {
        for case let window as [String: Any] in [limits["primary"], limits["secondary"]] {
            guard let minutes = StrictJSONInteger.nonnegative(window["windowDurationMins"]),
                  minutes > 0, kind(for: minutes) == nil,
                  StrictJSONPercentage.value(window["usedPercent"]) != nil else { continue }
            return minutes
        }
        return nil
    }

    static func classifiedWindows(in limits: [String: Any]) -> [QuotaWindowSnapshot] {
        let candidates = [limits["primary"], limits["secondary"]]
        var windowsByKind: [QuotaWindowKind: QuotaWindowSnapshot] = [:]

        for case let rawWindow as [String: Any] in candidates {
            // Non-positive durations classify as no window. An integer percentage
            // outside 0...100 stays preserved for the clamping projection.
            guard let windowMinutes = AppServerInteger.value(rawWindow["windowDurationMins"]),
                  let kind = kind(for: windowMinutes),
                  let usedPercent = AppServerInteger.value(rawWindow["usedPercent"]) else {
                continue
            }

            // The Claude readers' timestamp range; outside it the reset is absent.
            let resetsAt = AppServerInteger.value(rawWindow["resetsAt"]).flatMap {
                (0...253_402_300_799).contains($0) ? Date(timeIntervalSince1970: TimeInterval($0)) : nil
            }
            let candidate = QuotaWindowSnapshot(
                kind: kind,
                usedPercent: usedPercent,
                windowMinutes: windowMinutes,
                resetsAt: resetsAt
            )
            if let existing = windowsByKind[kind],
               existing.usedPercent >= candidate.usedPercent {
                continue
            }
            windowsByKind[kind] = candidate
        }
        return windowsByKind.values.sorted { $0.kind.sortOrder < $1.kind.sortOrder }
    }

    static func kind(for windowMinutes: Int) -> QuotaWindowKind? {
        switch windowMinutes {
        case 240...360: .fiveHour
        case 9_000...11_000: .weekly
        default: nil
        }
    }

    private static func parseAccount(_ result: [String: Any]?) -> AccountSummary? {
        guard let result,
              let account = result["account"] as? [String: Any],
              let type = account["type"] as? String else {
            return nil
        }
        return AccountSummary(
            type: type,
            email: account["email"] as? String,
            planType: account["planType"] as? String
        )
    }

    private static func bucket(
        from rawLimits: [String: Any],
        limitID: String
    ) -> QuotaBucketSnapshot {
        QuotaBucketSnapshot(
            limitID: limitID,
            limitName: nonEmptyString(rawLimits["limitName"]),
            planType: nonEmptyString(rawLimits["planType"]),
            windows: classifiedWindows(in: rawLimits)
        )
    }

    private static func merge(
        preferred: QuotaBucketSnapshot,
        fallback: QuotaBucketSnapshot
    ) -> QuotaBucketSnapshot {
        var windowsByKind = Dictionary(uniqueKeysWithValues: fallback.windows.map { ($0.kind, $0) })
        for window in preferred.windows {
            windowsByKind[window.kind] = window
        }
        return QuotaBucketSnapshot(
            limitID: preferred.limitID,
            limitName: preferred.normalizedLimitName ?? fallback.normalizedLimitName,
            planType: preferred.planType ?? fallback.planType,
            windows: windowsByKind.values.sorted { $0.kind.sortOrder < $1.kind.sortOrder }
        )
    }

    private static func nonEmptyString(_ value: Any?) -> String? {
        guard let string = value as? String else { return nil }
        let normalized = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? nil : normalized
    }

    private static func opaqueIdentifier(_ value: Any?) -> String? {
        guard let string = value as? String,
              !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return string
    }
}
