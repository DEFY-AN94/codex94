import Combine
import Foundation
import OSLog

/// Owns the three Claude sources as separate slots: Claude Code's local usage
/// cache (primary), the statusline bridge (backup) and the optional CLI reader
/// (last option). Exactly one report is projected at a time.
@MainActor
final class ClaudeQuotaStore: ObservableObject {
    @Published private(set) var snapshot: QuotaSnapshot?
    @Published private(set) var historicalReport: ClaudeQuotaHistoryPresentation?
    @Published private(set) var connectionState: ConnectionState = .idle
    @Published private(set) var isRefreshing = false
    @Published private(set) var isRetiringCLI = false
    @Published private(set) var lastIssue: ClaudeQuotaIssue?
    @Published private(set) var source: ClaudeQuotaSource?
    @Published private(set) var reportedAt: Date?
    @Published private(set) var isCheckingLocalReports = false
    private(set) var lastLocalCheckAt: Date?
    private(set) var lastManualLocalCheckAt: Date?
    private(set) var lastQuotaChangeAt: Date?
    private var accountChangeCutoff: Date?
    var awaitingAccountReport: Bool { isEnabled && accountChangeCutoff != nil && report == nil }
    @Published private(set) var isEnabled = false
    @Published private(set) var nextAutomaticRefreshAt: Date?
    @Published private(set) var automaticReadState: ClaudeAutomaticReadPolicy.State = .disabled
    var automaticReadBlockedIssue: ClaudeQuotaIssue? { automaticReadPolicy.suspendedIssue }
    @Published private(set) var passiveReportNeedsConfirmation = false
    @Published private(set) var pendingPassiveReportedAt: Date?
    @Published private(set) var pendingPassiveConfirmationID: UUID?
    @Published private(set) var bridgeHealth: ClaudeBridgeHealthState = .unavailable
    @Published private(set) var statuslineSetupState: ClaudeStatuslineSetupState = .notInstalled
    @Published private(set) var localCacheState: ClaudeLocalUsageCacheState = .absent
    @Published private(set) var lastCLIReadIssue: ClaudeQuotaIssue?
    @Published private(set) var lastCLIReadAt: Date?
    @Published private(set) var lastCLIDiagnostic: ClaudeCLIReadDiagnosticRecord?
    var isStatuslineInstalled: Bool { statuslineSetupState == .installed }
    var isCLIUsageEnabled: Bool { preferences.claudeCLIUsageEnabled }
    @Published private var preparingOneShot = false
    var canReadOnceWithCLI: Bool {
        isEnabled && !stopped && requestTask == nil && !isRetiringCLI && !preparingOneShot
    }
    let notificationController: NotificationController

    private let preferences: PreferencesStore
    private let cache: ClaudeStatuslineCache
    private let installer: ClaudeStatuslineInstaller
    private let localCacheReader: ClaudeLocalUsageCacheReader
    private let localReads: ClaudeLocalReadQueue
    private let fetcherFactory: @Sendable () -> any ClaudeQuotaFetching
    private var fetcher: (any ClaudeQuotaFetching)?
    /// The current fetcher exists only for one explicit read and retires afterwards.
    private var oneShotFetcher = false
    private let sleep: @Sendable (TimeInterval) async throws -> Void
    private let now: @Sendable () -> Date
    private let monotonicNow: @Sendable () -> TimeInterval
    private var automaticReadPolicy = ClaudeAutomaticReadPolicy()
    private var deferredAutomaticRefreshAt: Date?
    private let maximumReportAge: TimeInterval
    private let localCacheMaximumAge: TimeInterval
    private var localReport: ClaudeQuotaReport?
    private var localAccountID: UUID?
    /// Retained in memory across monitoring toggles solely to distinguish a real
    /// account change from a stop/start when preserving CLI rate gates.
    private var automaticReadAccountID: UUID?
    private var localStamp: ClaudeLocalUsageCacheStamp?
    private var localTimeRecheckAt: Date?
    private var hasInspectedLocalCache = false
    private var passiveRequiresReconfirmation = false
    private var localIdentityInterrupted = false
    private var passiveReport: ClaudeQuotaReport?
    private var passiveInstallationID: String?
    private var passiveWasExplicitlyConfirmed = false
    private var passiveIssue: ClaudeQuotaIssue?
    private var cliReport: ClaudeQuotaReport?
    private var report: ClaudeQuotaReport?
    private var lastNotifiedReport: ClaudeQuotaReport?
    private var pendingPassiveReport: ClaudeQuotaReport?
    private var pendingPassiveInstallationID: String?
    private var policy = QuotaNotificationPolicy()
    private var paceHistory = QuotaPaceHistory()

    var quotaTrends: [QuotaWindowKind: QuotaTrend] {
        guard isEnabled, connectionState == .connected else { return [:] }
        return paceHistory.trends(for: snapshot?.defaultBucket)
    }
    private var requestTask: Task<Void, Never>?
    private var retirementTask: Task<Void, Never>?
    private var pendingAutomaticCLITrigger: RefreshTrigger?
    private var pollingTask: Task<Void, Never>?
    private var generation = 0
    private var latestCLIReadID: UUID?
    private var pendingCLIDiagnostic: ClaudeCLIUsageDiagnostic?
    private var latestCLICompletedAt: Date?
    private var stopped = false
    private var activeReadIssue: ClaudeQuotaIssue?
    private var nextBackgroundRefreshAt: Date?
    private var resetSchedule = ClaudeResetSchedule()
    private let cleanup = DispatchQueue(label: "com.defyan94.codex94.claude-cleanup", qos: .utility)
    private let logger = Logger(subsystem: "com.defyan94.codex94", category: "claude-state")

    init(
        preferences: PreferencesStore,
        cache: ClaudeStatuslineCache = ClaudeStatuslineCache(),
        installer: ClaudeStatuslineInstaller? = nil,
        localCache: ClaudeLocalUsageCacheReader? = nil,
        localReadScheduler: ClaudeLocalReadScheduler = .background,
        fetcherFactory: @escaping @Sendable () -> any ClaudeQuotaFetching = { ClaudeCLIUsageClient() },
        notificationController: NotificationController = NotificationController(),
        maximumReportAge: TimeInterval = 600,
        localCacheMaximumAge: TimeInterval = ClaudeQuotaFreshnessPolicy.localCacheMaximumAge,
        now: @escaping @Sendable () -> Date = { Date() },
        monotonicNow: @escaping @Sendable () -> TimeInterval = { ClaudeAutomaticReadPolicy.monotonicTime() },
        sleep: (@Sendable (TimeInterval) async throws -> Void)? = nil
    ) {
        self.preferences = preferences
        self.cache = cache
        self.installer = installer ?? ClaudeStatuslineInstaller(cache: cache)
        self.localCacheReader = localCache ?? ClaudeLocalUsageCacheReader()
        self.localReads = ClaudeLocalReadQueue(scheduler: localReadScheduler)
        self.fetcherFactory = fetcherFactory
        self.notificationController = notificationController
        self.maximumReportAge = maximumReportAge
        self.localCacheMaximumAge = localCacheMaximumAge
        self.now = now
        self.monotonicNow = monotonicNow
        self.sleep = sleep ?? Self.sleepForPolling
    }

    deinit {
        requestTask?.cancel()
        retirementTask?.cancel()
        pollingTask?.cancel()
        fetcher?.shutdown()
        cleanup.sync {}
    }

    func start() {
        guard !stopped, !isEnabled, preferences.claudeMonitoringEnabled else { return }
        isEnabled = true
        logger.info("monitor=started")
        notificationController.configure(enabled: preferences.claudeNotifications.isEnabled)
        // Recheck local identity before projecting any source retained across
        // a stop/start. The asynchronous read will also refresh bridge health.
        assign(\.statuslineSetupState, installer.setupState)
        if let cliReport, isCLIUsageEnabled { resetSchedule.update(from: cliReport) }
        armPolling()
        refresh(trigger: .launch)
    }

    /// Disable is reversible. Retired clients cannot complete into the next generation.
    func stop() {
        guard !stopped else { return }
        localReads.cancel()
        lastLocalCheckAt = nil
        assign(\.isCheckingLocalReports, false)
        assign(\.preparingOneShot, false)
        retireCLIRequest()
        pollingTask?.cancel()
        pollingTask = nil
        isEnabled = false
        hasInspectedLocalCache = false
        clearVisibleReport()
        logger.info("monitor=stopped")
        nextBackgroundRefreshAt = nil
        resetSchedule = ClaudeResetSchedule()
        clearPendingPassiveReport()
        nextAutomaticRefreshAt = nil
        deferredAutomaticRefreshAt = nil
        automaticReadState = .disabled
        bridgeHealth = .unavailable
        resetNotificationBaseline(enabled: false)
        // The cache is read only while monitoring is on; a disabled monitor must
        // not publish a state that was never re-examined.
        localStamp = nil
        localTimeRecheckAt = nil
        localReport = nil
        if localAccountID != nil || localIdentityInterrupted {
            localIdentityInterrupted = true
            passiveRequiresReconfirmation = true
            passiveReport = nil
            cliReport = nil
            passiveIssue = nil
            activeReadIssue = nil
            assign(\.lastCLIReadIssue, nil)
            assign(\.lastCLIReadAt, nil)
        }
        localAccountID = nil
        assign(\.localCacheState, .absent)
    }

    func shutdown() {
        guard !stopped else { return }
        stop()
        stopped = true
        cleanup.sync {}
        notificationController.shutdown()
    }

    /// Every trigger first rereads passive state. Automatic intent is evaluated
    /// against the accepted report and shared monotonic CLI gates.
    func refresh(trigger: RefreshTrigger = .manual) {
        guard isEnabled, !stopped else { return }
        if trigger == .manual { assign(\.isCheckingLocalReports, true) }
        inspectLocalCache(for: .refresh(trigger))
    }

    /// Switching in Claude Code does not necessarily rewrite either passive
    /// report immediately. Ignore pre-switch data, even on a later poll or
    /// stop/start. This action is local only, regardless of the CLI setting.
    func restartAfterAccountChange() {
        guard isEnabled, !stopped else { return }
        // An accepted source may be a few seconds ahead of the local clock.
        // Rereading that same record must not count as a post-switch sample.
        accountChangeCutoff = [now(), accountChangeCutoff, localReport?.reportedAt, passiveReport?.reportedAt,
                               pendingPassiveReport?.reportedAt, cliReport?.reportedAt].compactMap { $0 }.max()
        localReads.cancel()
        assign(\.preparingOneShot, false)
        hasInspectedLocalCache = false
        localStamp = nil
        localTimeRecheckAt = nil
        lastLocalCheckAt = nil
        passiveWasExplicitlyConfirmed = false
        passiveInstallationID = nil
        invalidateLocalIdentity()
        assign(\.localCacheState, .absent)
        rereadPassiveSources()
    }

    private func followsAccountChange(_ value: ClaudeQuotaReport) -> Bool {
        accountChangeCutoff.map { value.reportedAt > $0 } ?? true
    }

    private func considerAutomaticRead(trigger: RefreshTrigger) {
        guard preferences.claudeCLIUsageEnabled else {
            updateNextAutomaticRefresh()
            return
        }
        guard requestTask == nil, !isRetiringCLI else {
            if isRetiringCLI { pendingAutomaticCLITrigger = trigger }
            updateNextAutomaticRefresh()
            return
        }
        let date = now()
        if canDeferAutomaticRead(at: date) {
            resetSchedule.satisfy(with: report, at: date)
            deferredAutomaticRefreshAt = nil
            if nextBackgroundRefreshAt == nil || nextBackgroundRefreshAt! <= date {
                nextBackgroundRefreshAt = date.addingTimeInterval(preferences.claudeRefreshInterval.seconds)
            }
            updateNextAutomaticRefresh()
            return
        }
        if automaticReadPolicy.waitingState(at: monotonicNow()) != nil {
            // Keep one pending intent; the effective deadline includes the
            // gate, so the 15-second poll cannot turn this into a retry loop.
            deferredAutomaticRefreshAt = date
            updateNextAutomaticRefresh()
            return
        }
        let currentFetcher = fetcher ?? fetcherFactory()
        fetcher = currentFetcher
        startCLIRead(using: currentFetcher, trigger: trigger, oneShot: false)
    }

    private func canDeferAutomaticRead(at date: Date) -> Bool {
        guard let report,
              !passiveReportNeedsConfirmation || report.source != .statusline,
              ClaudeQuotaFreshnessPolicy.canDeferAutomaticRead(
                report, at: date, baseline: maximumReportAge,
                refreshInterval: preferences.claudeRefreshInterval.seconds,
                localCache: localCacheMaximumAge
              ) else { return false }
        return resetSchedule.coversDueTargets(with: report, at: date)
    }

    /// A user-requested local reread never starts or queues a CLI read, including
    /// when automatic CLI reads are enabled. Actual identity invalidation keeps
    /// its existing cleanup and schedule-reconciliation responsibilities.
    func rereadPassiveSources() {
        guard isEnabled, !stopped else { return }
        assign(\.isCheckingLocalReports, true)
        inspectLocalCache(for: .passive)
    }

    /// Reads only existing state. In particular this must not call projectReport,
    /// which owns notification observations as well as the selected report.
    func sourceHealth(at date: Date) -> ClaudeSourceHealthPresentation {
        .project(
            isEnabled: isEnabled, acceptedReport: report, at: date,
            baseline: maximumReportAge, refreshInterval: preferences.claudeRefreshInterval.seconds,
            localCacheMaximumAge: localCacheMaximumAge,
            localCacheState: localCacheState, statuslineSetupState: statuslineSetupState,
            needsSourceConfirmation: passiveReportNeedsConfirmation,
            pendingReportedAt: pendingPassiveReportedAt,
            isRefreshing: isRefreshing, isRetiringCLI: isRetiringCLI,
            isCLIUsageEnabled: isCLIUsageEnabled, canReadOnceWithCLI: canReadOnceWithCLI,
            lastReadIssue: lastCLIReadIssue, lastReadAt: lastCLIReadAt,
            lastDiagnostic: lastCLIDiagnostic, bridgeHealth: bridgeHealth,
            automaticReadState: automaticReadState, nextAutomaticCheckAt: nextAutomaticRefreshAt,
            lastLocalCheckAt: lastLocalCheckAt, lastQuotaChangeAt: lastQuotaChangeAt,
            checkingLocalReports: isCheckingLocalReports, awaitingAccountReport: awaitingAccountReport
        )
    }

    /// One explicit CLI read, independent of the automatic option. While the
    /// option is off, the client exists only for this read and retires afterwards.
    func readOnceWithCLI() {
        guard canReadOnceWithCLI else { return }
        preparingOneShot = true
        inspectLocalCache(for: .once)
    }

    private func startOneShotIfAvailable() {
        preparingOneShot = false
        // Local identity inspection may have retired the previous idle client.
        guard canReadOnceWithCLI else {
            projectReport(at: now())
            return
        }
        let client: any ClaudeQuotaFetching
        if let fetcher {
            client = fetcher
        } else {
            client = fetcherFactory()
            fetcher = client
            oneShotFetcher = true
        }
        startCLIRead(using: client, trigger: .manual, oneShot: true)
    }

    private func startCLIRead(using currentFetcher: any ClaudeQuotaFetching, trigger: RefreshTrigger, oneShot: Bool) {
        let expectedGeneration = generation
        let readID = UUID()
        latestCLIReadID = readID
        pendingCLIDiagnostic = nil
        latestCLICompletedAt = nil
        let startedAt = ProcessInfo.processInfo.systemUptime
        let requestStartedAt = now()
        logger.info("refresh=started trigger=\(trigger.rawValue, privacy: .public) once=\(oneShot, privacy: .public)")
        isRefreshing = true
        lastCLIReadIssue = nil
        automaticReadPolicy.started(at: monotonicNow())
        deferredAutomaticRefreshAt = nil
        if preferences.claudeCLIUsageEnabled {
            nextBackgroundRefreshAt = requestStartedAt.addingTimeInterval(preferences.claudeRefreshInterval.seconds)
        }
        resetSchedule.recordAttempt(through: requestStartedAt)
        projectReport(at: requestStartedAt)
        updateNextAutomaticRefresh()
        requestTask = Task { [weak self] in
            guard !Task.isCancelled, self?.generation == expectedGeneration, self?.isEnabled == true else { return }
            do {
                let value = try await currentFetcher.fetch(diagnosticObserver: { [weak self] diagnostic in
                    Task { @MainActor [weak self] in
                        self?.receiveCLIDiagnostic(diagnostic, readID: readID, expectedGeneration: expectedGeneration)
                    }
                })
                await self?.localReads.settle()
                guard let self, !Task.isCancelled, generation == expectedGeneration, isEnabled, !stopped else { return }
                acceptCLI(value, requestStartedAt: requestStartedAt, oneShot: oneShot)
                logRefresh(trigger: trigger, startedAt: startedAt, issue: lastCLIReadIssue)
            } catch {
                await self?.localReads.settle()
                guard let self, !Task.isCancelled, generation == expectedGeneration, isEnabled, !stopped else { return }
                let issue = (error as? ClaudeQuotaIssue) ?? .unavailable
                // A one-time read reports its failure beside its button only.
                if !oneShot { activeReadIssue = issue }
                lastCLIReadIssue = issue
                if issue == .loginRequired {
                    paceHistory.reset()
                    // A rejected login invalidates the CLI's own data and schedule;
                    // passive reports keep their own, separately labelled, state.
                    cliReport = nil
                    resetSchedule = ClaudeResetSchedule()
                    resetNotificationBaseline()
                }
                projectReport(at: now())
                logRefresh(trigger: trigger, startedAt: startedAt, issue: issue)
            }
            guard let self, generation == expectedGeneration, !stopped else { return }
            let completedAt = now()
            automaticReadPolicy.completed(issue: lastCLIReadIssue, at: monotonicNow())
            if preferences.claudeCLIUsageEnabled {
                // Explicit reads share the background cadence and failure gate,
                // but their errors remain local to the one-time action.
                nextBackgroundRefreshAt = completedAt.addingTimeInterval(preferences.claudeRefreshInterval.seconds)
            }
            lastCLIReadAt = completedAt
            latestCLICompletedAt = completedAt
            publishCLIDiagnostic()
            isRefreshing = false
            let finishedRequest = requestTask
            requestTask = nil
            if oneShotFetcher, !preferences.claudeCLIUsageEnabled {
                let retired = fetcher
                fetcher = nil
                oneShotFetcher = false
                beginCLIRetirement(fetcher: retired, request: finishedRequest)
            }
            updateNextAutomaticRefresh()
        }
    }

    func popoverWillOpen(now: Date = Date()) {
        guard report.map({ now.timeIntervalSince($0.reportedAt) >= 60 }) ?? true else { return }
        refresh(trigger: .popover)
    }

    func handleSystemWake(now: Date = Date()) {
        guard isEnabled else { return }
        ageVisibleReport(at: now)
        armPolling()
        inspectLocalCache(for: .refresh(.systemWake), forceTimeRecheck: true)
    }

    func handleSystemClockChange(now: Date = Date()) {
        guard isEnabled else { return }
        paceHistory.reset()
        ageVisibleReport(at: now)
        nextBackgroundRefreshAt = preferences.claudeCLIUsageEnabled
            ? now.addingTimeInterval(preferences.claudeRefreshInterval.seconds) : nil
        // A wall-clock rollback must not make an already attempted target new.
        inspectLocalCache(for: .clock, forceTimeRecheck: true)
    }

    func setRefreshInterval(_ interval: RefreshInterval) {
        preferences.claudeRefreshInterval = interval
        if isEnabled { armPolling() }
    }

    /// Turning the option off retires the client and drops its data; the two
    /// passive sources are untouched either way.
    func setCLIUsageEnabled(_ enabled: Bool) {
        guard preferences.claudeCLIUsageEnabled != enabled else { return }
        preferences.claudeCLIUsageEnabled = enabled
        guard !stopped else { return }
        assign(\.preparingOneShot, false)
        retireCLIRequest()
        activeReadIssue = nil
        lastCLIReadIssue = nil
        nextBackgroundRefreshAt = nil
        deferredAutomaticRefreshAt = nil
        resetSchedule = ClaudeResetSchedule()
        cliReport = nil
        // The source option is not an account boundary. Keep the notification
        // watermark and cycle deduplication when falling back to an older report.
        guard isEnabled else { updateNextAutomaticRefresh(); return }
        armPolling()
        projectReport(at: now())
        if localReads.isReading {
            localReads.replaceIntent(with: enabled ? .refresh(.preferenceChange) : .passive)
        } else if enabled {
            refresh(trigger: .preferenceChange)
        }
    }

    private func retireCLIRequest() {
        generation += 1
        clearCLIDiagnosticContext()
        pendingAutomaticCLITrigger = nil
        let retiredRequest = requestTask
        retiredRequest?.cancel()
        requestTask = nil
        isRefreshing = false
        let retired = fetcher
        fetcher = nil
        oneShotFetcher = false
        beginCLIRetirement(fetcher: retired, request: retiredRequest)
    }

    private func clearCLIDiagnosticContext() {
        latestCLIReadID = nil
        pendingCLIDiagnostic = nil
        latestCLICompletedAt = nil
        assign(\.lastCLIDiagnostic, nil)
    }

    private func receiveCLIDiagnostic(_ diagnostic: ClaudeCLIUsageDiagnostic,
                                      readID: UUID, expectedGeneration: Int) {
        guard isEnabled, !stopped, generation == expectedGeneration,
              latestCLIReadID == readID, pendingCLIDiagnostic == nil else { return }
        pendingCLIDiagnostic = diagnostic
        if latestCLICompletedAt != nil { publishCLIDiagnostic() }
    }

    private func publishCLIDiagnostic() {
        guard let completedAt = latestCLICompletedAt else { return }
        // A new completion without its diagnostic must not borrow the previous
        // read's event. A late callback can still fill this exact read's record.
        assign(\.lastCLIDiagnostic, pendingCLIDiagnostic.map {
            ClaudeCLIReadDiagnosticRecord(diagnostic: $0, completedAt: completedAt)
        })
    }

    private func beginCLIRetirement(fetcher retired: (any ClaudeQuotaFetching)?, request retiredRequest: Task<Void, Never>?) {
        // No new client is created while this gate is held, so repeated toggles
        // have nothing else to retire and cannot replace the existing barrier.
        guard retired != nil || retiredRequest != nil else { return }
        precondition(retirementTask == nil)
        assign(\.isRetiringCLI, true)
        // Enqueue synchronously, before returning to the actor. shutdown() can
        // therefore drain the queue even if the async waiter has not started.
        let shutdownFinished = AsyncStream<Void> { continuation in
            cleanup.async {
                retired?.shutdown()
                continuation.finish()
            }
        }
        retirementTask = Task { [weak self] in
            for await _ in shutdownFinished {}
            // shutdown can finish before a queued fetch unwinds its continuation.
            // Releasing the slot requires both operations to have completed.
            await retiredRequest?.value
            guard let self else { return }
            retirementTask = nil
            assign(\.isRetiringCLI, false)
            let trigger = pendingAutomaticCLITrigger
            pendingAutomaticCLITrigger = nil
            guard !Task.isCancelled, isEnabled, !stopped, preferences.claudeCLIUsageEnabled else { return }
            updateNextAutomaticRefresh()
            if let trigger { refresh(trigger: trigger) }
        }
    }

    func adoptPendingPassiveReport(expectedConfirmationID: UUID) {
        guard isEnabled, !stopped,
              let confirmationID = pendingPassiveConfirmationID,
              confirmationID == expectedConfirmationID,
              let pending = pendingPassiveReport else { return }
        let installationID = pendingPassiveInstallationID
        guard installer.reportEligibility(installationID: installationID) != .blocked else {
            clearPendingPassiveReport()
            projectReport(at: now())
            return
        }
        // Adopt the frozen report shown by the confirmation UI, never a newer
        // cache value that may have arrived while the dialog was open.
        clearPendingPassiveReport()
        let date = now()
        guard pending.reportedAt <= date.addingTimeInterval(5), pending.receivedAt >= pending.reportedAt else {
            passiveIssue = .invalidData
            projectReport(at: date)
            return
        }
        guard pending.snapshot(at: date) != nil else {
            if passiveReport == nil { passiveIssue = .staleData }
            projectReport(at: date)
            return
        }
        preferences.setClaudePassiveProducerID(ClaudeStatuslineParser.identifiableProducerID(pending.producerID))
        clearCLIDiagnosticContext()
        passiveRequiresReconfirmation = false
        passiveReport = nil
        resetNotificationBaseline()
        acceptPassive(pending, installationID: installationID, explicitlyConfirmed: true)
        projectReport(at: date)
    }

    private func clearPendingPassiveReport() {
        pendingPassiveReport = nil
        pendingPassiveInstallationID = nil
        assign(\.pendingPassiveConfirmationID, nil)
        assign(\.pendingPassiveReportedAt, nil)
        assign(\.passiveReportNeedsConfirmation, false)
    }

    private func requireConfirmation(for value: ClaudeQuotaReport, installationID: String?) {
        guard pendingPassiveReport == nil else { return }
        pendingPassiveReport = value
        pendingPassiveInstallationID = installationID
        pendingPassiveReportedAt = value.reportedAt
        pendingPassiveConfirmationID = UUID()
        passiveReportNeedsConfirmation = true
        resetNotificationBaseline()
    }

    func setNotificationPreferences(_ value: NotificationPreferences) {
        let old = preferences.claudeNotifications
        preferences.claudeNotifications = value.validated
        resetNotificationBaseline(enabled: isEnabled && value.isEnabled,
                                  requestPermission: isEnabled && value.isEnabled && !old.isEnabled)
    }

    func requestNotificationPermission() {
        guard isEnabled, preferences.claudeNotifications.isEnabled else { return }
        notificationController.configure(enabled: true, requestPermission: true)
    }

    func refreshNotificationAuthorization() { notificationController.refreshAuthorization() }

    func refreshSetupState() {
        assign(\.statuslineSetupState, installer.setupState)
        refreshBridgeHealth()
        if isEnabled { projectReport(at: now()) }
    }

    /// False outside a stable App location. Only new installations depend on
    /// it; an existing connection stays removable from any location, and
    /// forgetting a conflicting record keeps its own same-path requirement.
    var canInstallStatusline: Bool { installer.isStableInstall }

    func previewStatuslineInstall() throws -> ClaudeStatuslineInstallPreview {
        defer { refreshSetupState() }
        return try installer.previewInstall()
    }

    func installStatusline(_ preview: ClaudeStatuslineInstallPreview) throws {
        defer { refreshSetupState() }
        try installer.install(preview)
    }

    func removeStatusline() throws {
        defer { refreshSetupState() }
        try installer.remove()
    }

    func forgetConflictingStatuslineInstallation() throws {
        defer { refreshSetupState() }
        try installer.forgetConflictingInstallation()
    }

    private func armPolling() {
        pollingTask?.cancel()
        let expectedGeneration = generation
        nextBackgroundRefreshAt = preferences.claudeCLIUsageEnabled
            ? now().addingTimeInterval(preferences.claudeRefreshInterval.seconds) : nil
        updateNextAutomaticRefresh()
        pollingTask = Task { [weak self, sleep] in
            while !Task.isCancelled {
                do { try await sleep(15) } catch { return }
                guard !Task.isCancelled else { return }
                guard self?.poll(generation: expectedGeneration) == true else { return }
                await self?.localReads.settle()
            }
        }
    }

    private func poll(generation expectedGeneration: Int) -> Bool {
        guard isEnabled, !stopped, expectedGeneration == generation else { return false }
        ageVisibleReport(at: now())
        inspectLocalCache(for: .poll)
        return expectedGeneration == generation
    }

    // MARK: Primary source: Claude Code's local usage cache

    private func inspectLocalCache(for purpose: ClaudeLocalReadQueue.Purpose, forceTimeRecheck: Bool = false) {
        let stamp = localStamp
        let deadline = localTimeRecheckAt
        localReads.request(purpose, force: forceTimeRecheck, read: { [localCacheReader, now] force in
            let date = now()
            let recheck = force || (deadline.map { date >= $0 } ?? false)
            return localCacheReader.read(now: date, unchangedSince: recheck ? nil : stamp)
        }, onSuperseded: { [weak self] reading in
            self?.observeSupersededIdentity(reading)
        }) { [weak self] reading, purpose in
            guard let self, isEnabled, !stopped else { return }
            let previousGeneration = generation
            let date = now()
            applyLocalCache(reading, at: date)
            hasInspectedLocalCache = true
            if purpose != .clock { loadBridgeReport() }
            lastLocalCheckAt = date
            if isCheckingLocalReports { lastManualLocalCheckAt = date }
            assign(\.isCheckingLocalReports, false)
            if purpose == .once {
                startOneShotIfAvailable()
                return
            }
            projectReport(at: date)
            switch purpose {
            case .refresh(let trigger):
                considerAutomaticRead(trigger: trigger)
            case .poll:
                updateNextAutomaticRefresh()
                // An identity transition rearms its own poll.
                guard previousGeneration == generation, let due = nextAutomaticRefreshAt, due <= date else { return }
                considerAutomaticRead(trigger: resetSchedule.nextRefreshAt == due ? .quotaReset : .background)
            case .clock, .passive, .once:
                updateNextAutomaticRefresh()
            }
        }
    }

    // Losing a known account also ends continuity for any backup or CLI
    // result accepted before the next account is observed.
    private func requiresIdentityReset(for accountID: UUID) -> Bool {
        localIdentityInterrupted || localAccountID.map { $0 != accountID } == true
    }

    /// Discard superseded percentages, but keep evidence of an identity
    /// boundary even if the next read races an incomplete file rewrite.
    private func observeSupersededIdentity(_ reading: ClaudeLocalUsageCacheReading) {
        guard isEnabled, !stopped else { return }
        switch reading.outcome {
        case .unchanged, .unparsable:
            return
        case .report(let value, let accountID):
            guard followsAccountChange(value) else { return }
            guard requiresIdentityReset(for: accountID) else {
                localAccountID = accountID
                return
            }
            invalidateLocalIdentity()
            localStamp = nil
            localTimeRecheckAt = nil
            assign(\.localCacheState, .invalid)
        case .absent, .unreadable, .invalid:
            guard localAccountID != nil else { return }
            applyLocalCache(reading, at: now())
        }
        hasInspectedLocalCache = false
        clearVisibleReport()
    }

    private func applyLocalCache(_ reading: ClaudeLocalUsageCacheReading, at date: Date) {
        if reading.outcome != .unchanged { localTimeRecheckAt = nil }
        switch reading.outcome {
        case .unchanged:
            return
        case .absent:
            invalidateLocalIdentityIfKnown()
            localStamp = nil
            localReport = nil
            localAccountID = nil
            assign(\.localCacheState, .absent)
        case .unreadable:
            invalidateLocalIdentityIfKnown()
            localStamp = reading.stamp
            localReport = nil
            localAccountID = nil
            assign(\.localCacheState, .unreadable)
        case .unparsable:
            // A rewrite in progress or a corrupt file: keep the last good report
            // as a candidate but describe what is on disk now. A completed write
            // changes the stamp and is parsed on the next poll.
            localStamp = reading.stamp
            assign(\.localCacheState, .invalid)
        case .invalid:
            // The file decoded but holds no usable cache, for example after
            // `/logout` or a layout change: the previous report no longer
            // describes this file and is dropped.
            invalidateLocalIdentityIfKnown()
            localStamp = reading.stamp
            localReport = nil
            localAccountID = nil
            assign(\.localCacheState, .invalid)
        case let .report(value, accountID):
            localStamp = reading.stamp
            guard followsAccountChange(value) else {
                invalidateLocalIdentityIfKnown()
                localReport = nil
                assign(\.localCacheState, .beforeAccountChange)
                return
            }
            // Identity is useful even when the usage timestamp needs rechecking:
            // a future-dated B record must never leave A's reports eligible.
            if requiresIdentityReset(for: accountID) {
                invalidateLocalIdentity()
                logger.info("source=localCache account=changed")
            }
            if automaticReadAccountID.map({ $0 != accountID }) == true {
                automaticReadPolicy = ClaudeAutomaticReadPolicy()
                deferredAutomaticRefreshAt = nil
            }
            automaticReadAccountID = accountID
            localAccountID = accountID
            localIdentityInterrupted = false
            guard value.reportedAt <= date.addingTimeInterval(5), value.receivedAt >= value.reportedAt else {
                // A fetch time in the future is a clock problem, not usage data.
                localTimeRecheckAt = date.addingTimeInterval(min(3_600, max(15, value.reportedAt.timeIntervalSince(date))))
                assign(\.localCacheState, .invalid)
                return
            }
            let unchanged = localReport.map {
                $0.reportedAt == value.reportedAt && $0.windows == value.windows && $0.modelLimits == value.modelLimits
            } ?? false
            if !unchanged {
                localReport = value
                logger.info("source=localCache result=updated")
            }
            assign(\.localCacheState, .valid)
        }
    }

    /// A session fingerprint cannot carry identity across an observed account
    /// boundary. Keep its saved preference, but require a new explicit adoption.
    private func invalidateLocalIdentityIfKnown() {
        guard localAccountID != nil else { return }
        invalidateLocalIdentity()
    }

    private func invalidateLocalIdentity() {
        // Without clearing the prior report here, an account switch between
        // two cache reports could be counted as a change in one account.
        clearVisibleReport()
        localIdentityInterrupted = true
        localAccountID = nil
        localReport = nil
        passiveReport = nil
        passiveIssue = nil
        cliReport = nil
        deferredAutomaticRefreshAt = nil
        clearPendingPassiveReport()
        passiveRequiresReconfirmation = true
        activeReadIssue = nil
        assign(\.lastCLIReadIssue, nil)
        assign(\.lastCLIReadAt, nil)
        retireCLIRequest()
        resetSchedule = ClaudeResetSchedule()
        resetNotificationBaseline()
        if isEnabled {
            // Retiring the CLI changes generation; the previous poll must not
            // silently stop all subsequent local-file observations.
            armPolling()
        }
    }

    private func resetNotificationBaseline(enabled: Bool? = nil, requestPermission: Bool = false) {
        policy.reset()
        lastNotifiedReport = nil
        notificationController.configure(enabled: enabled ?? (isEnabled && preferences.claudeNotifications.isEnabled),
                                         requestPermission: requestPermission)
    }

    private func assign<Value: Equatable>(_ keyPath: ReferenceWritableKeyPath<ClaudeQuotaStore, Value>, _ value: Value) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }

    // MARK: Backup source: statusline bridge reports

    private func refreshBridgeHealth() {
        assign(\.bridgeHealth, isEnabled && !stopped ? installer.bridgeHealth(at: now()) : .unavailable)
    }

    private func loadBridgeReport() {
        refreshBridgeHealth()
        reconcilePassiveEligibility()
        // The pending candidate stays frozen, but the selected producer can
        // still publish newer values while another report awaits confirmation.
        guard let entry = try? cache.loadEntry() else { return }
        let value = entry.report
        guard followsAccountChange(value) else { return }
        let eligibility = installer.reportEligibility(installationID: entry.installationID)
        guard eligibility != .blocked else { return }
        guard value.snapshot(at: now()) != nil else { return }
        guard value.reportedAt <= now().addingTimeInterval(5) else { passiveIssue = .invalidData; return }
        let confirmedStream = passiveReport != nil && passiveWasExplicitlyConfirmed
            && passiveInstallationID == entry.installationID && passiveReport?.producerID == value.producerID
        if passiveRequiresReconfirmation || (eligibility == .confirmationRequired && !confirmedStream) {
            requireConfirmation(for: value, installationID: entry.installationID)
            return
        }
        let producer = ClaudeStatuslineParser.identifiableProducerID(value.producerID)
        let selected = ClaudeStatuslineParser.identifiableProducerID(preferences.claudePassiveProducerID)
        if producer == nil {
            // An explicitly adopted anonymous report may be reread unchanged,
            // but its shared placeholder never authorizes a different report.
            if let passiveReport, passiveReport.producerID == value.producerID,
               passiveReport.reportedAt == value.reportedAt, passiveReport.windows == value.windows { return }
            requireConfirmation(for: value, installationID: entry.installationID)
            return
        }
        if let selected {
            guard producer == selected else { requireConfirmation(for: value, installationID: entry.installationID); return }
        } else {
            guard passiveReport == nil else { requireConfirmation(for: value, installationID: entry.installationID); return }
            preferences.setClaudePassiveProducerID(producer)
        }
        if passiveReport == nil || value.reportedAt > passiveReport!.reportedAt {
            acceptPassive(value, installationID: entry.installationID, explicitlyConfirmed: confirmedStream)
        }
    }

    /// Revalidate retained reports too: a missing/new installation must not let
    /// an already accepted old report survive through the history projection.
    private func reconcilePassiveEligibility() {
        let setup = installer.setupState
        assign(\.statuslineSetupState, setup)
        let configurationIssue: ClaudeQuotaIssue? = setup == .conflict || setup == .differentConfiguration
            ? .configurationConflict : nil
        if configurationIssue != nil || passiveIssue == .configurationConflict {
            passiveIssue = configurationIssue
        }
        if passiveReport != nil {
            let eligibility = installer.reportEligibility(installationID: passiveInstallationID)
            if eligibility == .blocked || (eligibility == .confirmationRequired && !passiveWasExplicitlyConfirmed) {
                passiveReport = nil
                passiveInstallationID = nil
                passiveWasExplicitlyConfirmed = false
                passiveIssue = configurationIssue
                // Retiring an installation is not an account boundary. An old
                // fallback must not rewind notification observations or rearm
                // thresholds; identity/producer changes reset them separately.
            }
        }
        if pendingPassiveReport != nil,
           installer.reportEligibility(installationID: pendingPassiveInstallationID) == .blocked {
            clearPendingPassiveReport()
            passiveIssue = configurationIssue
        }
    }

    private func acceptPassive(_ value: ClaudeQuotaReport, installationID: String?, explicitlyConfirmed: Bool) {
        guard value.source == .statusline,
              value.reportedAt <= now().addingTimeInterval(5),
              value.receivedAt >= value.reportedAt else { passiveIssue = .invalidData; return }
        if source == .statusline, passiveInstallationID != installationID || explicitlyConfirmed && passiveReport == nil {
            paceHistory.reset()
        }
        if let passiveReport, passiveReport.producerID != value.producerID {
            clearCLIDiagnosticContext()
            resetNotificationBaseline()
        }
        passiveIssue = nil
        if passiveReport != value { logger.info("source=statusline result=reported") }
        passiveReport = value
        passiveInstallationID = installationID
        passiveWasExplicitlyConfirmed = explicitlyConfirmed
    }

    // MARK: Last option: the CLI reader

    /// Explicit-read failures stay beside their button, while every read
    /// contributes scheduling evidence and the shared automatic failure gate.
    private func acceptCLI(_ value: ClaudeQuotaReport, requestStartedAt: Date, oneShot: Bool) {
        guard value.source == .cliUsage, followsAccountChange(value),
              value.reportedAt <= now().addingTimeInterval(5),
              value.receivedAt >= value.reportedAt else {
            if !oneShot { activeReadIssue = .invalidData }
            lastCLIReadIssue = .invalidData
            projectReport(at: now())
            return
        }
        guard value.snapshot(at: now()) != nil else {
            // A response begun before reset can contain only expired windows.
            // Keep its scheduling evidence without presenting expired quota.
            resetSchedule.update(from: value, requestStartedAt: requestStartedAt)
            if !oneShot { activeReadIssue = .noData }
            lastCLIReadIssue = .noData
            projectReport(at: now())
            return
        }
        resetSchedule.update(from: value, requestStartedAt: requestStartedAt)
        activeReadIssue = nil
        lastCLIReadIssue = nil
        if cliReport != value { logger.info("source=cliUsage result=reported") }
        cliReport = value
        projectReport(at: now())
    }

    // MARK: Projection

    private func clearVisibleReport() {
        paceHistory.reset()
        lastManualLocalCheckAt = nil
        lastQuotaChangeAt = nil
        report = nil
        assign(\.snapshot, nil)
        assign(\.source, nil)
        assign(\.reportedAt, nil)
        assign(\.lastIssue, nil)
        assign(\.connectionState, .idle)
        publishHistory(nil)
    }

    /// Expiry must not wait for disk I/O. Do not select a different source
    /// or generate a notification while local identity is being rechecked.
    private func ageVisibleReport(at date: Date) {
        guard let report, let snapshot else { return }
        let expired = snapshot.buckets.contains { bucket in
            bucket.windows.contains { $0.resetsAt.map { $0 <= date } ?? false }
        }
        if expired || (connectionState == .connected && !isCurrent(report, at: date)) {
            presentReport(report, at: date)
        }
    }

    private func isCurrent(_ value: ClaudeQuotaReport, at date: Date) -> Bool {
        ClaudeQuotaFreshnessPolicy.isCurrent(
            value, at: date, baseline: maximumReportAge,
            refreshInterval: preferences.claudeRefreshInterval.seconds, localCache: localCacheMaximumAge
        )
    }

    /// Selects one report, projects it and evaluates notifications once per new
    /// current report. Eligible tiers preserve the baseline within the observed
    /// context. An account boundary clears their eligibility; a producer alone
    /// cannot prove account identity. Falling back to older data never rewinds
    /// the notification observation watermark.
    private func projectReport(at date: Date) {
        guard hasInspectedLocalCache else { return }
        reconcilePassiveEligibility()
        let usable = ClaudeQuotaFreshnessPolicy.select(localCache: localReport, statusline: passiveReport, cli: cliReport, at: date)
        // If every window expired, keep only its source/time diagnostic; never
        // create quota from that report. Eligible old reports may be displayed
        // again, but are not new notification observations.
        let selected = usable ?? ClaudeQuotaFreshnessPolicy.select(localCache: localReport, statusline: passiveReport, cli: cliReport)
        presentReport(selected, at: date)
        guard let selected, let snapshot,
              ClaudeQuotaFreshnessPolicy.canNotify(
                selected, at: date, baseline: maximumReportAge,
                refreshInterval: preferences.claudeRefreshInterval.seconds,
                localCache: localCacheMaximumAge, after: lastNotifiedReport?.reportedAt
              ),
              !passiveReportNeedsConfirmation || selected.source != .statusline else { return }
        lastNotifiedReport = selected
        let events = policy.events(for: snapshot, preferences: preferences.claudeNotifications)
        notificationController.deliver(events, language: preferences.language, provider: .claude)
    }

    private func presentReport(_ selected: ClaudeQuotaReport?, at date: Date) {
        let changedStream = report?.source != selected?.source || report?.producerID != selected?.producerID
        let newObservation = changedStream || report != selected
        report = selected
        let currentSnapshot = selected?.snapshot(at: date)
        let pendingSource = selected?.source == .statusline && passiveReportNeedsConfirmation
        if changedStream || pendingSource || currentSnapshot == nil {
            lastQuotaChangeAt = nil
        } else if newObservation, let currentSnapshot {
            lastQuotaChangeAt = currentSnapshot.lastObservedChange(from: snapshot, previous: lastQuotaChangeAt)
        }
        if changedStream || currentSnapshot == nil || pendingSource { paceHistory.reset() }
        if newObservation, !pendingSource, let selected, let currentSnapshot, isCurrent(selected, at: date) {
            paceHistory.observe(currentSnapshot)
        }
        // Publish mutually exclusive quota/history values in a safe order even
        // for synchronous observers of the individual @Published properties.
        if currentSnapshot != nil { publishHistory(nil, hasCurrentQuota: true) }
        assign(\.snapshot, currentSnapshot)
        publishHistory(isEnabled ? selected.flatMap { ClaudeQuotaHistoryPresentation(report: $0, at: date) } : nil)
        assign(\.source, selected?.source)
        assign(\.reportedAt, selected?.reportedAt)
        guard let selected else {
            if passiveReportNeedsConfirmation { setIssue(.sourceChanged) }
            else if let activeReadIssue { setIssue(activeReadIssue) }
            else if localCacheState == .unreadable { setIssue(.localCacheUnreadable) }
            else if let passiveIssue { setIssue(passiveIssue) }
            else { assign(\.lastIssue, nil); assign(\.connectionState, .idle) }
            return
        }
        let current = isCurrent(selected, at: date)
        // An automatic CLI failure is reported while CLI data is what is shown,
        // or while the shown passive data is itself out of date: the failure
        // explains why nothing fresher exists. Current passive data keeps its
        // own state, and one-time reads never set `activeReadIssue`.
        if passiveReportNeedsConfirmation, selected.source == .statusline { setIssue(.sourceChanged) }
        else if snapshot == nil { setIssue(.noData) }
        else if let activeReadIssue, selected.source == .cliUsage || (!current && activeReadIssue != .noData) {
            setIssue(activeReadIssue)
        }
        else if current { assign(\.lastIssue, nil); assign(\.connectionState, .connected) }
        else { setIssue(.staleData) }
    }

    private func publishHistory(_ value: ClaudeQuotaHistoryPresentation?, hasCurrentQuota: Bool = false) {
        guard historicalReport != value else { return }
        if historicalReport == nil, value != nil { logger.info("presentation=history") }
        else if value == nil {
            if hasCurrentQuota { logger.info("presentation=current") }
            else { logger.info("presentation=empty") }
        }
        assign(\.historicalReport, value)
    }

    private func setIssue(_ issue: ClaudeQuotaIssue) {
        assign(\.lastIssue, issue)
        if let snapshot { assign(\.connectionState, .stale(lastSuccess: snapshot.fetchedAt, issue: .quotaUnavailable)) }
        else { assign(\.connectionState, .unavailable(issue == .loginRequired ? .notLoggedIn : .quotaUnavailable)) }
    }

    // MARK: CLI reset scheduling

    private func updateNextAutomaticRefresh() {
        guard isEnabled, !stopped, preferences.claudeCLIUsageEnabled else {
            assign(\.nextAutomaticRefreshAt, nil)
            assign(\.automaticReadState, .disabled)
            return
        }
        let date = now()
        let instant = monotonicNow()
        if automaticReadPolicy.suspendedIssue != nil {
            assign(\.nextAutomaticRefreshAt, nil)
            assign(\.automaticReadState, requestTask != nil || isRefreshing || isRetiringCLI ? .reading : .suspended)
            return
        }
        let due = [nextBackgroundRefreshAt, resetSchedule.nextRefreshAt, deferredAutomaticRefreshAt].compactMap { $0 }.min()
        let delay = automaticReadPolicy.remainingDelay(at: instant)
        // Preserve an already-due timestamp once its monotonic gate opens.
        // Replacing it with a newer Date() on every poll would perpetually
        // move it beyond that poll's captured wall time.
        let effective = delay > 0 ? due.map { max($0, date.addingTimeInterval(delay)) } : due
        assign(\.nextAutomaticRefreshAt, effective)
        let state: ClaudeAutomaticReadPolicy.State
        if requestTask != nil || isRefreshing || isRetiringCLI { state = .reading }
        else if let waiting = automaticReadPolicy.waitingState(at: instant) { state = waiting }
        else if canDeferAutomaticRead(at: date) { state = .recentReport }
        else { state = .scheduled }
        assign(\.automaticReadState, state)
    }

    private func logRefresh(trigger: RefreshTrigger, startedAt: TimeInterval, issue: ClaudeQuotaIssue?) {
        let milliseconds = Int((ProcessInfo.processInfo.systemUptime - startedAt) * 1_000)
        if let issue {
            logger.error("refresh=finished trigger=\(trigger.rawValue, privacy: .public) source=cliUsage result=failure issue=\(issue.rawValue, privacy: .public) duration_ms=\(milliseconds, privacy: .public)")
        } else {
            logger.info("refresh=finished trigger=\(trigger.rawValue, privacy: .public) source=cliUsage result=success duration_ms=\(milliseconds, privacy: .public)")
        }
    }

    nonisolated private static func sleepForPolling(_ delay: TimeInterval) async throws {
        try await Task.sleep(for: .seconds(delay))
    }
}
