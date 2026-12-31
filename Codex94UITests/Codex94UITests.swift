import AppKit
import ApplicationServices
import CoreFoundation
import CoreGraphics
import CryptoKit
import Darwin
import Foundation
import ImageIO
import Security
import XCTest

/// External tests of the application, never a hosted SwiftUI tree. Only the
/// recovery diagnostic uses a manifest-marked, temporary instrumented AUT copy.
/// The scheme runs one scenario on each fresh GitHub-hosted Mac. Preparation is
/// deliberately external to both the AUT and this runner, before either starts.
@MainActor
final class Codex94UITests: XCTestCase {
    private var fixture: SyntheticFixture!
    private var application: XCUIApplication!
    private var language = UILanguage.english
    private var didLaunchApplication = false
    private var nativeStatusWidths: [Int: CGFloat] = [:]
    private var observedStatusWidths: [String: CGFloat] = [:]
    private var layoutMeasurementIndex = 0
    private var floatingQueryDiagnosticWritten = false
    private var verifiedRetryBudgetExhaustion = false

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        // Do not use terminate(): XCTest documents forceful termination. A failed
        // test must not silently turn normal application shutdown into SIGKILL.
        await MainActor.run {
            if self.didLaunchApplication, let application = self.application, application.state != .notRunning {
                application.typeKey("q", modifierFlags: .command)
                XCTAssertTrue(application.wait(for: .notRunning, timeout: 10),
                              "The fixture application must quit normally")
            }
        }
    }

    func testDisplaySmoke() throws {
        try prepare(scenario: "display")
        try launchPopover(expectedRequestDelta: 1)
        let initialApplicationPID = try ownedApplicationPID()
        var popover = try currentPopover()
        try capture(popover, named: "popover-startup.png")
        try require(identified("quota-pace-reason-weekly", in: popover).waitForExistence(timeout: 5),
                    "The first weekly reading must explain why a forecast is pending")
        try assertStatusItemWidth(58)
        try assertNoRecoveryAction(in: popover)
        try require(!identified("menu-bar-quota-picker", in: popover).exists,
                    "Menu-bar quota settings now belong to Dashboard Display")
        try assertQuotaLayout(in: popover, spark: false)
        try assertColor("FF8C42", in: identified("quota-window-weekly", in: popover))

        // Establish a recent successful response immediately before checking the
        // native close/reopen gate, independently of earlier screenshot latency.
        try manualRefresh(in: popover)
        try withoutRequests("Right-click closes and reopens fresh quota without fetching or rewriting cache") {
            try statusItem().rightClick()
            try waitUntil("Right-click did not close the popover") { !popover.exists }
            popover = try openPopover(expectedRequestDelta: 0, rightClick: true)
        }
        try require(identified("reset-credits", in: popover).exists,
                    "The account-level reset count must appear in the quota popover")
        XCTAssertEqual(try ownedApplicationPID(), initialApplicationPID)

        let originalSelection = try selectedQuotaPreference()
        try withoutRequests("Browsing Spark") {
            try chooseModel(fixture.sparkName, in: popover)
        }
        XCTAssertEqual(try selectedQuotaPreference(), originalSelection)
        popover = try currentPopover()
        try assertQuotaLayout(in: popover, spark: true)
        try assertColor("27C8FF", in: identified("quota-window-fiveHour", in: popover))
        try capture(popover, named: "popover-en.png")

        // The popover browses Spark, but the independently saved menu-bar quota
        // is still Codex Weekly. Compare actual accessible Reset strings.
        var dashboard = try openDashboard(from: popover)
        try assertOverview(in: dashboard)
        try capture(dashboard, named: "dashboard-en.png")
        try assertOverview(in: dashboard, scrollToLastRow: true)
        try selectPage(.about, in: dashboard)
        try assertAbout(in: dashboard)
        try assertStartupReadOnly(in: dashboard)
        try selectPage(.connection, in: dashboard)
        try assertDashboardReset(in: dashboard, spark: false)
        try selectPage(.display, in: dashboard)
        try exerciseInterfaceThemes(in: dashboard)
        try assertColorControls(in: dashboard)

        try setLanguage(.simplifiedChinese, in: dashboard)
        dashboard = try dashboardWindow()
        try assertColorControls(in: dashboard)
        try selectPage(.overview, in: dashboard)
        try assertOverview(in: dashboard)
        try capture(dashboard, named: "dashboard-zh-Hans.png")
        try selectPage(.about, in: dashboard)
        try assertAbout(in: dashboard)
        try assertStartupReadOnly(in: dashboard)
        popover = try openPopoverWithConnectedData()
        try assertQuotaLayout(in: popover, spark: true)
        try assertNoRecoveryAction(in: popover)
        try capture(popover, named: "popover-zh-Hans.png")
        dashboard = try openDashboard(from: popover)
        try selectPage(.display, in: dashboard)

        // A real server-provided long name, both languages, all three themes,
        // and both the one-window and two-window popover layouts.
        popover = try openPopoverWithConnectedData()
        try fixture.setMode("longName")
        try manualRefresh(in: popover)
        dashboard = try openDashboard(from: try currentPopover())
        for testLanguage in UILanguage.allCases {
            try setLanguage(testLanguage, in: dashboard)
            for theme in UITheme.allCases {
                try setTheme(theme, in: dashboard)
                popover = try openPopoverWithConnectedData()
                try withoutRequests("Switching the browsed quota model") {
                    try chooseModel("Codex", in: popover)
                }
                try assertQuotaLayout(in: try currentPopover(), spark: false)
                try withoutRequests("Browsing the long named quota bucket") {
                    try chooseModel(shortName(fixture.longName), in: try currentPopover())
                }
                popover = try currentPopover()
                try assertQuotaLayout(in: popover, spark: true, longName: true)
                try capture(popover, named: "popover-long-\(testLanguage.artifactName)-\(theme.rawValue).png")
                dashboard = try openDashboard(from: popover)
                try require(identified("menu-bar-layout", in: dashboard).exists,
                            "Ordinary Dashboard opening must preserve the Display page")
            }
        }

        try setLanguage(.english, in: dashboard)
        try setTheme(.terminalDark, in: dashboard)
        popover = try openPopoverWithConnectedData()
        try fixture.setMode("normal")
        try manualRefresh(in: popover)
        try chooseModel(fixture.sparkName, in: popover)
        dashboard = try openDashboard(from: popover)
        try selectPage(.display, in: dashboard)
        try withoutRequests("Selecting a specific menu-bar bucket in Display") {
            try chooseQuota("\(fixture.sparkName) · Weekly", in: dashboard)
        }
        popover = try openPopoverWithConnectedData()
        let savedSparkSelection = try selectedQuotaPreference()
        try require(savedSparkSelection != originalSelection, "The test must save an explicit Spark selection")

        // A successful response confirms the selected bucket was removed. Save
        // Auto once; a later return must not silently restore the old selection.
        try fixture.setMode("normal", includeSpark: false)
        try manualRefresh(in: popover)
        popover = try currentPopover()
        try assertQuotaLayout(in: popover, spark: false)
        try require(!elementWithText(language.fallback, in: popover).exists,
                    "Successful normalization must not retain a missing-selection warning")
        let autoSelection = try selectedQuotaPreference()
        let autoJSON = try JSONSerialization.jsonObject(with: autoSelection) as? [String: Any]
        XCTAssertEqual(autoJSON?["mode"] as? String, "automatic")
        XCTAssertNil(autoJSON?["limitID"])
        XCTAssertNotEqual(autoSelection, savedSparkSelection)
        dashboard = try openDashboard(from: popover)
        try selectPage(.connection, in: dashboard)
        try assertDashboardReset(in: dashboard, spark: false)
        popover = try openPopoverWithConnectedData()
        try fixture.setMode("normal", includeSpark: true)
        try manualRefresh(in: popover)
        XCTAssertEqual(try selectedQuotaPreference(), autoSelection)
        dashboard = try openDashboard(from: try currentPopover())
        try assertDashboardReset(in: dashboard, spark: false)
        try selectPage(.display, in: dashboard)
        try withoutRequests("Restoring the menu-bar selection") {
            try chooseQuota("Codex · Weekly", in: dashboard)
        }

        let editedColors = [
            ("healthy", "1976D2"), ("warning", "D18D00"),
            ("critical", "C62828"), ("error", "9C27B0")
        ]
        for (role, hex) in editedColors {
            try withoutRequests("Editing one status color") {
                try setColor(hex, role: role, in: dashboard)
            }
        }
        popover = try openPopoverWithConnectedData()
        try chooseModel("Codex", in: popover)
        try assertColor("D18D00", in: identified("quota-window-weekly", in: popover))
        try chooseModel(fixture.sparkName, in: popover)
        try assertColor("1976D2", in: identified("quota-window-fiveHour", in: popover))
        try fixture.setMode("normal", defaultUsedPercent: 85)
        try manualRefresh(in: popover)
        try chooseModel("Codex", in: try currentPopover())
        popover = try currentPopover()
        try assertColor("C62828", in: identified("quota-window-weekly", in: popover))

        dashboard = try openDashboard(from: popover)
        try selectPage(.display, in: dashboard)
        let preserved = try fixture.preferenceSnapshot(keys: Self.nonColorPreferenceKeys)
        try withoutRequests("Restoring only the default colors") {
            let restore = try uniqueIdentified("restore-default-colors", in: dashboard)
            try reveal(restore, in: dashboard)
            try require(restore.isEnabled, "Custom colors must enable Restore Default Colors")
            restore.click()
            try waitUntil("Color overrides were not removed") {
                try self.fixture.preference("statusAccentOverrides.v1") == nil
            }
            try require(!restore.isEnabled, "Restore must disable after the overrides are cleared")
        }
        XCTAssertEqual(try fixture.preferenceSnapshot(keys: Self.nonColorPreferenceKeys), preserved,
                       "Restoring colors must preserve identity, path, quota, theme, language and layout")

        popover = try openPopoverWithConnectedData()
        try fixture.setMode("slow")
        let slowBaseline = try fixture.requestCount()
        try commandButton(language.refresh, in: popover).click()
        try waitUntil("The slow synthetic request never exposed Refreshing", timeout: 2) {
            self.identified("quota-popover-header", in: self.application)
                .label.localizedCaseInsensitiveContains(self.language.refreshing)
        }
        try capture(try currentPopover(), named: "popover-refreshing.png")
        try waitForRequestCompletion(after: slowBaseline, delta: 1)
        try fixture.setMode("serverError")
        try manualRefresh(in: try currentPopover(), expectedAttempts: 4)
        popover = try currentPopover()
        try require(identified("quota-recovery-button", in: popover).exists,
                    "A cached failure must keep its independent recovery action")
        try assertQuotaLayout(in: popover, spark: false)
        try capture(popover, named: "popover-stale.png")
        try fixture.setMode("normal")
        try manualRefresh(in: popover)
        try assertNoRecoveryAction(in: try currentPopover())
        try assertClosedPopoverAutomaticRecovery()

        // Every layout change must resize the one existing status item in the
        // same application process. Opening its popover after each transition
        // proves the original target/action and anchor remain functional.
        for (layout, newWidth) in [
            ("percentageOnly", CGFloat(50)),
            ("ringOnly", CGFloat(28)),
            ("dualWindow", CGFloat(132)),
            ("ringAndPercentage", CGFloat(58)),
        ] {
            dashboard = try openDashboard(from: try currentPopover())
            try selectPage(.display, in: dashboard)
            try withoutRequests("Changing the live menu-bar layout") {
                try chooseLayout(layout, in: dashboard)
            }
            try assertStatusItemWidth(newWidth)
            XCTAssertEqual(try ownedApplicationPID(), initialApplicationPID,
                           "Live layout changes must not restart the application")
            popover = try openPopoverWithConnectedData()
            try assertNoRecoveryAction(in: popover)
        }
        try quitNormally()
        try fixture.writeReport("display-result.json", fields: [
            "scenario": "display", "completed": true,
            "languages": ["en", "zh-Hans"], "themes": UITheme.allCases.map(\.rawValue),
            "requestedStatusItemWidths": [58, 50, 28, 132, 58],
            "rightClickPopoverToggle": true,
            "freshPopoverReopenRequestCount": 0,
            "freshPopoverReopenPreservesCache": true,
            "transientFailureAttemptsWithoutFurtherClicks": 4,
            "retryBudgetExhaustionVerified": true,
            "retryExhaustionObservationSeconds": 61,
            "productionRetryDelaysSeconds": [5, 20, 60],
            "popoverAndConnectionNextAttemptVerified": true,
            "nativeStatusAccessibilityRecoveryHint": true,
            "closedPopoverAutomaticRecovery": true,
            "serviceUnavailableForAtLeastSeconds": 31,
            "automaticRecoveryAttempts": 4,
            "productionRetryTimingUnmodified": true,
            "sameProcessLayoutTransitions": true,
            "missingBucketSavedAuto": true,
            "returningBucketKeepsAuto": true,
            "startupReadOnlyLanguages": ["en", "zh-Hans"],
            "observedStatusItemAXWidths": observedStatusWidths,
            "rawTestResultsUploaded": false
        ])
    }

    func testRecoverySmoke() throws {
        try prepare(scenario: "recovery")
        try launchPopover(expectedRequestDelta: 0)
        var popover = try currentPopover()
        try require(elementWithText(language.notExecutable, in: popover).exists,
                    "The non-executable fixture must fail before any quota request")
        try capture(popover, named: "popover-unavailable-en.png")
        try assertColor("FF3366", in: popover, minimumPixels: 4)
        var dashboard = try exerciseRecoveryByClick(.connection)
        let firstDashboardFrame = dashboard.frame
        try selectPage(.display, in: dashboard)
        _ = try openPopover(expectedRequestDelta: 0)
        dashboard = try exerciseRecoveryByClick(.connection)
        XCTAssertEqual(dashboard.frame, firstDashboardFrame,
                       "Recovery must keep a single visible Dashboard at the existing frame")

        try selectPage(.display, in: dashboard)
        try setLanguage(.simplifiedChinese, in: dashboard)
        popover = try openPopover(expectedRequestDelta: 0)
        try capture(popover, named: "popover-unavailable-zh-Hans.png")
        dashboard = try exerciseRecoveryByClick(.connection)

        // The only path choice is this manifest-validated fake executable. Never
        // select automatic discovery, sign in, or inspect a real Codex process.
        let pathBaseline = try fixture.requestCount()
        try chooseSyntheticExecutable(in: dashboard)
        try waitForRequestCompletion(after: pathBaseline, delta: 1)
        try waitUntil("The chosen synthetic executable was not persisted") {
            guard let reported = try self.fixture.preference("manualCodexPath") as? String else { return false }
            return (try? SyntheticFixture.registeredPath(reported, expected: self.fixture.executable.path))
                == self.fixture.executable.path
        }
        popover = try openPopoverWithConnectedData()
        try assertNoRecoveryAction(in: popover)
        try manualRefresh(in: popover)
        dashboard = try openDashboard(from: try currentPopover())

        for testLanguage in UILanguage.allCases {
            try selectPage(.display, in: dashboard)
            try setLanguage(testLanguage, in: dashboard)
            popover = try openPopoverWithConnectedData()
            try fixture.setMode("notLoggedIn")
            try manualRefresh(in: popover, verifyNoAutomaticRetry: true)
            dashboard = try exerciseRecoveryByClick(.connection)
            let guidance = try uniqueIdentified("connection-login-guidance", in: dashboard)
            try require(guidance.isHittable, "Login guidance must be visible")
            let guidanceText = [guidance.label, guidance.title, guidance.value as? String ?? ""]
                .first { !$0.isEmpty } ?? ""
            XCTAssertEqual(guidanceText, language.loginGuidance)
            try require(elementWithText(language.choose, in: dashboard).exists,
                        "Recovery must lead to Connection settings, not start login")

            try selectPage(.display, in: dashboard)
            try fixture.setMode("serverError")
            _ = try openPopover(expectedRequestDelta: 4)
            dashboard = try exerciseRecoveryByClick(.diagnostics)
            try selectPage(.display, in: dashboard)
            _ = try openPopover(expectedRequestDelta: 4)
            dashboard = try exerciseRecoveryByClick(.diagnostics)
            XCTAssertEqual(dashboard.frame, firstDashboardFrame)
            // Restore a successful baseline explicitly before the next language.
            try fixture.setMode("normal")
            popover = try openPopover(expectedRequestDelta: 1)
            dashboard = try openDashboard(from: popover)
        }

        // Functional recovery is proven above only by ordinary XCTest clicks.
        // Keep the hosted-runner keyboard path as a separate, non-acceptance
        // diagnostic so a missing focus identity cannot masquerade as success.
        try selectPage(.display, in: dashboard)
        popover = try openPopoverWithConnectedData()
        try fixture.setMode("serverError")
        try manualRefresh(in: popover, expectedAttempts: 4)
        popover = try currentPopover()
        try capturePendingKeyboardDiagnostic(
            button: try uniqueIdentified("quota-recovery-button", in: popover),
            destination: .diagnostics,
            popover: popover
        )
        try quitNormally()
        try fixture.writeReport("recovery-click-functional-result.json", fields: [
            "scenario": "recovery", "completed": true,
            "languages": ["en", "zh-Hans"], "destinations": ["connection", "diagnostics"],
            "functionalActivation": "xctest-click", "clickFunctionalRoutesVerified": true,
            "keyboardAcceptance": "pending", "keyboardDiagnosticCompleted": true,
            "accessibilityPressAcceptance": "pending",
            "localizedTooltipAcceptance": "pending-hosted-runner",
            "localizedTooltipDiagnosticCompleted": true,
            "permissionPromptsRequested": false,
            "authenticationFailureAttempts": 1,
            "authenticationFailureDoesNotRetry": true,
            "transientFailureAttempts": 4,
            "retryBudgetExhaustionVerified": true,
            "rawTestResultsUploaded": false
        ])
    }

    func testProvidersSmoke() throws {
        try prepare(scenario: "providers")
        try launchPopover(expectedRequestDelta: 1)
        let applicationPID = try ownedApplicationPID()
        XCTAssertEqual(try fixture.claudeUsageRequestCount(), 0)
        _ = try providerStatusItems(expected: ["codex"])
        let savedCodexSelection = try selectedQuotaPreference()
        var dashboard = try openDashboard(from: currentPopover())
        try selectPage(.providers, in: dashboard)
        try require(identified("claude-health-data-state", in: dashboard).waitForExistence(timeout: 5)
                    && elementText(identified("claude-health-data-state", in: dashboard)).contains("Monitoring is off"),
                    "A disabled source must be labelled unexamined rather than missing or invalid")
        XCTAssertEqual(try fixture.claudeUsageRequestCount(), 0,
                       "Browsing disabled source health must not launch the CLI")
        try setProviderEnabled("claude", enabled: true, in: dashboard)
        var popover = try openProviderPopover(service: "codex", marker: "provider-quota-sections")
        try waitForProviderCards(in: popover, codex: true)
        XCTAssertEqual(try fixture.claudeUsageRequestCount(), 1,
                       "Enabling Claude must perform one coalesced synthetic read")
        _ = try providerStatusItems(expected: ["codex"])
        try assertProviderQuotaVisibility(in: popover, codexFiveHour: false, reportName: "providers-viewport-three.json")

        // The original Codex model picker lives below both provider summaries.
        // The two-window Spark fixture proves four terminal quota rows fit above it.
        let beforeModel = try providerRequestCounts()
        let model = try picker(label: language.quotaModel,
                               values: ["Codex", fixture.sparkName], in: popover)
        try choose(fixture.sparkName, in: model, container: popover)
        try waitUntil("Choosing Spark must add Codex's reported five-hour window") {
            self.identified("provider-codex-quota-fiveHour", in: popover).exists
        }
        let viewport = try uniqueIdentified("provider-quota-sections", in: popover)
        let scrolls = popover.scrollViews.allElementsBoundByIndex.filter {
            abs($0.frame.width - viewport.frame.width) <= 2 && abs($0.frame.height - viewport.frame.height) <= 2
        }
        try require(scrolls.count == 1, "The shared provider panel must expose one bounded quota scroll view")
        scrolls[0].scroll(byDeltaX: 0, deltaY: 2_000)
        XCTAssertEqual(try providerRequestCounts(), beforeModel, "Browsing and scrolling must not request either provider")
        XCTAssertEqual(try selectedQuotaPreference(), savedCodexSelection)
        try assertProviderQuotaVisibility(in: popover, codexFiveHour: true, reportName: "providers-viewport-four.json")
        try captureProviderPopover(popover, marker: "provider-quota-sections", named: "providers-both-en.png")

        dashboard = try openDashboard(from: popover)
        try selectPage(.providers, in: dashboard)
        let beforeSelection = try providerRequestCounts()
        try choose("Claude", in: picker(id: "provider-primary", label: "Primary service",
                                        values: ["Codex", "Claude"], in: dashboard), container: dashboard)
        try waitUntil("The primary service selection was not saved") {
            try self.fixture.preference("primaryProvider.v1") as? String == "claude"
        }
        _ = try providerStatusItems(expected: ["claude"])
        try setProviderMenuMode("compactBoth", in: dashboard)
        let combined = try XCTUnwrap(providerStatusItems(expected: ["combined"])["combined"])
        let compactWidth = combined.frame.width
        try require((48...56).contains(compactWidth), "The two provider rings must share one compact native item")
        try require(combined.identifier == "menu-bar-combined"
                    && combined.label.contains("Codex:") && combined.label.contains("Claude:"),
                    "The combined item's accessible quota summary must name both services")
        XCTAssertEqual(try providerRequestCounts(), beforeSelection, "Menu-bar presentation choices must not refresh providers")

        popover = try openProviderPopover(service: "combined", marker: "provider-quota-sections")
        for (rightClick, horizontalPosition) in [(false, CGFloat(0.25)), (true, CGFloat(0.75))] {
            // Each native close/reopen gets its own successful freshness
            // baseline so prior AX work cannot age it past the 60-second gate.
            try refreshProviders(in: popover)
            let compactFreshCounts = try providerRequestCounts()
            let compactFreshCache = try fixture.cacheFingerprint()
            try closeProviderPopover(service: "combined", marker: "provider-quota-sections")
            let item = try providerStatusItem("combined")
            let point = item.coordinate(withNormalizedOffset: CGVector(dx: horizontalPosition, dy: 0.5))
            if rightClick { point.rightClick() } else { point.click() }
            try require(identified("provider-quota-sections", in: application).waitForExistence(timeout: 8),
                        "Either mouse button on the combined item must open the shared provider popover")
            popover = try currentProviderPopover(marker: "provider-quota-sections")
            try waitForProviderCards(in: popover, codex: true)
            try assertProviderMetric("provider-codex-quota-fiveHour", percent: "88%", in: popover)
            try assertProviderMetric("provider-codex-quota-weekly", percent: "80%", in: popover)
            XCTAssertEqual(try providerRequestCounts(), compactFreshCounts,
                           "Fresh compact-ring close/reopen must not request either provider")
            XCTAssertEqual(try fixture.cacheFingerprint(), compactFreshCache,
                           "Fresh compact-ring close/reopen must not rewrite Codex quota cache")
        }
        try captureProviderPopover(popover, marker: "provider-quota-sections", named: "providers-compact-en.png")
        dashboard = try openDashboard(from: popover)
        try selectPage(.providers, in: dashboard)
        let beforeBoth = try providerRequestCounts()
        try setProviderMenuMode("both", in: dashboard)
        _ = try providerStatusItems(expected: ["codex", "claude"])
        XCTAssertEqual(try providerRequestCounts(), beforeBoth, "Restoring separate native items must not refresh providers")
        let savedChoices = try fixture.preferenceSnapshot(keys: [
            "menuBarQuotaSelection.v2", "primaryProvider.v1", "menuBarServiceMode.v1"
        ])

        popover = try openProviderPopover(service: "claude", marker: "provider-quota-sections")
        try waitForProviderCards(in: popover, codex: true)
        for (service, rightClick) in [("codex", false), ("claude", false), ("codex", true), ("claude", true)] {
            // Explicit successful reads establish freshness immediately before
            // the close/open gate. No range of request counts is accepted.
            try refreshProviders(in: popover)
            let freshCounts = try providerRequestCounts()
            try closeProviderPopover(service: service, marker: "provider-quota-sections")
            popover = try openProviderPopover(service: service, marker: "provider-quota-sections", rightClick: rightClick)
            try waitForProviderCards(in: popover, codex: true)
            XCTAssertEqual(try providerRequestCounts(), freshCounts,
                           "Either fresh native status item must open the same shared content without new reads")
            // Card backgrounds are decorative SwiftUI containers; macOS may
            // flatten or alias them. Prove the shared panel using the actual,
            // uniquely identified quota rows for both services instead.
            try assertProviderQuotaVisibility(
                in: popover, codexFiveHour: true,
                reportName: "providers-reopen-\(service)-\(rightClick ? "right" : "left").json"
            )
        }

        let codexBeforeFailure = try fixture.requestCount()
        let cacheBeforeFailure = try fixture.cacheFingerprint()
        let claudeBeforeFailure = try fixture.claudeUsageRequestCount()
        try fixture.setClaudeMode("error")
        try clickClaudeReadOnce(in: popover)
        // 4.3.0: explicit reads bypass the recent-report skip. Their independent
        // result remains beside the action; an authentication rejection retires
        // its CLI report without hiding the older local windows.
        try waitUntil("The synthetic Claude login failure did not reach its explicit action", timeout: 30) {
            let issue = self.identified("claude-cli-read-once-issue", in: popover)
            return issue.exists && [issue.label, issue.title, issue.value as? String ?? ""]
                .contains { $0.contains("Sign in to Claude Code, then refresh here.") }
        }
        try require(identified("claude-quota-fiveHour", in: popover).exists
                    && identified("claude-quota-weekly", in: popover).exists,
                    "A failed CLI read must not hide the cached local usage windows")
        try assertProviderMetric("claude-quota-fiveHour", percent: "60%", in: popover)
        try assertProviderMetric("claude-quota-weekly", percent: "75%", in: popover)
        XCTAssertEqual(try fixture.claudeUsageRequestCount(), claudeBeforeFailure + 1)
        XCTAssertEqual(try fixture.requestCount(), codexBeforeFailure)
        XCTAssertEqual(try fixture.cacheFingerprint(), cacheBeforeFailure)
        try assertProviderMetric("provider-codex-quota-fiveHour", percent: "88%", in: popover)
        try assertProviderMetric("provider-codex-quota-weekly", percent: "80%", in: popover)
        try captureProviderPopover(popover, marker: "provider-quota-sections", named: "providers-claude-error-en.png")
        try fixture.setClaudeMode("normal")
        let claudeBeforeRecovery = try fixture.claudeUsageRequestCount()
        try clickClaudeReadOnce(in: popover)
        try waitForProviderCards(in: popover, codex: true)
        XCTAssertEqual(try fixture.claudeUsageRequestCount(), claudeBeforeRecovery + 1)
        XCTAssertEqual(try fixture.requestCount(), codexBeforeFailure)
        XCTAssertEqual(try fixture.cacheFingerprint(), cacheBeforeFailure)

        // 4.1.4: history has an explicit native display channel, never a current snapshot.
        dashboard = try openDashboard(from: popover)
        try selectPage(.providers, in: dashboard)
        try setClaudeCLIUsageEnabled(false, in: dashboard)
        try setProviderMenuMode("compactBoth", in: dashboard)
        popover = try openProviderPopover(service: "combined", marker: "provider-quota-sections")
        try waitUntil("Disabling CLI reads must reveal the cached shared quota", timeout: 10) {
            self.identified("claude-quota-weekly", in: popover).exists
        }
        try exerciseFablePopoverToggle(
            in: popover, marker: "provider-quota-sections", nativeServices: ["combined"], historical: false,
            enabledScreenshot: "providers-mixed-fable-en.png"
        )
        try closeProviderPopover(service: "combined", marker: "provider-quota-sections")
        try fixture.setClaudeLocalCacheExpired(true)
        popover = try openProviderPopover(service: "combined", marker: "provider-quota-sections")
        try uniqueIdentified("claude-refresh", in: popover).click()
        try waitUntil("Compact rings must receive accepted historical quota", timeout: 25) {
            self.identified("claude-history-weekly", in: popover).exists
                && !self.identified("claude-quota-weekly", in: popover).exists
        }
        try exerciseFablePopoverToggle(
            in: popover, marker: "provider-quota-sections", nativeServices: ["combined"], historical: true,
            enabledScreenshot: "providers-mixed-history-fable-en.png"
        )
        try require(!identified("menu-bar-quota-picker", in: popover).exists
                    && !identified("claude-menu-bar-quota-picker", in: popover).exists,
                    "Quota configuration must not remain in the compact popover")
        let historyCounts = try providerRequestCounts()
        let historyNative = try providerStatusItem("combined")
        try waitUntil("Historical Auto must identify the weekly record and unknown current quota") {
            historyNative.label.contains("Weekly: last remaining 75%")
                && historyNative.label.contains("Current quota unknown")
        }
        try require((48...56).contains(historyNative.frame.width), "History must retain the compact native width")
        try fixture.writeArtifact(historyNative.screenshot().pngRepresentation, named: "providers-history-rings-en.png")
        dashboard = try openDashboard(from: popover)
        try selectPage(.display, in: dashboard)
        try require(identified("menu-bar-quota-picker", in: dashboard).exists
                    && identified("claude-menu-bar-quota-picker", in: dashboard).exists,
                    "Display must expose both provider quota selections")
        let historyAuto = identified("claude-auto-quota-selection", in: dashboard)
        try require([historyAuto.label, historyAuto.title, historyAuto.value as? String ?? ""]
            .contains { $0.contains("History") && $0.contains("Weekly") },
                    "Dashboard must explain the separate historical Auto rule")
        let claudeHistoryPicker = try picker(id: "claude-menu-bar-quota-picker", label: "Menu bar quota",
                                             values: ["Auto"], in: dashboard)
        try choose("Claude · 5h · History", in: claudeHistoryPicker, container: dashboard)
        try waitUntil("A manual historical five-hour choice must reach the native item") {
            try self.providerStatusItem("combined").label.contains("5h: last remaining 60%")
        }
        try choose("Auto", in: claudeHistoryPicker, container: dashboard)
        try waitUntil("Historical Auto must restore the shared weekly record") {
            try self.providerStatusItem("combined").label.contains("Weekly: last remaining 75%")
        }
        XCTAssertEqual(try providerRequestCounts(), historyCounts,
                       "Historical selection and rendering must not read either provider")
        try selectPage(.providers, in: dashboard)
        try fixture.setClaudeLocalCacheExpired(false)
        try setProviderMenuMode("both", in: dashboard)
        try setClaudeCLIUsageEnabled(true, in: dashboard)
        popover = try openProviderPopover(service: "claude", marker: "provider-quota-sections")
        // Re-enabling does not bypass the minimum automatic interval. This
        // presentation check explicitly requests the new CLI report it needs.
        try clickClaudeReadOnce(in: popover)
        try waitForProviderCards(in: popover, codex: true)

        dashboard = try openDashboard(from: popover)
        try selectPage(.providers, in: dashboard)
        let disabledCodexCount = try fixture.requestCount()
        try setProviderEnabled("codex", enabled: false, in: dashboard)
        _ = try providerStatusItems(expected: ["claude"])
        popover = try openProviderPopover(service: "claude", marker: "claude-quota-section")
        try waitForProviderCards(in: popover, codex: false)
        try require(!identified("provider-codex-quota-fiveHour", in: popover).exists
                    && !identified("provider-codex-quota-weekly", in: popover).exists
                    && !identified("provider-codex-refresh", in: popover).exists
                    && !identified("quota-popover-header", in: popover).exists,
                    "Disabling Codex must leave a Claude-only quota panel")
        try captureProviderPopover(popover, marker: "claude-quota-section", named: "providers-claude-only-en.png")
        dashboard = try openDashboard(from: popover)
        try selectPage(.usage, in: dashboard)
        try require(identified("providers-disabled", in: dashboard).exists
                    && !identified("token-usage-page", in: dashboard).exists,
                    "The Codex-only Token page must not load when Codex monitoring is off")
        XCTAssertEqual(try fixture.tokenUsageRequestCount(), fixture.selfCheckTokenUsage)
        XCTAssertEqual(try fixture.requestCount(), disabledCodexCount)

        try selectPage(.providers, in: dashboard)

        // 4.1.0: with the CLI option off, Claude Code's own usage cache is the
        // shown source. Model limits remain in Dashboard while the popover's
        // persistent Fable option starts off.
        let cliReadsBeforeOff = try fixture.claudeUsageRequestCount()
        try setClaudeCLIUsageEnabled(false, in: dashboard)
        try waitUntil("Turning the CLI option off must select the local usage cache") {
            let current = self.identified("claude-sources-current", in: dashboard)
            return current.exists && [current.label, current.title, current.value as? String ?? ""]
                .contains { $0.contains("Claude Code local cache") }
        }
        try require(elementText(identified("claude-health-data-state", in: dashboard)).contains("Cached report"),
                    "A parsed but old local report must remain visibly cached in source health")
        try require(identified("claude-quota-checked", in: dashboard).waitForExistence(timeout: 5)
                    && identified("claude-health-report-time", in: dashboard).exists,
                    "A local check and the original report time must remain separate")
        popover = try openProviderPopover(service: "claude", marker: "claude-quota-section")
        try waitUntil("The cached Claude windows did not appear", timeout: 10) {
            self.identified("claude-quota-fiveHour", in: popover).exists
                && self.identified("claude-quota-weekly", in: popover).exists
        }
        try assertProviderMetric("claude-quota-fiveHour", percent: "60%", in: popover)
        try assertProviderMetric("claude-quota-weekly", percent: "75%", in: popover)
        try exerciseFablePopoverToggle(
            in: popover, marker: "claude-quota-section", nativeServices: ["claude"], historical: false,
            enabledScreenshot: "providers-local-cache-en.png"
        )
        try captureProviderPopover(popover, marker: "claude-quota-section", named: "providers-local-cache-fable-off-en.png")
        XCTAssertEqual(try fixture.claudeUsageRequestCount(), cliReadsBeforeOff,
                       "Reading the local usage cache must never launch the CLI")
        dashboard = try openDashboard(from: popover)
        try selectPage(.overview, in: dashboard)
        try assertProviderMetric("claude-model-limit-claude.model.fable", percent: "70%", in: dashboard)
        try require(!identified("claude-popover-shows-fable", in: dashboard).exists,
                    "The Fable display option must be confined to the menu popover")
        XCTAssertEqual(try fixture.preference("claude.popoverShowsFable.v1") as? Bool, false,
                       "Dashboard must show Fable while the popover option is off")
        try selectPage(.providers, in: dashboard)
        popover = try openProviderPopover(service: "claude", marker: "claude-quota-section")
        try require(!identified("claude-model-limit-claude.model.fable", in: popover).exists,
                    "Reopening must preserve the saved off choice")

        // 4.1.2: expiry changes presentation only. The original source time and
        // percentages remain visible as history, never as selectable current quota.
        let priorTimeElement = identified("claude-source-time", in: popover)
        let priorSourceTime = [priorTimeElement.label, priorTimeElement.title, priorTimeElement.value as? String ?? ""]
            .first { $0.contains("Claude Code fetched:") } ?? ""
        try require(!priorSourceTime.isEmpty, "The source timestamp must be visible before expiry")
        try fixture.setClaudeLocalCacheExpired(true)
        try uniqueIdentified("claude-refresh", in: popover).click()
        try waitUntil("The expired Claude report must remain visible as history", timeout: 25) {
            self.identified("claude-quota-history", in: popover).exists
                && self.identified("claude-history-fiveHour", in: popover).exists
                && !self.identified("claude-quota-fiveHour", in: popover).exists
                && !self.identified("claude-quota-weekly", in: popover).exists
        }
        try assertProviderMetric("claude-history-fiveHour", percent: "60%", in: popover)
        try assertProviderMetric("claude-history-weekly", percent: "75%", in: popover)
        try exerciseFablePopoverToggle(
            in: popover, marker: "claude-quota-section", nativeServices: ["claude"], historical: true,
            enabledScreenshot: "providers-history-fable-en.png"
        )
        try require(identified("claude-history-current-unknown", in: popover).exists,
                    "Historical values must explicitly say current quota is unknown")
        let historyTimeElement = identified("claude-source-time", in: popover)
        try require([historyTimeElement.label, historyTimeElement.title, historyTimeElement.value as? String ?? ""]
            .contains { $0.contains(priorSourceTime) }, "Expiry must retain the original source time")
        try require(!identified("claude-menu-bar-quota-picker", in: popover).exists,
                    "Historical quota configuration belongs to Dashboard")
        let reportAge = identified("claude-source-age", in: popover)
        try require(reportAge.exists && [reportAge.label, reportAge.title, reportAge.value as? String ?? ""]
            .contains { $0.contains("Last report:") }, "The original report age must have its own line")
        try captureProviderPopover(popover, marker: "claude-quota-section", named: "providers-history-en.png")
        XCTAssertEqual(try fixture.claudeUsageRequestCount(), cliReadsBeforeOff)
        XCTAssertEqual(try fixture.requestCount(), disabledCodexCount)
        dashboard = try openDashboard(from: popover)
        try selectPage(.overview, in: dashboard)
        try require(identified("claude-quota-history", in: dashboard).waitForExistence(timeout: 5),
                    "Dashboard must share the same historical presentation")
        try assertProviderMetric("claude-history-model-claude.model.fable", percent: "70%", in: dashboard)
        XCTAssertEqual(try fixture.preference("claude.popoverShowsFable.v1") as? Bool, false,
                       "Dashboard history must retain Fable while the popover option is off")
        try capture(dashboard, named: "dashboard-providers-history-en.png")
        // Overview intentionally shares the provider section identifier. Leave
        // that page before the strict app-wide popover-closed precondition.
        try selectPage(.providers, in: dashboard)
        try require(elementText(identified("claude-health-data-state", in: dashboard))
            .contains("Last usage record — current quota unknown"),
                    "Source health must distinguish historical quota from current or merely cached values")
        popover = try openProviderPopover(service: "claude", marker: "claude-quota-section")
        try fixture.setClaudeLocalCacheExpired(false)
        try uniqueIdentified("claude-refresh", in: popover).click()
        try waitUntil("A usable report must replace history", timeout: 25) {
            self.identified("claude-quota-fiveHour", in: popover).exists
                && !self.identified("claude-quota-history", in: popover).exists
        }
        XCTAssertEqual(try fixture.claudeUsageRequestCount(), cliReadsBeforeOff)
        XCTAssertEqual(try fixture.requestCount(), disabledCodexCount)
        // The menu shortcut uses the fixed synthetic CLI exactly once while opt-in is off.
        let onceBefore = try fixture.claudeUsageRequestCount()
        let onceButton = try uniqueIdentified("claude-cli-read-once", in: popover)
        try require(identified("claude-cli-read-once-warning", in: popover).exists,
                    "The menu must show its quota-consumption warning beside the action")
        try reveal(onceButton, in: popover)
        try waitUntil("The single-read shortcut must become available after cleanup") { onceButton.isEnabled }
        onceButton.click()
        try waitUntil("The menu shortcut must finish one synthetic CLI read", timeout: 30) {
            try self.fixture.claudeUsageRequestCount() == onceBefore + 1
                && onceButton.isEnabled && self.identified("claude-cli-last-read", in: popover).exists
        }
        XCTAssertEqual(try fixture.preference("claude.cliUsageEnabled.v1") as? Bool, false)
        XCTAssertEqual(try fixture.requestCount(), disabledCodexCount)
        dashboard = try openDashboard(from: popover)
        try selectPage(.providers, in: dashboard)
        try exerciseSourceHealth(in: dashboard)
        let beforeRegularCLI = try fixture.claudeUsageRequestCount()
        try setClaudeCLIUsageEnabled(true, in: dashboard)
        try assertRecentReportSkipsAutomaticCLI(in: dashboard, expectedReads: beforeRegularCLI)
        try assertPassiveHealthReadDoesNotLaunchCLI(in: dashboard, automaticCLIEnabled: true)
        let beforeAllOff = try providerRequestCounts()
        try setProviderEnabled("claude", enabled: false, in: dashboard)
        _ = try providerStatusItems(expected: ["codex"], neutral: true)
        // Start from another page so the button must actually navigate to
        // Services, rather than passing because that page was already open.
        try selectPage(.display, in: dashboard)
        try require(!identified("provider-settings-page", in: dashboard).exists,
                    "The settings-entry precondition must be a different Dashboard page")
        popover = try openProviderPopover(service: "codex", marker: "providers-disabled", neutral: true)
        try require(!identified("claude-quota-fiveHour", in: popover).exists
                    && !identified("claude-quota-weekly", in: popover).exists
                    && !identified("claude-refresh", in: popover).exists
                    && !identified("provider-codex-quota-fiveHour", in: popover).exists
                    && !identified("provider-codex-quota-weekly", in: popover).exists
                    && !identified("quota-popover-header", in: popover).exists,
                    "Both-off state must expose settings rather than old provider data")
        try captureProviderPopover(popover, marker: "providers-disabled", named: "providers-disabled-en.png")
        XCTAssertEqual(try providerRequestCounts(), beforeAllOff)
        try disabledProviderSettingsButton(in: popover).click()
        try waitUntil("Choosing Services must close the neutral popover") {
            !self.identified("providers-disabled", in: self.application).exists
        }
        dashboard = try dashboardWindow()
        try require(identified("provider-settings-page", in: dashboard).waitForExistence(timeout: 5),
                    "The neutral state must keep Services settings reachable")
        XCTAssertEqual(try providerRequestCounts(), beforeAllOff,
                       "Opening Services while both monitors are off must not request either provider")
        dashboard = try exerciseApplicationSettingsShortcut(in: dashboard)
        let beforeReenable = try fixture.requestCount()
        let claudeBeforeReenable = try fixture.claudeUsageRequestCount()
        try setProviderEnabled("codex", enabled: true, in: dashboard)
        try waitForRequestCompletion(after: beforeReenable, delta: 1)
        _ = try providerStatusItems(expected: ["codex"])
        XCTAssertEqual(try fixture.claudeUsageRequestCount(), claudeBeforeReenable)
        XCTAssertEqual(try fixture.preferenceSnapshot(keys: [
            "menuBarQuotaSelection.v2", "primaryProvider.v1", "menuBarServiceMode.v1"
        ]), savedChoices, "Disabling and reenabling must preserve both raw presentation choices and Codex quota selection")
        XCTAssertEqual(try selectedQuotaPreference(), savedCodexSelection)
        XCTAssertEqual(try ownedApplicationPID(), applicationPID)
        XCTAssertEqual(try fixture.preference("claude.cliUsageEnabled.v1") as? Bool, true,
                       "The smoke must leave the synthetic CLI opt-in on, as seeded")
        try fixture.assertSafePreferences()
        try quitNormally()
        try fixture.writeReport("providers-result.json", fields: [
            "scenario": "providers", "completed": true, "language": "en",
            "historicalNativeRingSelectionVerified": true, "quotaPickersOnlyInDisplay": true,
            "menuSingleCLIFakeReadVerified": true, "reportAgeSeparateLineVerified": true,
            "defaultCodexOnlyVerified": true, "defaultClaudeUsageRequests": 0,
            "singlePrimaryProviderSwitchVerified": true, "twoNativeStatusItemsVerified": true,
            "compactCombinedNativeItemVerified": true, "compactNativeWidth": Double(compactWidth),
            "compactBothBrandsInAccessibilityLabelVerified": true, "compactBothMouseButtonsVerified": true,
            "compactBothRingRegionsVerified": true, "compactFreshReopenPreservesRequestsAndCache": true,
            "compactToSeparateItemsVerified": true,
            "distinctNativeProviderBrandsVerified": true, "sharedPopoverBothServicesVerified": true,
            "bothMouseButtonsBothItemsVerified": true, "freshReopenDoesNotFetch": true,
            "initialViewportThreeQuotaRowsVerified": true, "twoWindowProviderTopViewportFourRowsVerified": true,
            "claudeFailurePreservesCodexAndCache": true, "claudeManualFailureAttempts": 1,
            "claudeOnlyAfterCodexDisableVerified": true, "codexDisabledTokenPageDoesNotRead": true,
            "allOffNeutralSettingsEntryVerified": true, "reenablePreservesSelections": true,
            "sameApplicationProcess": true, "productionAUTUnmodified": true,
            "onlyFixedSyntheticClaudeUsed": true, "statuslineInstallAttempted": false,
            "expiredClaudeHistoryVerified": true, "historyDoesNotBecomeCurrentQuota": true,
            "historyPreservesSourceTimeAndRequestCounts": true, "usableReportReplacesHistory": true,
            "fablePopoverDefaultOffVerified": true, "fablePopoverBooleanPersistenceVerified": true,
            "fableRepeatedToggleSameOpenPopoverVerified": true,
            "fableToggleMixedAndClaudeOnlyCurrentAndHistoryVerified": true,
            "fableTogglePreservesNativeItemsRequestsAndCaches": true,
            "fableCurrentSegmentedMeterPixelsVerified": true, "fableDashboardWhilePopoverOffVerified": true,
            "sourceHealthCurrentLocalReportVerified": true,
            "sourceHealthDisabledCachedAndHistoricalStatesVerified": true,
            "sourceHealthPassiveReadWithoutCLIInBothAutomaticModes": true,
            "sourceHealthSingleCLIErrorPreservesCurrentLocalReport": true,
            "sourceHealthDiagnosticResultAndTimestampVerified": true,
            "sourceHealthSetupCLIAndPopoverNavigationVerified": true,
            "sourceHealthBrowsingPreservesRequestsAndCaches": true,
            "sourceHealthEnglishDarkAndChineseLightCaptured": true,
            "statuslinePreviewDisabledOutsideApplicationsVerified": true,
            "statuslineInstallRequirementEnglishDarkAndChineseLightCaptured": true,
            "recentLocalReportSkipsAutomaticAndRegularCLI": true,
            "explicitCLIReadWithRecentLocalReportVerified": true,
            "applicationSettingsShortcutClosedOpenAndMinimizedVerified": true,
            "applicationSettingsShortcutReusesWindowAndPreservesPage": true,
            "applicationSettingsShortcutPreservesProviderRequestCounts": true,
            "authenticationUIOperated": false, "realAccountDataUsed": false,
            "keyboardAcceptance": "application-settings-shortcut-only",
            "generalKeyboardNavigationAcceptance": "not-tested", "spacesAndFullscreenAcceptance": "not-tested",
            "rawTestResultsUploaded": false
        ])
    }

    /// SwiftUI can propagate the disabled-state container identifier onto its
    /// button on macOS 15. Select the actual visible, localized native action
    /// within this known popover, never a decorative container or a fallback click.
    private func disabledProviderSettingsButton(in popover: XCUIElement) throws -> XCUIElement {
        try require(fixture.scenario == "providers"
                    && (try fixture.preference("codexMonitoringEnabled.v1") as? Bool) == false
                    && (try fixture.preference("claudeMonitoringEnabled.v1") as? Bool) == false,
                    "The settings-entry query is limited to the synthetic both-disabled state")
        let owned = try currentProviderPopover(marker: "providers-disabled")
        try require(owned.frame == popover.frame, "The settings action must belong to the known neutral popover")
        let title = language.openProviderSettings
        let query = popover.buttons.matching(NSPredicate(format: "label == %@ OR title == %@", title, title))
        let appeared = query.firstMatch.waitForExistence(timeout: 5)
        let count = query.count
        let observations: [[String: Any]] = (0..<min(count, 4)).map { index in
            let element = query.element(boundBy: index)
            guard element.exists else { return ["stillExists": false] }
            let frame = element.frame
            let finite = [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite)
            let identifierClass: String = switch element.identifier {
            case "providers-open-settings": "action"
            case "providers-disabled": "disabled-state"
            case "": "empty"
            default: "other"
            }
            return ["stillExists": true, "role": element.elementType.rawValue,
                    "enabled": element.isEnabled, "hittable": element.isHittable,
                    "insideOwnedPopover": finite && !frame.isEmpty && popover.frame.contains(frame),
                    "labelMatchesCaption": element.label == title, "titleMatchesCaption": element.title == title,
                    "identifierClass": identifierClass]
        }
        try fixture.writeReport("providers-settings-entry.json", fields: [
            "scenario": "providers", "selectionMethod": "exact-localized-native-button-in-neutral-popover",
            "requestedIdentifierCount": popover.descendants(matching: .any).matching(identifier: "providers-open-settings").count,
            "disabledStateIdentifierCount": popover.descendants(matching: .any).matching(identifier: "providers-disabled").count,
            "exactCaptionButtonCount": count, "sampledCandidates": observations, "samplesTruncated": count > 4,
            "rawAXTextIncluded": false, "globalCoordinatesIncluded": false
        ])
        try require(appeared && count == 1, "The neutral popover must expose exactly one native Choose Services action")
        let button = query.element(boundBy: 0)
        let frame = button.frame
        try require(button.elementType == .button && button.isEnabled && button.isHittable
                    && [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite)
                    && !frame.isEmpty && popover.frame.contains(frame),
                    "The exact localized settings action must be enabled, clickable and inside its own popover")
        return button
    }

    private func providerRequestCounts() throws -> [Int] {
        [try fixture.requestCount(), try fixture.claudeUsageRequestCount()]
    }

    /// Exercise the application-level command on the unmodified App. Both
    /// providers are deliberately disabled so window activation cannot be
    /// confused with a provider freshness-triggered request.
    private func exerciseApplicationSettingsShortcut(in dashboard: XCUIElement) throws -> XCUIElement {
        try require(fixture.scenario == "providers"
                    && !fixture.readOnlyFocusProbeEnabled
                    && (try fixture.preference("codexMonitoringEnabled.v1") as? Bool) == false
                    && (try fixture.preference("claudeMonitoringEnabled.v1") as? Bool) == false,
                    "Settings shortcut evidence requires the unmodified, both-disabled App")
        let counts = try providerRequestCounts()
        let tokenReads = try fixture.tokenUsageRequestCount()
        let cache = try fixture.cacheFingerprint()
        let originalFrame = dashboard.frame
        let originalWindow = try ownedWindowNumber(dashboard)
        try require(identified("provider-settings-page", in: dashboard).exists,
                    "The existing Services page must be retained by Settings navigation")

        func assertDashboard() throws -> XCUIElement {
            let shown = try dashboardWindow()
            try require(identified("provider-settings-page", in: shown).waitForExistence(timeout: 5),
                        "The Settings command must preserve the selected Services page")
            try require(application.windows.matching(NSPredicate(
                format: "label CONTAINS 'Settings' OR title CONTAINS 'Settings'"
            )).count == 0, "Settings navigation must not create an empty Settings window")
            XCTAssertEqual(shown.frame, originalFrame, "The command must preserve Dashboard placement and size")
            XCTAssertEqual(try providerRequestCounts(), counts)
            XCTAssertEqual(try fixture.tokenUsageRequestCount(), tokenReads)
            XCTAssertEqual(try fixture.cacheFingerprint(), cache)
            return shown
        }

        application.activate()
        for _ in 0..<3 {
            application.typeKey(",", modifierFlags: .command)
            XCTAssertEqual(try ownedWindowNumber(assertDashboard()), originalWindow,
                           "Repeated Settings commands must reuse the existing native window")
        }
        _ = try openProviderPopover(service: "codex", marker: "providers-disabled", neutral: true)
        application.typeKey(",", modifierFlags: .command)
        try waitUntil("The application Settings command must also dismiss an open popover") {
            !self.identified("providers-disabled", in: self.application).exists
        }
        XCTAssertEqual(try ownedWindowNumber(assertDashboard()), originalWindow)

        // Minimize using the actual native Window command, then reopen using
        // the application Settings command rather than a mouse workaround.
        application.typeKey("m", modifierFlags: .command)
        try waitUntil("Dashboard must be minimized before testing its Settings recovery") {
            try !self.isOwnedWindowOnScreen(originalWindow)
        }
        application.typeKey(",", modifierFlags: .command)
        let restored = try assertDashboard()
        XCTAssertEqual(try ownedWindowNumber(restored), originalWindow,
                       "Settings must restore the same minimized window")

        application.typeKey("w", modifierFlags: .command)
        try waitUntil("Dashboard must be closed before testing the application-level shortcut") {
            try !self.isOwnedWindowOnScreen(originalWindow)
                && self.application.windows.matching(NSPredicate(
                    format: "label == 'Codex94' OR title == 'Codex94'"
                )).count == 0
        }
        try require(!identified("providers-disabled", in: application).exists
                    && !identified("floating-quota-content", in: application).exists,
                    "The closed-window command must not depend on a popover or floating window")
        application.activate()
        application.typeKey(",", modifierFlags: .command)
        return try assertDashboard()
    }

    private func isOwnedWindowOnScreen(_ number: Int) throws -> Bool {
        let pid = try ownedApplicationPID()
        guard let values = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] else {
            throw UITestFailure("The Settings check requires an observable native window list")
        }
        return values.contains {
            ($0[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid
                && ($0[kCGWindowNumber as String] as? NSNumber)?.intValue == number
        }
    }

    private func clickClaudeReadOnce(in surface: XCUIElement) throws {
        let button = try uniqueIdentified("claude-cli-read-once", in: surface)
        try reveal(button, in: surface)
        try waitUntil("The explicit Claude action must wait for any existing read or cleanup", timeout: 30) {
            button.isEnabled && button.isHittable
        }
        button.click()
    }

    private func assertRecentReportSkipsAutomaticCLI(in dashboard: XCUIElement, expectedReads: Int) throws {
        try require((try fixture.preference("claude.cliUsageEnabled.v1") as? Bool) == true,
                    "The recent-report skip must be exercised with automatic CLI enabled")
        try require(elementText(identified("claude-health-data-state", in: dashboard)).contains("Recent report")
                    && elementText(identified("claude-sources-current", in: dashboard)).contains("Claude Code local cache"),
                    "This check requires the freshly reported local source")
        let before = try providerRequestCounts()
        XCTAssertEqual(before[1], expectedReads, "Enabling automatic CLI must not read over a recent local report")
        let popover = try openProviderPopover(service: "claude", marker: "claude-quota-section")
        try uniqueIdentified("claude-refresh", in: popover).click()
        let deadline = Date().addingTimeInterval(1)
        repeat {
            XCTAssertEqual(try providerRequestCounts(), before,
                           "Opening and normally refreshing recent Claude data must skip CLI")
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        } while Date() < deadline
        try clickClaudeReadOnce(in: popover)
        try waitUntil("An explicit CLI read must run once even with a recent local report", timeout: 30) {
            try self.fixture.claudeUsageRequestCount() == expectedReads + 1
                && self.identified("claude-cli-read-once", in: popover).isEnabled
                && self.identified("claude-cli-last-read", in: popover).exists
        }
        XCTAssertEqual(try fixture.requestCount(), before[0])
        XCTAssertEqual(try fixture.preference("claude.cliUsageEnabled.v1") as? Bool, true)
        _ = try openDashboard(from: popover)
    }

    private func setProviderEnabled(_ service: String, enabled: Bool, in dashboard: XCUIElement) throws {
        try require(fixture.scenario == "providers" && ["codex", "claude"].contains(service), "Unknown provider toggle")
        let key = service + "MonitoringEnabled.v1"
        try require((try fixture.preference(key) as? Bool) != enabled, "The toggle precondition must differ from its target")
        let toggle = try uniqueIdentified("provider-" + service + "-enabled", in: dashboard)
        try clickProviderToggle(toggle, in: dashboard)
        try waitUntil("The monitoring toggle did not persist") {
            try self.fixture.preference(key) as? Bool == enabled
        }
    }

    private func setClaudeCLIUsageEnabled(_ enabled: Bool, in dashboard: XCUIElement) throws {
        try require(fixture.scenario == "providers", "The CLI option toggle belongs to the Providers scenario")
        let key = "claude.cliUsageEnabled.v1"
        try require((try fixture.preference(key) as? Bool) != enabled, "The toggle precondition must differ from its target")
        let toggle = try uniqueIdentified("claude-cli-usage-enabled", in: dashboard)
        try clickProviderToggle(toggle, in: dashboard)
        try waitUntil("The CLI option did not persist") {
            try self.fixture.preference(key) as? Bool == enabled
        }
    }

    private func clickProviderToggle(_ toggle: XCUIElement, in dashboard: XCUIElement) throws {
        try revealProviderElement(toggle, in: dashboard)
        let frame = toggle.frame
        try require(toggle.elementType == .checkBox && toggle.isEnabled && toggle.isHittable
                    && providerElementIsFullyVisible(toggle, in: dashboard) && toggle.frame == frame,
                    "The exact Services checkbox must remain fully visible at its stable click position")
        // A partially clipped checkbox may still report isHittable. Click once
        // at the verified native control's center, after bounded positioning.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
    }

    /// Exercise the production health view using only the registered local
    /// cache and fake CLI. The synthetic timestamp advances once, after the
    /// earlier fixed-date history checks have finished.
    private func exerciseSourceHealth(in dashboard: XCUIElement) throws {
        try require(fixture.scenario == "providers" && language == .english,
                    "Source health requires the English Providers fixture")
        try require((try fixture.preference("claude.cliUsageEnabled.v1") as? Bool) == false,
                    "The first health check must keep automatic CLI reads off")
        let originalThemeName = try XCTUnwrap(fixture.preference("theme") as? String)
        let originalTheme = try XCTUnwrap(UITheme(rawValue: originalThemeName))
        try fixture.setClaudeLocalCacheExpired(false, refreshReportedAt: true)
        try assertPassiveHealthReadDoesNotLaunchCLI(in: dashboard, automaticCLIEnabled: false)
        try waitUntil("A fresh local report must be shown separately from the last CLI result") {
            let state = self.identified("claude-health-data-state", in: dashboard)
            let source = self.identified("claude-sources-current", in: dashboard)
            return state.exists && source.exists
                && self.elementText(state).contains("Recent report")
                && self.elementText(source).contains("Claude Code local cache")
        }

        let beforeFailure = try providerRequestCounts()
        let quotaCache = try fixture.cacheFingerprint()
        let claudeCache = try fixture.claudeCacheFingerprint()
        try fixture.setClaudeMode("error")
        let once = try uniqueIdentified("claude-cli-read-once", in: dashboard)
        try reveal(once, in: dashboard)
        try require(once.isEnabled && once.isHittable,
                    "The explicit CLI action must be available after previous cleanup")
        once.click()
        try waitUntil("The health view must show one completed failed CLI attempt", timeout: 30) {
            try self.fixture.claudeUsageRequestCount() == beforeFailure[1] + 1
                && once.isEnabled
                && self.identified("claude-health-cli-issue", in: dashboard).exists
                && self.identified("claude-health-diagnostic-phase", in: dashboard).exists
        }
        try require(elementText(identified("claude-health-data-state", in: dashboard)).contains("Recent report")
                    && elementText(identified("claude-sources-current", in: dashboard)).contains("Claude Code local cache"),
                    "A failed CLI attempt must not replace a current accepted local report with an error state")
        XCTAssertEqual(try providerRequestCounts(), [beforeFailure[0], beforeFailure[1] + 1])
        XCTAssertEqual(try fixture.preference("claude.cliUsageEnabled.v1") as? Bool, false)
        XCTAssertEqual(try fixture.cacheFingerprint(), quotaCache)
        XCTAssertEqual(try fixture.claudeCacheFingerprint(), claudeCache)

        let beforeBrowsing = try providerRequestCounts()
        try exerciseSourceHealthNavigation(in: dashboard)
        try selectPage(.display, in: dashboard)
        try setTheme(.terminalDark, in: dashboard)
        try selectPage(.providers, in: dashboard)
        try captureSourceHealth(in: dashboard, named: "providers-health-current-error-en-dark.png")
        try captureStatuslineInstallRequirement(
            in: dashboard, named: "providers-statusline-install-required-en-dark.png")

        let diagnostics = try uniqueIdentified("claude-health-open-diagnostics", in: dashboard)
        try reveal(diagnostics, in: dashboard)
        try require(diagnostics.isEnabled && diagnostics.isHittable,
                    "Source health must offer a native diagnostics action")
        diagnostics.click()
        try require(identified("diagnostics-text", in: dashboard).waitForExistence(timeout: 5),
                    "The health diagnostics action must navigate to the existing diagnostics page")
        try require(identified("claude-diagnostics-last-read-completed-at", in: dashboard).exists,
                    "Detailed diagnostics must show the matching attempt's completion time")
        try waitUntil("The exported diagnostic must describe the same completed CLI failure") {
            let text = self.elementText(self.identified("diagnostics-text", in: dashboard))
            return text.contains("claudeCLIResult: failure")
                && text.contains("claudeCLIIssue: loginRequired")
                && text.contains("claudeCLIUsageSent: true")
                && text.contains("claudeCLITerminalReceived: true")
                && text.range(of: #"claudeCLIReadAt: [0-9]{4}-"#, options: .regularExpression) != nil
                && text.range(of: #"claudeCLIDurationMs: [0-9]+"#, options: .regularExpression) != nil
        }
        // Inspect existing redacted text in memory only. No clipboard action,
        // raw diagnostic screenshot, or raw text is included in artifacts.
        let diagnosticText = elementText(identified("diagnostics-text", in: dashboard))
        try require(!diagnosticText.contains("readID:") && !diagnosticText.contains("generation:"),
                    "Internal diagnostic correlation values must not be exported")

        try selectPage(.display, in: dashboard)
        try setLanguage(.simplifiedChinese, in: dashboard)
        try setTheme(.terminalLight, in: dashboard)
        try selectPage(.providers, in: dashboard)
        try captureSourceHealth(in: dashboard, named: "providers-health-current-error-zh-Hans-light.png")
        try captureStatuslineInstallRequirement(
            in: dashboard, named: "providers-statusline-install-required-zh-Hans-light.png")
        try selectPage(.display, in: dashboard)
        try setLanguage(.english, in: dashboard)
        try setTheme(originalTheme, in: dashboard)
        try selectPage(.providers, in: dashboard)
        XCTAssertEqual(try providerRequestCounts(), beforeBrowsing,
                       "Health navigation, localization and theme rendering must not request either provider")
        XCTAssertEqual(try fixture.cacheFingerprint(), quotaCache)
        XCTAssertEqual(try fixture.claudeCacheFingerprint(), claudeCache)
        try fixture.setClaudeMode("normal")
    }

    private func exerciseSourceHealthNavigation(in dashboard: XCUIElement) throws {
        let before = try providerRequestCounts()
        let quotaCache = try fixture.cacheFingerprint()
        let claudeCache = try fixture.claudeCacheFingerprint()
        let preferenceKeys = [
            "claude.cliUsageEnabled.v1", "codexMonitoringEnabled.v1", "claudeMonitoringEnabled.v1",
            "menuBarServiceMode.v1", "primaryProvider.v1", "claude.popoverShowsFable.v1"
        ]
        let preferences = try fixture.preferenceSnapshot(keys: preferenceKeys)
        func assertUnchanged() throws {
            let deadline = Date().addingTimeInterval(0.35)
            repeat {
                XCTAssertEqual(try providerRequestCounts(), before,
                               "Source health navigation must not request Codex or launch the fake Claude CLI")
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            } while Date() < deadline
            XCTAssertEqual(try fixture.cacheFingerprint(), quotaCache)
            XCTAssertEqual(try fixture.claudeCacheFingerprint(), claudeCache)
            XCTAssertEqual(try fixture.preferenceSnapshot(keys: preferenceKeys), preferences)
        }

        for (actionID, targetID) in [
            ("claude-health-review-statusline", "claude-setup-preview"),
            ("claude-health-review-cli", "claude-cli-usage-enabled")
        ] {
            let action = try uniqueIdentified(actionID, in: dashboard)
            try revealProviderElement(action, in: dashboard)
            try require(action.isEnabled && action.isHittable,
                        "The source health navigation action must be an available native button")
            let target = try uniqueIdentified(targetID, in: dashboard)
            let previousFrame = target.frame
            action.click()
            // Do not reveal the destination here: the production action itself
            // must scroll its existing section into the Services viewport.
            try waitUntil("The health action must scroll to its existing settings control") {
                target.isHittable && target.frame != previousFrame
                    && self.providerElementIsFullyVisible(target, in: dashboard)
            }
            try require(!identified("claude-setup-preview-sheet", in: dashboard).exists,
                        "Reviewing statusline settings must not begin an installation preview")
            try assertUnchanged()
        }

        let originalWindowNumber = try ownedWindowNumber(dashboard)
        try selectPage(.display, in: dashboard)
        try require(!identified("provider-settings-page", in: dashboard).exists,
                    "Source details must start from a different Dashboard page")
        let popover = try openProviderPopover(service: "claude", marker: "claude-quota-section")
        let details = try uniqueIdentified("claude-source-health-details", in: popover)
        try reveal(details, in: popover)
        try require(details.isEnabled && details.isHittable,
                    "The provider popover must expose its source-details action")
        details.click()
        try waitUntil("Opening source details must close the Claude popover") {
            !self.identified("claude-quota-section", in: self.application).exists
        }
        let destination = try dashboardWindow()
        try require(try ownedWindowNumber(destination) == originalWindowNumber,
                    "Source details must reuse the existing Dashboard window")
        try require(identified("provider-settings-page", in: destination).waitForExistence(timeout: 5)
                    && identified("claude-source-health", in: destination).exists,
                    "Source details must navigate to the existing Services health view")
        try assertUnchanged()
    }

    private func assertPassiveHealthReadDoesNotLaunchCLI(
        in dashboard: XCUIElement, automaticCLIEnabled: Bool
    ) throws {
        try require((try fixture.preference("claude.cliUsageEnabled.v1") as? Bool) == automaticCLIEnabled,
                    "The local-read action must be checked in the declared automatic mode")
        let before = try providerRequestCounts()
        let quotaCache = try fixture.cacheFingerprint()
        let claudeCache = try fixture.claudeCacheFingerprint()
        let reread = try uniqueIdentified("claude-reread-local", in: dashboard)
        try reveal(reread, in: dashboard)
        try require(reread.isEnabled && reread.isHittable,
                    "The passive-only action must be available while monitoring is enabled")
        reread.click()
        // A bounded observation catches accidental admission of a fake CLI
        // without making the test wait for the unrelated 30-minute schedule.
        let deadline = Date().addingTimeInterval(1)
        repeat {
            XCTAssertEqual(try providerRequestCounts(), before,
                           "Reading local reports must not launch CLI or request Codex, even with automatic CLI enabled")
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        } while Date() < deadline
        XCTAssertEqual(try fixture.preference("claude.cliUsageEnabled.v1") as? Bool, automaticCLIEnabled)
        XCTAssertEqual(try fixture.cacheFingerprint(), quotaCache)
        XCTAssertEqual(try fixture.claudeCacheFingerprint(), claudeCache)
    }

    private func captureSourceHealth(in dashboard: XCUIElement, named name: String) throws {
        try require(fixture.scenario == "providers"
                    && ["providers-health-current-error-en-dark.png", "providers-health-current-error-zh-Hans-light.png"].contains(name)
                    && identified("provider-settings-page", in: dashboard).exists
                    && !identified("copy-diagnostics", in: dashboard).exists
                    && !identified("connection-menu-bar-reset", in: dashboard).exists,
                    "Health images may contain only the registered Providers surface")
        let health = try uniqueIdentified("claude-source-health", in: dashboard)
        try revealProviderElement(health, in: dashboard)
        try require(health.exists && providerElementIsFullyVisible(health, in: dashboard)
                    && dashboard.frame.contains(health.frame),
                    "The complete source health card must fit inside its Services viewport and Dashboard window")
        try require(identified("claude-health-data-state", in: health).exists
                    && identified("claude-health-cli-issue", in: health).exists
                    && identified("claude-health-diagnostic-phase", in: health).exists,
                    "Health screenshots must contain both the accepted data state and failed-operation details")
        try fixture.writeArtifact(health.screenshot().pngRepresentation, named: name)
    }

    /// The smoke App runs from a build folder, never from an Applications
    /// folder, so a new statusline connection must be unavailable: the preview
    /// button is disabled and the localized requirement is shown below it.
    /// The only click lands on that button after it is proven disabled, to show
    /// that it is inert; no preview opens and no installation is attempted.
    private func captureStatuslineInstallRequirement(in dashboard: XCUIElement, named name: String) throws {
        let expected: [UILanguage: (name: String, text: String)] = [
            .english: (
                "providers-statusline-install-required-en-dark.png",
                "Install Codex94 as /Applications/Codex94.app or ~/Applications/Codex94.app first. "
                    + "The connection saves this app's location in your Claude Code settings."
            ),
            .simplifiedChinese: (
                "providers-statusline-install-required-zh-Hans-light.png",
                "请先将 Codex94 安装为 /Applications/Codex94.app 或 ~/Applications/Codex94.app。"
                    + "连接会把 Codex94 的位置写入 Claude Code 设置。"
            )
        ]
        let current = try XCTUnwrap(expected[language])
        let theme: UITheme = language == .english ? .terminalDark : .terminalLight
        try require(fixture.scenario == "providers" && current.name == name
                    && (try fixture.preference("theme") as? String) == theme.rawValue
                    && identified("provider-settings-page", in: dashboard).exists
                    && !identified("copy-diagnostics", in: dashboard).exists
                    && !identified("connection-menu-bar-reset", in: dashboard).exists,
                    "Statusline requirement images may contain only the registered Providers surface")
        let preview = try uniqueIdentified("claude-setup-preview", in: dashboard)
        let requirement = try uniqueIdentified("claude-setup-install-required", in: dashboard)
        try require(!preview.isEnabled,
                    "Outside an Applications folder the statusline install preview must be disabled")
        try require(elementText(requirement).contains(current.text),
                    "The statusline requirement must be shown in the selected application language")
        try require(!identified("claude-setup-installed", in: dashboard).exists
                    && !identified("claude-setup-remove", in: dashboard).exists
                    && !identified("claude-setup-issue", in: dashboard).exists
                    && !identified("claude-setup-preview-sheet", in: dashboard).exists,
                    "The synthetic Providers fixture must not present an installed, failed or previewed statusline connection")

        // The button is above its requirement. Reveal it first, then the text:
        // the second step can only scroll the pair further into the viewport.
        try revealProviderElement(preview, in: dashboard)
        try revealProviderElement(requirement, in: dashboard)
        let buttonFrame = preview.frame
        let textFrame = requirement.frame
        let windowFrame = dashboard.frame
        let viewport = identified("provider-settings-page", in: dashboard).frame.intersection(windowFrame)
        try require(buttonFrame.width > 0 && buttonFrame.height > 0 && textFrame.width > 0
                    && viewport.contains(buttonFrame) && viewport.contains(textFrame),
                    "The disabled preview and its requirement must be fully visible together")
        try require(textFrame.minY >= buttonFrame.maxY && textFrame.height >= 10,
                    "The statusline requirement must be laid out below the preview button without overlap")

        let region = buttonFrame.union(textFrame).insetBy(dx: -8, dy: -8).intersection(viewport)
        try require([region.minX, region.minY, region.width, region.height].allSatisfy(\.isFinite)
                    && region.width >= textFrame.width && region.height >= buttonFrame.union(textFrame).height
                    && windowFrame.width > 0 && windowFrame.height > 0,
                    "The statusline requirement region must lie inside the Services viewport")
        guard let source = CGImageSourceCreateWithData(dashboard.screenshot().pngRepresentation as CFData, nil),
              let window = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw UITestFailure("Could not decode the synthetic Dashboard screenshot")
        }
        // Screenshots use pixels and accessibility frames use points; both have a top-left origin.
        let scaleX = CGFloat(window.width) / windowFrame.width
        let scaleY = CGFloat(window.height) / windowFrame.height
        try require(scaleX >= 1 && scaleY >= 1 && abs(scaleX - scaleY) < 0.05,
                    "The Dashboard screenshot must use one uniform display scale")
        let pixels = CGRect(
            x: (region.minX - windowFrame.minX) * scaleX, y: (region.minY - windowFrame.minY) * scaleY,
            width: region.width * scaleX, height: region.height * scaleY
        ).integral.intersection(CGRect(x: 0, y: 0, width: window.width, height: window.height))
        let encoded = NSMutableData()
        guard pixels.width >= 1, pixels.height >= 1,
              let cropped = window.cropping(to: pixels),
              let destination = CGImageDestinationCreateWithData(encoded, "public.png" as CFString, 1, nil) else {
            throw UITestFailure("Could not crop the synthetic statusline requirement image")
        }
        CGImageDestinationAddImage(destination, cropped, nil)
        try require(CGImageDestinationFinalize(destination) && encoded.length > 0,
                    "Could not encode the synthetic statusline requirement image")
        try fixture.writeArtifact(encoded as Data, named: name)

        // After the evidence is written, a click on the disabled control must
        // neither open the preview nor report an operation result.
        preview.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        try require(!identified("claude-setup-preview-sheet", in: dashboard).exists
                    && !identified("claude-setup-issue", in: dashboard).exists
                    && !identified("claude-setup-saved", in: dashboard).exists
                    && !preview.isEnabled && requirement.exists,
                    "A disabled statusline preview must not start an installation preview")
    }

    private func providerElementIsFullyVisible(_ element: XCUIElement, in dashboard: XCUIElement) -> Bool {
        let page = identified("provider-settings-page", in: dashboard)
        guard page.exists && element.exists else { return false }
        let frame = element.frame
        let viewport = page.frame.intersection(dashboard.frame)
        return [frame.minX, frame.minY, frame.width, frame.height,
                viewport.minX, viewport.minY, viewport.width, viewport.height].allSatisfy(\.isFinite)
            && frame.width > 0 && frame.height > 0 && viewport.contains(frame)
    }

    private func revealProviderElement(_ element: XCUIElement, in dashboard: XCUIElement) throws {
        let page = try uniqueIdentified("provider-settings-page", in: dashboard)
        try require(page.elementType == .scrollView,
                    "Source health evidence must scroll only its Services page")
        var previousFrame: CGRect?
        var previousViewport: CGRect?
        var stableSamples = 0
        let deadline = Date().addingTimeInterval(20)
        for _ in 0..<12 where Date() < deadline {
            let frame = element.frame
            let viewport = page.frame.intersection(dashboard.frame)
            try require([frame.minX, frame.minY, frame.width, frame.height,
                         viewport.minX, viewport.minY, viewport.width, viewport.height].allSatisfy(\.isFinite)
                        && frame.width > 0 && frame.height > 0 && viewport.width > 0 && viewport.height > 0,
                        "The Services component and viewport must expose finite visible geometry")
            try require(frame.width <= viewport.width && frame.height <= viewport.height,
                        "The complete Services component must fit its actual scroll viewport")
            if viewport.contains(frame) {
                stableSamples = previousFrame == frame && previousViewport == viewport ? stableSamples + 1 : 1
                if stableSamples >= 2 { return }
                previousFrame = frame
                previousViewport = viewport
            } else {
                stableSamples = 0
                previousFrame = nil
                previousViewport = nil
                // Position the entire card, not just one hittable child. As in
                // the token capture helper, AX screen coordinates start at top left.
                let margin = min(12, (viewport.height - frame.height) / 2)
                let delta = frame.maxY > viewport.maxY
                    ? -min(360, frame.maxY - viewport.maxY + margin)
                    : min(360, viewport.minY - frame.minY + margin)
                page.scroll(byDeltaX: 0, deltaY: delta)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        throw UITestFailure("The complete Services component must be fully visible at a stable position")
    }

    private func elementText(_ element: XCUIElement) -> String {
        [element.label, element.title, element.value as? String ?? ""].joined(separator: " ")
    }

    /// Exercise the real switch without dismissing or reopening the supplied
    /// popover. Hosted layout tests cover uncapped growth/shrinkage; this external
    /// scenario also covers mixed content that legitimately reaches the cap.
    private func exerciseFablePopoverToggle(
        in popover: XCUIElement, marker: String, nativeServices: Set<String>, historical: Bool,
        enabledScreenshot: String
    ) throws {
        let preferenceKey = "claude.popoverShowsFable.v1"
        let rowID = historical ? "claude-history-model-claude.model.fable" : "claude-model-limit-claude.model.fable"
        let sharedPrefix = historical ? "claude-history-" : "claude-quota-"
        try require((try fixture.preference(preferenceKey) as? Bool ?? false) == false,
                    "Each Fable presentation check must start with the saved option off")
        let modelRows = popover.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
            "claude-model-limit-", "claude-history-model-"
        ))
        try require(modelRows.count == 0, "The default popover must hide every model-scoped quota row")
        try assertProviderMetric(sharedPrefix + "fiveHour", percent: "60%", in: popover)
        try assertProviderMetric(sharedPrefix + "weekly", percent: "75%", in: popover)
        let sourceTime = try uniqueIdentified("claude-source-time", in: popover)
        let originalTime = [sourceTime.label, sourceTime.title, sourceTime.value as? String ?? ""]
        try require(originalTime.contains { $0.contains("Claude Code fetched:") },
                    "Fable toggle checks require the original synthetic local-cache source time")
        let originalRequests = try providerRequestCounts()
        let originalCodexCache = try fixture.cacheFingerprint()
        let originalClaudeCache = try fixture.claudeCacheFingerprint()
        let originalItems = try providerStatusItems(expected: nativeServices)
        let originalItemIDs = originalItems.mapValues(\.identifier)
        let originalItemWidths = originalItems.mapValues { $0.frame.width }
        let originalPopoverWidth = popover.frame.width
        let originalWindowNumber = try ownedWindowNumber(popover)

        for (index, enabled) in [true, false, true, false].enumerated() {
            let toggle = try uniqueIdentified("claude-popover-shows-fable", in: popover)
            try reveal(toggle, in: popover)
            // On macOS a scrolled-out switch can report isHittable at the
            // same screen location as another control in the fixed footer.
            let viewport = popover.scrollViews.firstMatch.frame.intersection(popover.frame)
            let toggleFrame = toggle.frame
            let firstQuota = identified(sharedPrefix + "fiveHour", in: popover)
            try require(toggle.isEnabled && toggle.isHittable && !toggleFrame.isEmpty
                        && viewport.contains(toggleFrame) && toggleFrame.maxY <= firstQuota.frame.minY,
                        "The Fable switch must stay inside the Claude header above the expandable rows")
            try require(try ownedWindowNumber(popover) == originalWindowNumber,
                        "Each Fable click must target the original native popover window")
            toggle.click()
            try waitUntil("The Fable option must persist and update the same open popover") {
                guard popover.exists, self.identified(marker, in: popover).exists,
                      let value = try self.fixture.preference(preferenceKey) as? NSNumber,
                      CFGetTypeID(value) == CFBooleanGetTypeID(), value.boolValue == enabled else { return false }
                return modelRows.count == (enabled ? 1 : 0)
                    && self.identified(rowID, in: popover).exists == enabled
            }
            // SwiftUI publishes rows before AppKit asynchronously synchronizes
            // the popover size. Wait for matching AX/CG geometry at the same ID.
            try waitUntil("Changing Fable visibility must preserve the original native popover window") {
                guard let owned = try? self.currentProviderPopover(marker: marker) else { return false }
                return (try? self.ownedWindowNumber(owned)) == originalWindowNumber
            }
            try require(abs(popover.frame.width - originalPopoverWidth) <= 1,
                        "Changing Fable visibility must preserve the popover width")
            let viewports = popover.scrollViews.allElementsBoundByIndex.filter {
                abs($0.frame.width - 500) <= 2 && $0.frame.height.isFinite
                    && $0.frame.height > 0 && $0.frame.height <= 482
            }
            try require(viewports.count == 1, "Fable changes must retain one quota viewport capped at 480pt")
            let items = try providerStatusItems(expected: nativeServices)
            XCTAssertEqual(items.mapValues(\.identifier), originalItemIDs,
                           "Fable visibility must preserve the same native provider identifiers")
            for service in nativeServices {
                let item = try XCTUnwrap(items[service])
                let width = try XCTUnwrap(originalItemWidths[service])
                XCTAssertEqual(item.frame.width, width, accuracy: 1,
                               "Fable visibility must not change native quota selection or status-item width")
            }
            try assertProviderMetric(sharedPrefix + "fiveHour", percent: "60%", in: popover)
            try assertProviderMetric(sharedPrefix + "weekly", percent: "75%", in: popover)
            let time = try uniqueIdentified("claude-source-time", in: popover)
            XCTAssertEqual([time.label, time.title, time.value as? String ?? ""], originalTime,
                           "The display option must preserve the original source timestamp")
            if historical {
                try require(identified("claude-history-current-unknown", in: popover).exists,
                            "Toggling historical Fable must retain the current-quota-unknown warning")
            }
            if enabled {
                try assertProviderMetric(rowID, percent: "70%", in: popover)
                let row = try uniqueIdentified(rowID, in: popover)
                try reveal(row, in: popover)
                if !historical {
                    // A percentage alone has too few accent pixels to pass;
                    // this verifies the synthetic 70% segmented meter's fill.
                    try assertColor("27C8FF", in: row, minimumPixels: 200)
                }
                if index == 0 {
                    try captureProviderPopover(popover, marker: marker, named: enabledScreenshot)
                }
            }
            XCTAssertEqual(try providerRequestCounts(), originalRequests,
                           "Fable display changes must not read either provider")
            XCTAssertEqual(try fixture.cacheFingerprint(), originalCodexCache,
                           "Fable display changes must not rewrite the Codex quota cache")
            XCTAssertEqual(try fixture.claudeCacheFingerprint(), originalClaudeCache,
                           "Fable display changes must not modify the synthetic Claude cache")
        }
    }

    private func setProviderMenuMode(_ mode: String, in dashboard: XCUIElement) throws {
        let titles = ["single": "One service", "compactBoth": "Compact rings", "both": "Both services"]
        guard let title = titles[mode] else { throw UITestFailure("Unknown provider status-item mode") }
        var lastFrame: CGRect = .zero
        var lastViewport: CGRect = .zero
        var candidateCount = 0
        var clicked = false
        func choice() throws -> XCUIElement {
            let group = try uniqueIdentified("provider-menu-bar-mode", in: dashboard)
            let candidates = group.descendants(matching: .any).matching(NSPredicate(
                format: "label == %@ OR title == %@", title, title
            )).allElementsBoundByIndex.filter { $0.elementType == .radioButton || $0.elementType == .button }
            candidateCount = candidates.count
            try require(candidates.count == 1, "The provider mode must have one native segmented choice")
            return candidates[0]
        }
        do {
            let scroll = try uniqueIdentified("provider-settings-page", in: dashboard)
            try require(scroll.elementType == .scrollView, "Provider mode navigation must use its own Settings scroll view")
            var previous: CGRect?
            var stable = 0
            var ready = false
            let deadline = Date().addingTimeInterval(20)
            for _ in 0..<18 where Date() < deadline {
                let control = try choice()
                let frame = control.frame
                let viewport = scroll.frame.intersection(dashboard.frame).insetBy(dx: 1, dy: 12)
                lastFrame = frame; lastViewport = viewport
                let finite = [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite)
                if finite && !frame.isEmpty && viewport.contains(frame) && control.isEnabled && control.isHittable {
                    stable = previous == frame ? stable + 1 : 1
                    previous = frame
                    if stable >= 2 { ready = true; break }
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                } else {
                    stable = 0; previous = nil
                    // AX uses top-left screen coordinates. Positive scroll moves
                    // back toward earlier settings; negative reveals later rows.
                    let delta: CGFloat = frame.minY < viewport.minY ? 240 : -240
                    scroll.scroll(byDeltaX: 0, deltaY: delta)
                }
            }
            try require(ready, "The mode control must be fully visible at a stable position")
            let control = try choice()
            try require(lastViewport.contains(control.frame) && control.frame == lastFrame && control.isHittable,
                        "The exact provider mode control moved before clicking")
            control.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
            clicked = true
            try waitUntil("The menu-bar service mode did not persist") {
                let selected = try choice()
                let nativeSelected = selected.isSelected || (selected.value as? String) == "1"
                    || (selected.value as? Int) == 1
                let savedMode = try self.fixture.preference("menuBarServiceMode.v1") as? String
                return nativeSelected && savedMode == mode
            }
        } catch {
            let current = try? fixture.preference("menuBarServiceMode.v1") as? String
            try fixture.writeReport("providers-mode-\(mode).json", fields: [
                "scenario": "providers", "requestedMode": mode,
                "currentMode": current.flatMap { titles[$0] == nil ? nil : $0 } ?? "unknown",
                "candidateCount": candidateCount, "singleClickAttempted": clicked,
                "fullyInsideViewport": lastViewport.contains(lastFrame) && !lastFrame.isEmpty,
                "controlWidth": Double(lastFrame.width), "controlHeight": Double(lastFrame.height),
                "rawAXTextIncluded": false, "globalCoordinatesIncluded": false
            ])
            throw error
        }
    }

    private func providerStatusItems(expected: Set<String>, neutral: Bool = false) throws -> [String: XCUIElement] {
        try require(fixture.scenario == "providers", "Native provider inspection is scenario-scoped")
        try require(!expected.isEmpty && expected.isSubset(of: ["codex", "claude", "combined"])
                    && (!expected.contains("combined") || (expected == ["combined"] && !neutral)),
                    "Combined and separate native items must be inspected as distinct exact modes")
        var resolved: [String: XCUIElement] = [:]
        try waitUntil("The exact enabled native status items were not exposed", timeout: 10) {
            var items = self.application.statusItems.allElementsBoundByIndex
            if items.isEmpty {
                items = self.application.menuBarItems.allElementsBoundByIndex.filter {
                    ["menu-bar-codex", "menu-bar-claude", "menu-bar-combined"].contains($0.identifier)
                        || $0.label.hasPrefix("Codex,") || $0.label.hasPrefix("Claude,")
                        || $0.label.hasPrefix("Codex:")
                        || $0.label == "Codex94 · Monitoring off"
                }
            }
            guard items.count == expected.count else { return false }
            var found: [String: XCUIElement] = [:]
            for service in expected {
                let brand = service == "codex" ? "Codex" : "Claude"
                let matches = items.filter {
                    if service == "combined" { return $0.identifier == "menu-bar-combined" }
                    return $0.identifier == "menu-bar-" + service
                        || (neutral ? $0.label == "Codex94 · Monitoring off"
                            : $0.label.hasPrefix(brand + ",") || $0.title.hasPrefix(brand + ","))
                }
                guard matches.count == 1, matches[0].isHittable,
                      (20...220).contains(matches[0].frame.width), matches[0].frame.height > 0 else { return false }
                let label = matches[0].label
                let labelMatches = service == "combined"
                    ? label.contains("Codex:") && label.contains("Claude:")
                    : (neutral ? label == "Codex94 · Monitoring off" : label.hasPrefix(brand + ","))
                guard labelMatches else { return false }
                found[service] = matches[0]
            }
            if let codex = found["codex"], let claude = found["claude"], codex.frame == claude.frame { return false }
            resolved = found
            return true
        }
        return resolved
    }

    private func providerStatusItem(_ service: String, neutral: Bool = false) throws -> XCUIElement {
        let mode = try fixture.preference("menuBarServiceMode.v1") as? String
        let codex = try fixture.preference("codexMonitoringEnabled.v1") as? Bool == true
        let claude = try fixture.preference("claudeMonitoringEnabled.v1") as? Bool == true
        let expected: Set<String>
        if !codex && !claude { expected = ["codex"] }
        else if mode == "compactBoth", codex && claude { expected = ["combined"] }
        else if mode == "both" { expected = Set((codex ? ["codex"] : []) + (claude ? ["claude"] : [])) }
        else { expected = [service] }
        let items = try providerStatusItems(expected: expected, neutral: neutral)
        guard let item = items[service] else { throw UITestFailure("The requested enabled provider has no native item") }
        return item
    }

    private func currentProviderPopover(marker: String) throws -> XCUIElement {
        try require(["provider-quota-sections", "claude-quota-section", "providers-disabled", "quota-popover-header"].contains(marker),
                    "Only known provider popover markers may be queried")
        let popovers = application.popovers.containing(.any, identifier: marker)
        if popovers.count == 1 { return popovers.element(boundBy: 0) }
        let windows = application.windows.containing(.any, identifier: marker)
        try require(windows.count == 1, "The known provider marker must belong to exactly one popover surface")
        return windows.element(boundBy: 0)
    }

    private func openProviderPopover(service: String, marker: String, rightClick: Bool = false,
                                     neutral: Bool = false) throws -> XCUIElement {
        try require(!identified(marker, in: application).exists, "A closed provider popover is required before opening")
        let item = try providerStatusItem(service, neutral: neutral)
        if rightClick { item.rightClick() } else { item.click() }
        try require(identified(marker, in: application).waitForExistence(timeout: 8), "The native provider item did not open its content")
        return try currentProviderPopover(marker: marker)
    }

    private func closeProviderPopover(service: String, marker: String) throws {
        _ = try currentProviderPopover(marker: marker)
        try providerStatusItem(service).click()
        try waitUntil("The shared provider popover did not close") { !self.identified(marker, in: self.application).exists }
    }

    private func waitForProviderCards(in popover: XCUIElement, codex: Bool) throws {
        try waitUntil("Claude's synthetic quota read did not finish", timeout: 30) {
            let refresh = self.identified("claude-refresh", in: popover)
            return refresh.exists && refresh.isEnabled
                && self.identified("claude-quota-fiveHour", in: popover).exists
                && self.identified("claude-quota-weekly", in: popover).exists
                && !self.identified("claude-issue", in: popover).exists
                && (!codex || self.identified("provider-codex-refresh", in: popover).isEnabled)
        }
        try assertProviderMetric("claude-quota-fiveHour", percent: "75.5%", in: popover)
        try assertProviderMetric("claude-quota-weekly", percent: "38.8%", in: popover)
    }

    private func refreshProviders(in popover: XCUIElement) throws {
        try waitForProviderCards(in: popover, codex: true)
        let before = try providerRequestCounts()
        try clickClaudeReadOnce(in: popover)
        try waitUntil("The explicit Claude action must establish a new report", timeout: 30) {
            try self.fixture.claudeUsageRequestCount() == before[1] + 1
                && self.identified("claude-cli-read-once", in: popover).isEnabled
        }
        try commandButton("Refresh all services", in: popover).click()
        try waitUntil("Refresh all must refresh Codex while reusing Claude's recent explicit report", timeout: 30) {
            try self.fixture.requestCount() == before[0] + 1
                && self.fixture.claudeUsageRequestCount() == before[1] + 1
                && self.fixture.requestsHaveExited()
        }
        try waitForProviderCards(in: popover, codex: true)
        XCTAssertEqual(try providerRequestCounts(), [before[0] + 1, before[1] + 1])
    }

    private func assertProviderMetric(_ identifier: String, percent: String, in popover: XCUIElement) throws {
        let element = try uniqueIdentified(identifier, in: popover)
        let matches = Set([element.label, element.title, element.value as? String ?? ""].filter {
            $0.contains(percent) && $0.contains("remaining")
        })
        try require(matches.count == 1, "The known synthetic quota row must expose its exact remaining percentage")
    }

    private func assertProviderQuotaVisibility(in popover: XCUIElement, codexFiveHour: Bool, reportName: String) throws {
        let viewport = try uniqueIdentified("provider-quota-sections", in: popover).frame.intersection(popover.frame)
        let viewportMatches = abs(viewport.width - 500) <= 2 && viewport.height.isFinite
            && viewport.height > 0 && viewport.height <= 482
        let inset: CGFloat = 14
        let geometryTolerance: CGFloat = 1
        let maximumPaintWidth = viewport.width - 2 * inset + geometryTolerance
        func diagnosticNumber(_ value: CGFloat) -> Any { value.isFinite ? Double(value) : NSNull() }
        // As with the original quota rows, merged AX encloses visible paint,
        // not the unused space in SwiftUI's maxWidth layout frame. The actual
        // production-row layout tests retain the logical full-width contract.
        func rowMeetsGeometry(_ frame: CGRect) -> Bool {
            [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite)
                && frame.width > 0 && frame.width <= maximumPaintWidth
                && frame.height > 25 && frame.height <= 80
                && abs(frame.minX - viewport.minX - inset) <= geometryTolerance
                && viewport.maxX - frame.maxX >= inset - geometryTolerance
                && viewport.insetBy(dx: -geometryTolerance, dy: -geometryTolerance).contains(frame)
        }
        var values = [("provider-codex-quota-weekly", codexFiveHour ? "80%" : "32%"),
                      ("claude-quota-fiveHour", "75.5%"), ("claude-quota-weekly", "38.8%")]
        if codexFiveHour { values.append(("provider-codex-quota-fiveHour", "88%")) }
        var geometry: [[String: Any]] = []
        var quotaFrames: [String: CGRect] = [:]
        for (identifier, _) in values {
            let element = try uniqueIdentified(identifier, in: popover)
            let frame = element.frame
            quotaFrames[identifier] = frame
            geometry.append([
                "identifier": identifier, "insideViewport": viewport.insetBy(dx: -1, dy: -1).contains(frame),
                "finiteFrame": [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite),
                "relativeX": diagnosticNumber(frame.minX - viewport.minX),
                "relativeY": diagnosticNumber(frame.minY - viewport.minY),
                "width": diagnosticNumber(frame.width), "height": diagnosticNumber(frame.height),
                "widthMeetsContract": frame.width.isFinite && frame.width > 0 && frame.width <= maximumPaintWidth,
                "heightMeetsContract": frame.height.isFinite && frame.height > 25 && frame.height <= 80,
                "leadingInsetMeetsContract": abs(frame.minX - viewport.minX - inset) <= geometryTolerance,
                "trailingInsetMeetsContract": viewport.maxX - frame.maxX >= inset - geometryTolerance
            ])
        }
        let codexRegion = quotaFrames.filter { $0.key.hasPrefix("provider-codex-quota-") }
            .values.reduce(CGRect.null) { $0.union($1) }
        let claudeRegion = quotaFrames.filter { $0.key.hasPrefix("claude-quota-") }
            .values.reduce(CGRect.null) { $0.union($1) }
        let regionsAreDistinct = !codexRegion.isNull && !claudeRegion.isNull && !codexRegion.intersects(claudeRegion)
        let rowPairsDoNotOverlap = ["provider-codex-quota-", "claude-quota-"].allSatisfy { prefix in
            guard let first = quotaFrames[prefix + "fiveHour"], let second = quotaFrames[prefix + "weekly"] else { return true }
            return !first.intersects(second)
        }
        let rowsMeetGeometry = quotaFrames.values.allSatisfy(rowMeetsGeometry)
        // Persist exact app-owned relative geometry before any geometry assertion
        // can stop the scenario; no global coordinates or unbounded AX text.
        try fixture.writeReport(reportName, fields: [
            "scenario": "providers", "method": "external-aut-accessibility-geometry",
            "quotaRows": geometry, "quotaRowCount": values.count,
            "viewportWidth": diagnosticNumber(viewport.width), "viewportHeight": diagnosticNumber(viewport.height),
            "viewportMeetsContract": viewportMatches, "viewportMaximumHeight": 480,
            "rowsMeetGeometryContract": rowsMeetGeometry,
            "sharedViewportContainsBothProviders": quotaFrames.values.allSatisfy { viewport.insetBy(dx: -1, dy: -1).contains($0) },
            "providerQuotaRegionsAreDistinct": regionsAreDistinct, "providerRowsDoNotOverlap": rowPairsDoNotOverlap,
            "recordedBeforeAssertions": true,
            "containerObservations": providerContainerObservations(in: popover),
            "globalCoordinatesIncluded": false, "rawAXTextIncluded": false, "allDataSynthetic": true
        ])
        if !viewportMatches || !rowsMeetGeometry || !regionsAreDistinct || !rowPairsDoNotOverlap {
            let imageName = (reportName as NSString).deletingPathExtension + "-geometry-failure.png"
            try captureProviderPopover(popover, marker: "provider-quota-sections", named: imageName)
        }
        try require(viewportMatches,
                    "Both-provider viewport must be 500pt wide and at most 480pt high (2pt native tolerance); actual width=\(viewport.width), height=\(viewport.height)")
        for (identifier, percent) in values {
            let frame = try XCTUnwrap(quotaFrames[identifier])
            let relativeFrame = frame.offsetBy(dx: -viewport.minX, dy: -viewport.minY)
            try require(rowMeetsGeometry(frame),
                        "Terminal quota row \(identifier) has viewport-relative frame \(NSStringFromRect(relativeFrame)); "
                        + "viewport width=\(viewport.width), height=\(viewport.height); "
                        + "required finite nonempty paint width<=\(maximumPaintWidth), height>25 and <=80, "
                        + "14pt leading/trailing insets (1pt native tolerance) and complete visibility")
            try assertProviderMetric(identifier, percent: percent, in: popover)
        }
        try require(regionsAreDistinct, "The shared viewport must contain separate visible quota regions for both services")
        try require(rowPairsDoNotOverlap, "A provider's two quota rows must not overlap")
    }

    /// Failure triage only. Container aliases are not the acceptance condition;
    /// the unique real quota rows and their common viewport are checked above.
    private func providerContainerObservations(in popover: XCUIElement) -> [[String: Any]] {
        let identifiers = ["provider-quota-sections", "provider-quota-summaries",
                           "codex-quota-section", "claude-quota-section"]
        return identifiers.map { identifier in
            let query = popover.descendants(matching: .any).matching(identifier: identifier)
            let count = query.count
            let nodes: [[String: Any]] = (0..<min(count, 4)).map { index in
                let element = query.element(boundBy: index)
                guard element.exists else { return ["stillExists": false] }
                let frame = element.frame
                let finite = [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite)
                return ["stillExists": true, "role": element.elementType.rawValue,
                        "nonemptyFrame": finite && !frame.isEmpty,
                        "insidePopoverFrame": finite && popover.frame.insetBy(dx: -1, dy: -1).contains(frame)]
            }
            return ["identifier": identifier, "count": count, "sampledNodes": nodes,
                    "samplesTruncated": count > 4, "diagnosticOnly": true]
        }
    }

    private func captureProviderPopover(_ popover: XCUIElement, marker: String, named filename: String) throws {
        try require(fixture.scenario == "providers" && !fixture.readOnlyFocusProbeEnabled,
                    "Provider pictures require the unmodified synthetic Providers AUT")
        let owned = try currentProviderPopover(marker: marker)
        try require(owned.frame == popover.frame && identified(marker, in: popover).exists
                    && !identified("provider-settings-page", in: popover).exists
                    && !identified("connection-menu-bar-reset", in: popover).exists,
                    "Provider pictures must contain only the exact known quota popover")
        try fixture.writeArtifact(popover.screenshot().pngRepresentation, named: filename)
    }

    func testFloatingWindowSmoke() throws {
        try prepare(scenario: "floating")
        try require(!fixture.readOnlyFocusProbeEnabled, "Floating smoke must use the unmodified production AUT")
        // A cold failing launch and its deferred popover would otherwise race
        // between coalescing and starting two independent retry cycles.
        application.launchArguments = []
        try launchWithoutPopover(expectedRequestDelta: 4)
        _ = try openPopover(expectedRequestDelta: 4)
        let originalPID = try ownedApplicationPID()
        try require(try fixture.cacheFingerprint()["exists"] as? Bool == false,
                    "The cold failure must not have a successful quota cache")
        try withoutRequests("Opening the floating quota window from the popover") {
            try uniqueIdentified("popover-floating-toggle", in: currentPopover()).click()
            _ = try floatingWindow()
        }
        var floating = try floatingWindow()
        let originalWindowNumber = try ownedWindowNumber(floating)
        try assertFloatingGeometry(floating, expanded: false)
        try assertFloatingMetric("floating-quota-weekly", contains: "--", in: floating)
        try assertFloatingMetric("floating-refresh", contains: "Refresh failed", in: floating)
        try captureFloating(floating, named: "floating-cold-en.png")

        try fixture.setMode("normal")
        try refreshFloating(floating)
        try assertFloatingGeometry(floating, expanded: false)
        try assertFloatingMetric("floating-quota-weekly", contains: "32%", in: floating)
        try captureFloating(floating, named: "floating-compact-en.png")

        // Leave room for a real 680pt panel and keep the popover's menu away
        // from the floating controls. Screen coordinates remain in memory.
        try withoutRequests("Positioning the floating window before changing its quota shape") {
            let frame = floating.frame
            let screen = try visibleScreenContaining(frame)
            try require(screen.width >= 704 && screen.height >= 156,
                        "The hosted work area must accommodate both floating quota shapes")
            let target = CGPoint(x: screen.minX + 12, y: screen.maxY - 132 - 12)
            let drag = try uniqueIdentified("floating-drag-area", in: floating)
            try require(drag.isHittable, "The shape test must use the actual floating drag area")
            let start = drag.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.2, thenDragTo: start.withOffset(
                CGVector(dx: target.x - frame.minX, dy: target.y - frame.minY)
            ))
            try waitUntil("The floating window did not reach its safe shape-test position") {
                floating.frame.origin.equalToWithinOnePoint(target)
            }
            try assertFloatingGeometry(floating, expanded: false)
        }
        let shapeOrigin = floating.frame.origin
        let originalSelection = try selectedQuotaPreference()
        // Opening with recent data is separate from the fetch-free bucket choices.
        let popoverBaseline = try fixture.requestCount()
        let quotaPopover = try openPopoverWithConnectedData()
        let quotaDashboard = try openDashboard(from: quotaPopover)
        try selectPage(.display, in: quotaDashboard)
        let quotaSelectorRequests = try fixture.requestCount() - popoverBaseline
        try withoutRequests("Selecting a real dual-window bucket for the floating quota") {
            try chooseQuota("\(fixture.sparkName) · \(language.weekly)", in: quotaDashboard)
            try waitUntil("A bucket with a reported 5-hour window must produce the dual-width panel") {
                abs(floating.frame.width - 680) <= 1
                    && self.identified("floating-quota-fiveHour", in: floating).exists
            }
            try require(try selectedQuotaPreference() != originalSelection,
                        "The native quota picker must persist the different synthetic bucket")
            try assertFloatingGeometry(floating, expanded: false, dualWindow: true)
            try assertFloatingMetric("floating-quota-fiveHour", contains: "88%", in: floating)
            try assertFloatingMetric("floating-quota-weekly", contains: "80%", in: floating)
            try require(floating.frame.origin.equalToWithinOnePoint(shapeOrigin),
                        "Growing within available space must preserve the floating top-left position")
            try require(try ownedWindowNumber(floating) == originalWindowNumber,
                        "A quota shape change must reuse the original floating window")
        }
        try captureFloating(floating, named: "floating-dual-window-en.png")
        let dualSelection = try selectedQuotaPreference()
        try withoutRequests("Returning the floating quota to the weekly-only bucket") {
            try chooseQuota("Codex · \(language.weekly)", in: quotaDashboard)
            try waitUntil("A weekly-only bucket must remove the 5-hour node and use the compact width") {
                abs(floating.frame.width - 480) <= 1
                    && !self.identified("floating-quota-fiveHour", in: floating).exists
            }
            try require(try selectedQuotaPreference() != dualSelection,
                        "The native picker must persist the return to the Codex quota bucket")
            try assertFloatingGeometry(floating, expanded: false)
            try assertFloatingMetric("floating-quota-weekly", contains: "32%", in: floating)
            try require(floating.frame.origin.equalToWithinOnePoint(shapeOrigin),
                        "Returning to one column must preserve the floating top-left position")
            try require(try ownedWindowNumber(floating) == originalWindowNumber,
                        "Returning to one column must reuse the same floating window")
        }
        try captureFloating(floating, named: "floating-single-window-en.png")
        try withoutRequests("Closing Dashboard after the quota shape round trip") {
            let close = quotaDashboard.buttons[XCUIIdentifierCloseWindow]
            try require(close.exists && close.isEnabled && close.isHittable,
                        "The owned Dashboard must expose its standard close control")
            close.click()
            try waitUntil("Dashboard must close before further floating interactions") { !quotaDashboard.exists }
        }

        try withoutRequests("Unpinning and pinning the same floating window") {
            try uniqueIdentified("floating-pin", in: floating).click()
            try waitUntil("The floating window did not persist its unpinned preference") {
                try self.fixture.preference("floatingWindowPinned.v1") as? Bool == false
            }
            try uniqueIdentified("floating-pin", in: floating).click()
            try waitUntil("The floating window did not persist its pinned preference") {
                try self.fixture.preference("floatingWindowPinned.v1") as? Bool == true
            }
        }
        let compactOrigin = floating.frame.origin
        try withoutRequests("Expanding floating quota details") {
            try uniqueIdentified("floating-expand", in: floating).click()
            try waitUntil("Floating details did not expand") { floating.frame.height >= 130 }
            try assertFloatingGeometry(floating, expanded: true)
            try require(floating.frame.origin.equalToWithinOnePoint(compactOrigin),
                        "Expanding must preserve the floating window's top-left position")
            try assertFloatingMetric("floating-reset-credits", contains: "3", in: floating)
        }
        try captureFloating(floating, named: "floating-expanded-en.png")
        try withoutRequests("Collapsing floating quota details") {
            try uniqueIdentified("floating-expand", in: floating).click()
            try waitUntil("Floating details did not collapse") { floating.frame.height <= 92 }
            try assertFloatingGeometry(floating, expanded: false)
            try require(floating.frame.origin.equalToWithinOnePoint(compactOrigin),
                        "Collapsing must preserve the floating window's top-left position")
        }

        let positionBeforeDrag = try fixture.floatingPosition()
        let frameBeforeDrag = floating.frame
        try withoutRequests("Dragging only the floating window's identified drag area") {
            let drag = try uniqueIdentified("floating-drag-area", in: floating)
            try require(drag.isHittable, "The floating drag area must be an actual visible app-owned target")
            let screen = try visibleScreenContaining(floating.frame)
            let dx: CGFloat = floating.frame.minX - 28 >= screen.minX ? -28 : 28
            let dy: CGFloat = floating.frame.maxY + 24 <= screen.maxY ? 24 : -24
            let start = drag.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: dx, dy: dy)))
            try waitUntil("Dragging did not move and persist the synthetic floating window") {
                let position = try self.fixture.floatingPosition()
                return position != nil && position != positionBeforeDrag
                    && !floating.frame.origin.equalToWithinOnePoint(frameBeforeDrag.origin)
            }
            try assertFloatingGeometry(floating, expanded: false)
        }
        let draggedOrigin = floating.frame.origin
        let savedPosition = try fixture.floatingPosition()

        try fixture.setMode("serverError")
        let cacheBeforeFailure = try fixture.cacheFingerprint()
        try refreshFloating(floating, expectedAttempts: 4)
        try assertFloatingGeometry(floating, expanded: false)
        try assertFloatingMetric("floating-quota-weekly", contains: "32%", in: floating)
        try assertFloatingMetric("floating-refresh", contains: "Failed", in: floating)
        try assertFloatingMetric("floating-refresh", contains: "Cached data", in: floating)
        try require(try fixture.cacheFingerprint() == cacheBeforeFailure,
                    "A failed floating refresh must retain the successful cache unchanged")
        try captureFloating(floating, named: "floating-cached-failure-en.png")

        var dashboard: XCUIElement!
        try withoutRequests("Opening Dashboard from the floating window") {
            try uniqueIdentified("floating-expand", in: floating).click()
            try waitUntil("The floating Dashboard action must first be expanded") { floating.frame.height >= 130 }
            try uniqueIdentified("floating-open-dashboard", in: floating).click()
            dashboard = try dashboardWindow()
            try uniqueIdentified("floating-expand", in: floating).click()
            try waitUntil("The floating window must be collapsed before the reopen check") { floating.frame.height <= 92 }
        }
        try withoutRequests("Hiding and reopening the same floating window through Dashboard") {
            try uniqueIdentified("floating-hide", in: floating).click()
            try waitUntil("Hide must remove the floating surface from the accessible windows") {
                !self.identified("floating-quota-content", in: self.application).exists
            }
            let toggle = try dashboardFloatingToggle(in: dashboard)
            try reveal(toggle, in: dashboard)
            try require(toggle.isEnabled && toggle.isHittable,
                        "The Dashboard floating toggle must be enabled and visible")
            toggle.click()
            floating = try floatingWindow()
            try require(try ownedWindowNumber(floating) == originalWindowNumber,
                        "Reopening must reuse the same owned floating window")
            try require(floating.frame.origin.equalToWithinOnePoint(draggedOrigin),
                        "Reopening must retain the dragged floating position")
            try require(try fixture.floatingPosition() == savedPosition,
                        "Reopening must not replace the saved position with a different location")
            try assertFloatingGeometry(floating, expanded: false)
        }
        try require(try ownedApplicationPID() == originalPID,
                    "Floating interactions must stay in one production application process")
        XCTAssertEqual(try fixture.tokenUsageRequestCount(), fixture.selfCheckTokenUsage,
                       "Floating quota interactions must not load token statistics")
        try fixture.assertSafePreferences()
        try quitNormally()
        try fixture.writeReport("floating-result.json", fields: [
            "scenario": "floating", "completed": true, "language": "en",
            "popoverEntryVerified": true, "dashboardEntryVerified": true,
            "coldFailureUnknownValuesVerified": true, "successfulManualRefreshVerified": true,
            "coldLaunchAttemptsWithoutClicks": 4,
            "coldPopoverAttempts": 4,
            "transientFailureAttempts": 4,
            "retryBudgetExhaustionVerified": true,
            "failedRefreshRetainsQuotaAndCache": true, "explicitManualRefreshCount": 2,
            "pinPreferenceVerified": true, "expandedResetCountVerified": true,
            "dragAndSavedPositionVerified": true, "visibleScreenContainmentVerified": true,
            "sameOwnedWindowReused": true, "sameApplicationProcess": true,
            "pinExpandDragHideShowDoNotFetch": true, "tokenUsageRequestsUnchanged": true,
            "weeklyOnlyWidth": 480, "dualWindowWidth": 680,
            "coldStateUsesWeeklyOnlyShape": true, "unreportedFiveHourNodeAbsent": true,
            "menuBarQuotaShapeRoundTripVerified": true, "quotaSelectionsDoNotFetchOrWriteCache": true,
            "quotaShapeChangesPreserveTopLeft": true, "quotaShapeChangesReuseWindow": true,
            "quotaSelectorPopoverRefreshCount": quotaSelectorRequests,
            "compactHeight": 90, "expandedHeight": 132,
            "fullScreenAndSpacesAcceptance": "not-tested", "keyboardFocusAcceptance": "not-tested",
            "sourceData": "fixed-synthetic-quota", "screenCoordinatesIncluded": false,
            "rawTestResultsUploaded": false
        ])
    }

    /// Real production backoffs, with only the synthetic service's availability
    /// changed after 31 wall-clock seconds. No refresh or popover action occurs
    /// while awaiting the fourth attempt; the application's retry timer owns it.
    private func assertClosedPopoverAutomaticRecovery() throws {
        try require(fixture.scenario == "display", "Automatic recovery evidence belongs to the production Display AUT")
        let popover = try currentPopover()
        let before = try fixture.requestCount()
        let cacheBefore = try fixture.cacheFingerprint()
        try fixture.setMode("serverError")
        let startedAt = Date()
        try commandButton(language.refresh, in: popover).click()
        try waitUntil("The first three real attempts must fail before the final 60s backoff", timeout: 45) {
            try self.fixture.requestCount() == before + 3 && self.fixture.requestsHaveExited()
        }
        try waitForSettledRequests()
        XCTAssertEqual(try fixture.requestCount(), before + 3)
        XCTAssertEqual(try fixture.cacheFingerprint(), cacheBefore,
                       "Failed attempts must retain the last successful synthetic quota")
        let nextAttempt = try uniqueIdentified("quota-next-automatic-refresh", in: popover)
        let plannedText = try automaticRecoveryText(nextAttempt, identifier: "quota-next-automatic-refresh")
        try require(plannedText.hasPrefix(language.nextAttemptPrefix),
                    "Cached quota must show a localized automatic-attempt clock time")
        try require(plannedText.range(of: "(?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]$", options: .regularExpression) != nil,
                    "The plan must include valid hours, minutes and seconds")
        let cachedReason = try uniqueIdentified("quota-failure-reason", in: popover)
        XCTAssertEqual(
            try automaticRecoveryText(cachedReason, identifier: "quota-failure-reason"),
            language.cachedStatus + " · " + language.connectionFailed,
            "The existing combined cached banner must retain its exact localized failure reason"
        )
        let statusLabel = try statusItem().label
        try require(statusLabel.contains(language.connectionFailed) && statusLabel.contains(plannedText),
                    "The native status accessibility text must share the same reason and deadline")
        try require(!statusLabel.localizedCaseInsensitiveContains(language.refreshing),
                    "Waiting between attempts must not appear as an active blue refresh")
        try capture(popover, named: "popover-retry-scheduled-en.png")
        let dashboard = try openDashboard(from: popover)
        try selectPage(.connection, in: dashboard)
        let connectionPlan = try uniqueIdentified("connection-next-automatic-refresh", in: dashboard)
        XCTAssertEqual(
            try automaticRecoveryText(connectionPlan, identifier: "connection-next-automatic-refresh"),
            plannedText
        )
        let reason = try uniqueIdentified("connection-failure-reason", in: dashboard)
        XCTAssertEqual(
            try automaticRecoveryText(reason, identifier: "connection-failure-reason"),
            language.connectionFailed
        )
        try require(!identified("quota-popover-header", in: application).exists,
                    "The popover must remain closed throughout automatic recovery")
        try waitUntil("The service failure must last longer than the former retry window", timeout: 32) {
            Date().timeIntervalSince(startedAt) >= 31
        }
        XCTAssertEqual(try fixture.requestCount(), before + 3)
        try fixture.setMode("normal")
        try waitForRequestCompletion(after: before, delta: 4)
        try require(!identified("quota-popover-header", in: application).exists,
                    "Automatic recovery must not open the popover")
        XCTAssertNotEqual(try fixture.cacheFingerprint(), cacheBefore,
                          "The fourth automatic attempt must write a new successful snapshot")
        try require(!identified("connection-next-automatic-refresh", in: dashboard).exists,
                    "Success must remove the planned-retry hint")
        try require(!identified("connection-failure-reason", in: dashboard).exists,
                    "Success must clear the old failure reason")
        _ = try openPopover(expectedRequestDelta: 0)
        try assertNoRecoveryAction(in: try currentPopover())
        try require(!identified("quota-next-automatic-refresh", in: application).exists,
                    "The recovered popover must not retain a stale retry hint")
    }

    /// macOS can expose a SwiftUI Text through value rather than label. Read
    /// only these four already-uniquely-resolved app-owned nodes, and accept one
    /// distinct actual text that satisfies its strict localized contract. An
    /// identifier, an arbitrary nonempty field, or expected-text fallback can
    /// never satisfy this helper. Diagnostics contain field names and flags only.
    private func automaticRecoveryText(_ element: XCUIElement, identifier: String) throws -> String {
        let artifactNames = [
            "quota-next-automatic-refresh": "retry-text-quota-plan.json",
            "quota-failure-reason": "retry-text-quota-reason.json",
            "connection-next-automatic-refresh": "retry-text-connection-plan.json",
            "connection-failure-reason": "retry-text-connection-reason.json"
        ]
        try require(fixture.scenario == "display" && !fixture.readOnlyFocusProbeEnabled,
                    "Recovery text inspection is limited to the production Display scenario")
        guard let artifactName = artifactNames[identifier] else {
            throw UITestFailure("Recovery text inspection requires one of four known identifiers")
        }
        try require(element.exists && element.identifier == identifier,
                    "Recovery text inspection must stay on its exact app-owned node")
        let value = element.value as? String
        let fields: [(name: String, text: String)] = [
            ("label", element.label), ("title", element.title), ("value", value ?? "")
        ]
        let expectsClock = identifier == "quota-next-automatic-refresh"
            || identifier == "connection-next-automatic-refresh"
        func matches(_ text: String) -> Bool {
            if expectsClock {
                guard text.hasPrefix(language.nextAttemptPrefix) else { return false }
                let clock = String(text.dropFirst(language.nextAttemptPrefix.count))
                return clock.count == 8 && clock.range(
                    of: "^(?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]$",
                    options: .regularExpression
                ) != nil
            }
            let expected = identifier == "quota-failure-reason"
                ? language.cachedStatus + " · " + language.connectionFailed
                : language.connectionFailed
            return text == expected
        }
        let matchingFields = fields.filter { matches($0.text) }
        let distinctTexts = Set(matchingFields.map(\.text))
        try fixture.writeReport(artifactName, fields: [
            "scenario": "display", "language": language.artifactName,
            "identifier": identifier, "role": element.elementType.rawValue,
            "nonemptyFields": fields.filter { !$0.text.isEmpty }.map(\.name),
            "matchingFields": matchingFields.map(\.name),
            "identifierValuedFields": fields.filter { $0.text == identifier }.map(\.name),
            "valueIsString": value != nil, "expectsStrictLocalClock": expectsClock,
            "hasUniqueMatchingText": distinctTexts.count == 1,
            "hasAmbiguousMatchingTexts": distinctTexts.count > 1,
            "textIncluded": false, "readOnlyDiagnostic": true
        ])
        guard distinctTexts.count == 1, let text = distinctTexts.first else {
            throw UITestFailure("The known recovery node must expose one distinct text matching its exact contract")
        }
        return text
    }

    private func dashboardFloatingToggle(in dashboard: XCUIElement) throws -> XCUIElement {
        try require(fixture.scenario == "floating" && !fixture.readOnlyFocusProbeEnabled,
                    "Floating toolbar resolution is restricted to the production floating scenario")
        let identifier = "dashboard-floating-toggle"
        let expectedLabel = language == .english ? "Show / hide floating window" : "显示／隐藏悬浮窗"
        let query = dashboard.buttons.matching(identifier: identifier)
        let appeared = query.firstMatch.waitForExistence(timeout: 5)
        let totalCount = query.count
        let candidates = query.allElementsBoundByIndex.prefix(8).map { $0 }
        let dashboardFrame = dashboard.frame
        func valid(_ frame: CGRect) -> Bool {
            [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite) && !frame.isEmpty
        }
        func sameFrame(_ left: CGRect, _ right: CGRect) -> Bool {
            valid(left) && valid(right) && left.origin.equalToWithinOnePoint(right.origin)
                && abs(left.width - right.width) <= 1 && abs(left.height - right.height) <= 1
        }
        let toolbarFrames = dashboard.toolbars.allElementsBoundByIndex.map(\.frame).filter(valid)
        let frames = candidates.map(\.frame)
        var leafIndices: [Int] = []
        var eligibleIndices: [Int] = []
        var diagnostics: [[String: Any]] = []
        for (index, candidate) in candidates.enumerated() {
            let frame = frames[index]
            let hasSameIDDescendant = candidate.descendants(matching: .button).matching(identifier: identifier).count > 0
            let isLeaf = !hasSameIDDescendant
            let matchesIdentifier = candidate.identifier == identifier
            let matchesLabel = candidate.label == expectedLabel || candidate.title == expectedLabel
            let enabled = candidate.isEnabled
            let hittable = candidate.isHittable
            let insideDashboard = valid(frame) && valid(dashboardFrame)
                && dashboardFrame.insetBy(dx: -1, dy: -1).contains(frame)
            let insideToolbar = valid(frame) && toolbarFrames.contains { $0.insetBy(dx: -1, dy: -1).contains(frame) }
            let eligible = isLeaf && matchesIdentifier && matchesLabel && enabled && hittable
                && insideDashboard && (toolbarFrames.isEmpty || insideToolbar)
            if isLeaf { leafIndices.append(index) }
            if eligible { eligibleIndices.append(index) }
            diagnostics.append([
                "index": index, "role": diagnosticRole(candidate.elementType),
                "identifierMatches": matchesIdentifier, "expectedLabelMatches": matchesLabel,
                "enabled": enabled, "hittable": hittable, "hasSameIdentifierButtonDescendant": hasSameIDDescendant,
                "leaf": isLeaf, "eligible": eligible, "validFrame": valid(frame),
                "insideDashboard": insideDashboard, "insideToolbar": insideToolbar
            ])
        }
        var pairwise: [[String: Any]] = []
        var eligibleFramesIdentical = true
        for left in candidates.indices {
            for right in candidates.indices where right > left {
                let equal = sameFrame(frames[left], frames[right])
                if eligibleIndices.contains(left) && eligibleIndices.contains(right) && !equal {
                    eligibleFramesIdentical = false
                }
                pairwise.append([
                    "left": left, "right": right, "sameFrame": equal,
                    "leftContainsRight": valid(frames[left]) && valid(frames[right])
                        && frames[left].insetBy(dx: -1, dy: -1).contains(frames[right]),
                    "rightContainsLeft": valid(frames[left]) && valid(frames[right])
                        && frames[right].insetBy(dx: -1, dy: -1).contains(frames[left])
                ])
            }
        }
        let bounded = appeared && totalCount > 0 && totalCount <= 8 && candidates.count == totalCount
        let resolved = bounded && !eligibleIndices.isEmpty && eligibleFramesIdentical
        let resolution = resolved ? (eligibleIndices.count == 1 ? "unique-actionable-leaf" : "same-frame-actionable-aliases")
            : "unresolved-or-ambiguous"
        try fixture.writeReport("floating-dashboard-toggle-diagnostic.json", fields: [
            "scenario": "floating", "diagnosticOnly": true, "acceptanceVerified": false,
            "resolution": resolution, "totalCount": totalCount, "leafCount": leafIndices.count,
            "eligibleCount": eligibleIndices.count, "sampleTruncated": totalCount > 8,
            "toolbarRegionAvailable": !toolbarFrames.isEmpty,
            "candidates": diagnostics, "pairwise": pairwise,
            "eligibleCandidatesHaveSameFrame": eligibleFramesIdentical,
            "titlesPathsCoordinatesOrScreenshotsIncluded": false
        ])
        try require(resolved,
                    "Dashboard floating toggle must resolve to one actionable leaf or proven same-frame aliases")
        // The only multiple-node case accepted here has the exact ID/known
        // localized label and identical physical click bounds on every leaf.
        let selectedIndex = try XCTUnwrap(eligibleIndices.first)
        return candidates[selectedIndex]
    }

    private func floatingWindow() throws -> XCUIElement {
        // A nonactivating NSPanel is exposed as a dialog on macOS 15. Resolve
        // its exact production ID, then validate the native role and contents.
        let panels = application.descendants(matching: .any).matching(identifier: "floating-quota-window")
        guard panels.firstMatch.waitForExistence(timeout: 5), panels.count == 1 else {
            try writeFloatingQueryDiagnostic(resolution: "unresolved-or-ambiguous")
            throw UITestFailure("The floating surface must resolve to one known app-owned native panel")
        }
        let panel = panels.element(boundBy: 0)
        try require(panel.elementType == .window || panel.elementType == .dialog,
                    "The floating identifier must belong to a native window or panel dialog")
        _ = try uniqueIdentified("floating-quota-content", in: panel)
        _ = try uniqueIdentified("floating-refresh", in: panel)
        try require(application.descendants(matching: .any).matching(identifier: "floating-quota-content").count == 1,
                    "The app must expose exactly one floating content surface")
        try writeFloatingQueryDiagnostic(resolution: panel.elementType == .dialog ? "known-panel-dialog" : "known-panel-window")
        return panel
    }

    private func refreshFloating(_ window: XCUIElement, expectedAttempts: Int = 1) throws {
        let before = try fixture.requestCount()
        let refresh = try uniqueIdentified("floating-refresh", in: window)
        try require(refresh.isEnabled && refresh.isHittable, "Floating refresh must be an enabled visible button")
        refresh.click()
        try waitForRequestCompletion(after: before, delta: expectedAttempts)
        try waitUntil("The floating refresh control did not settle") { refresh.isEnabled }
    }

    private func assertFloatingMetric(_ identifier: String, contains expected: String, in window: XCUIElement) throws {
        try waitUntil("A floating metric did not expose its expected synthetic value") {
            let element = self.identified(identifier, in: window)
            let text = [element.label, element.title, element.value as? String ?? ""].joined(separator: " ")
            return element.exists && text.contains(expected)
        }
    }

    private func assertFloatingGeometry(_ window: XCUIElement, expanded: Bool, dualWindow: Bool = false) throws {
        let frame = window.frame
        let expectedWidth: CGFloat = dualWindow ? 680 : 480
        try require([frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite)
                    && abs(frame.width - expectedWidth) <= 2
                    && abs(frame.height - (expanded ? 132 : 90)) <= 2,
                    "The floating window must preserve its bounded horizontal layout")
        _ = try visibleScreenContaining(frame)
        let fiveHour = window.descendants(matching: .any).matching(identifier: "floating-quota-fiveHour")
        try require(dualWindow ? fiveHour.count > 0 : fiveHour.count == 0,
                    "Only a bucket with reported 5-hour data may expose a floating 5-hour accessibility node")
        try require(identified("floating-quota-weekly", in: window).exists,
                    "Both floating shapes must retain their weekly quota column")
        let controls = ["floating-quota-content", "floating-refresh", "floating-pin", "floating-expand", "floating-hide"]
            + (expanded ? ["floating-open-dashboard"] : [])
        for identifier in controls {
            let element = try uniqueIdentified(identifier, in: window)
            try require(!element.frame.isEmpty && frame.insetBy(dx: -1, dy: -1).contains(element.frame),
                        "Floating controls must remain within the window rather than be clipped")
        }
    }

    private func visibleScreenContaining(_ frame: CGRect) throws -> CGRect {
        // Screen geometry is evaluated only in memory. Neither these frames nor
        // any monitor names, identifiers or coordinates enter evidence reports.
        let screens = NSScreen.screens
        guard let primaryTop = screens.first?.frame.maxY else {
            throw UITestFailure("The hosted runner has no usable screen geometry")
        }
        let visibleFrames = screens.map { screen in
            let visible = screen.visibleFrame
            return CGRect(x: visible.minX, y: primaryTop - visible.maxY, width: visible.width, height: visible.height)
        }
        guard let visible = visibleFrames.first(where: { $0.insetBy(dx: -1, dy: -1).contains(frame) }) else {
            throw UITestFailure("The complete floating window must be within an available screen work area")
        }
        return visible
    }

    /// Resolve an app-owned surface to its native window, so a replacement at
    /// the same position cannot satisfy a continuity assertion via a live AX query.
    private func ownedWindowNumber(_ window: XCUIElement) throws -> Int {
        let pid = try ownedApplicationPID()
        let windowFrame = window.frame
        guard let values = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] else {
            throw UITestFailure("Could not inspect the owned window identity")
        }
        // Immediately filter to the validated AUT process. Never persist or
        // include another process's window metadata in a failure or report.
        let owned = values.filter { ($0[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid }
        let matches = owned.compactMap { value -> Int? in
            guard let bounds = value[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  frame.origin.equalToWithinOnePoint(windowFrame.origin),
                  abs(frame.width - windowFrame.width) <= 1, abs(frame.height - windowFrame.height) <= 1,
                  let number = value[kCGWindowNumber as String] as? NSNumber else { return nil }
            return number.intValue
        }
        try require(matches.count == 1, "The identified app surface must match one owned system window")
        return matches[0]
    }

    private func captureFloating(_ window: XCUIElement, named filename: String) throws {
        try require(fixture.scenario == "floating" && !fixture.readOnlyFocusProbeEnabled
                    && window.identifier == "floating-quota-window"
                    && (window.elementType == .window || window.elementType == .dialog)
                    && application.descendants(matching: .any).matching(identifier: "floating-quota-content").count == 1,
                    "Floating evidence must use only the normal production floating surface")
        let content = try uniqueIdentified("floating-quota-content", in: window)
        try require(!identified("quota-popover-header", in: content).exists
                    && !identified("token-usage-page", in: content).exists
                    && !identified("copy-diagnostics", in: content).exists,
                    "Floating screenshots must not include other application pages")
        // Move to a passive, tooltip-free part of this same panel before taking
        // synthetic evidence, so the previous button's tooltip is not clipped.
        try uniqueIdentified("floating-drag-area", in: window).hover()
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        try fixture.writeArtifact(content.screenshot().pngRepresentation, named: filename)
    }

    private func writeFloatingQueryDiagnostic(resolution: String) throws {
        guard !floatingQueryDiagnosticWritten else { return }
        try require(fixture.scenario == "floating"
                    && ["known-panel-window", "known-panel-dialog", "unresolved-or-ambiguous"].contains(resolution),
                    "Floating query diagnostics must stay within their fixed synthetic scope")
        let pid = try ownedApplicationPID()
        let windowInfo = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
        // Filter by the validated AUT PID before examining bounds. Only a
        // target-size match count leaves this function, not IDs or geometry.
        let owned = windowInfo?.filter { ($0[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid } ?? []
        let targetSizeMatches = owned.filter { value in
            guard let bounds = value[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return false }
            return frame.width.isFinite && frame.height.isFinite
                && (abs(frame.width - 480) <= 2 || abs(frame.width - 680) <= 2)
                && (abs(frame.height - 90) <= 2 || abs(frame.height - 132) <= 2)
        }.count
        try fixture.writeReport("floating-window-query-diagnostic.json", fields: [
            "scenario": "floating", "diagnosticOnly": true, "acceptanceVerified": false,
            "resolution": resolution,
            "savedPositionPreferenceExists": try fixture.preference("floatingWindowPosition.v1") != nil,
            "windowIdentifierMatchCount": application.windows.matching(identifier: "floating-quota-window").count,
            "windowsContainingKnownContentCount": application.windows.containing(.any, identifier: "floating-quota-content").count,
            "knownNodes": knownNodeDiagnostics([
                "floating-quota-window", "floating-quota-content", "floating-refresh", "floating-pin",
                "floating-expand", "floating-hide", "floating-drag-area", "quota-popover-header",
                "popover-floating-toggle"
            ]),
            "ownedCGWindowQueryAvailable": windowInfo != nil,
            "ownedTargetSizeMatchCount": targetSizeMatches,
            "titlesPathsCoordinatesOrScreenshotsIncluded": false
        ])
        floatingQueryDiagnosticWritten = true
    }

    private func knownNodeDiagnostics(_ identifiers: [String]) -> [String: Any] {
        var result: [String: Any] = [:]
        for identifier in identifiers {
            let query = application.descendants(matching: .any).matching(identifier: identifier)
            let count = query.count
            var roles: [String: Int] = [:]
            for element in query.allElementsBoundByIndex.prefix(8) {
                roles[diagnosticRole(element.elementType), default: 0] += 1
            }
            result[identifier] = ["exists": count > 0, "count": count, "sampledRoles": roles, "sampleTruncated": count > 8]
        }
        return result
    }

    private func diagnosticRole(_ type: XCUIElement.ElementType) -> String {
        switch type {
        case .window: "window"
        case .sheet: "sheet"
        case .dialog: "dialog"
        case .alert: "alert"
        case .button: "button"
        case .radioButton: "radioButton"
        case .group: "group"
        case .staticText: "staticText"
        default: "other"
        }
    }

    func testTokenUsageSmoke() throws {
        try prepare(scenario: "usage")
        try launchPopover(expectedRequestDelta: 1)
        XCTAssertEqual(try fixture.tokenUsageRequestCount(), fixture.selfCheckTokenUsage,
                       "Starting the menu-bar monitor must not load token usage")
        let quotaRequests = try fixture.requestCount()
        let quotaCache = try fixture.cacheFingerprint()
        let originalPID = try ownedApplicationPID()
        var dashboard = try openDashboard(from: currentPopover())

        let initialUsageRequests = try fixture.tokenUsageRequestCount()
        try selectPage(.usage, in: dashboard)
        try waitForTokenUsageCompletion(after: initialUsageRequests, in: dashboard)
        try assertTokenUsageContent(in: dashboard, visibleDays: 30)
        try capture(dashboard, named: "usage-complete-en.png")

        for (range, count) in [(UITokenRange.sevenDays, 7), (.thirtyDays, 30), (.all, 35)] {
            try withoutTokenUsageRequests("Changing the visible token-usage range") {
                try chooseTokenRange(range, in: dashboard)
                try assertTokenUsageContent(in: dashboard, visibleDays: count, includeSummary: false)
            }
            if range == .sevenDays {
                try withoutTokenUsageRequests("Bringing the seven-day chart into the page viewport") {
                    try revealTokenChartForCapture(in: dashboard)
                }
                try capture(dashboard, named: "usage-seven-days-en.png")
                try withoutTokenUsageRequests("Switching the seven-day chart to a line") {
                    try chooseTokenChartStyle(.line, in: dashboard)
                    try assertTokenUsageContent(in: dashboard, visibleDays: 7, includeSummary: false)
                }
                let lineFrame = identified("token-usage-chart", in: dashboard).frame
                let pageFrame = identified("token-usage-page", in: dashboard).frame
                try require(lineFrame.width > 0 && lineFrame.height > 0
                            && pageFrame.intersection(dashboard.frame).contains(lineFrame),
                            "Changing chart style must preserve the complete visible plot")
                try capture(dashboard, named: "usage-line-seven-days-en.png")
                try withoutTokenUsageRequests("Restoring bars without changing the seven-day range") {
                    try chooseTokenChartStyle(.bar, in: dashboard)
                    try assertTokenUsageContent(in: dashboard, visibleDays: 7, includeSummary: false)
                }
            }
        }
        try withoutTokenUsageRequests("Selecting a custom range and inspecting local interval statistics") {
            try chooseTokenRange(.sevenDays, in: dashboard)
            try chooseTokenRange(.custom, in: dashboard)
            try assertTokenUsageContent(in: dashboard, visibleDays: 7, includeSummary: false)
            for identifier in ["token-usage-custom-dates", "token-usage-custom-start", "token-usage-custom-end"] {
                _ = try uniqueIdentified(identifier, in: dashboard)
            }
            let summary = try uniqueIdentified("token-usage-range-summary", in: dashboard)
            try revealTokenElementForCapture(summary, in: dashboard)
            try assertTokenMetric("token-usage-range-average", contains: "27,428.6", in: dashboard)
            try assertTokenMetric("token-usage-range-peak", contains: "35,000", in: dashboard)
            try assertTokenMetric("token-usage-range-coverage", contains: "100%", in: dashboard)
            try assertTokenMetric("token-usage-comparison-change", contains: "+9.7%", in: dashboard)
            try require(!identified("token-usage-comparison-unavailable", in: dashboard).exists,
                        "The two fully reported synthetic seven-day periods permit a comparison")
            try revealTokenElementForCapture(try uniqueIdentified("token-usage-daily-table", in: dashboard), in: dashboard)
            try require(identified("token-usage-day-2033-05-12", in: dashboard).exists
                        && identified("token-usage-day-2033-05-18", in: dashboard).exists
                        && !identified("token-usage-day-2033-05-11", in: dashboard).exists,
                        "Selecting Custom must inherit the chosen source-date interval")
            try revealTokenElementForCapture(summary, in: dashboard)
        }
        try capture(dashboard, named: "usage-custom-seven-days-en.png")
        try withoutTokenUsageRequests("Inspecting image controls without using the clipboard") {
            for identifier in ["token-usage-export-png", "token-usage-copy-image"] {
                let button = try uniqueIdentified(identifier, in: dashboard)
                try reveal(button, in: dashboard)
                try require(button.isEnabled && button.isHittable,
                            "A reported custom range must expose an enabled image export action")
            }
            try assertTokenMetric("token-usage-range-total", contains: "192,000", in: dashboard)
        }
        // Exercise both fileExporter presentations from the current custom
        // range. Never save a file, inspect the destination, or capture a sheet.
        try openAndCancelTokenExport("token-usage-export-png", in: dashboard)
        try openAndCancelTokenExport("token-usage-export", in: dashboard)
        try withoutTokenUsageRequests("Returning to all reported history after cancelling both exports") {
            try chooseTokenRange(.all, in: dashboard)
            try assertTokenUsageContent(in: dashboard, visibleDays: 35, includeSummary: false)
            try require(identified("token-usage-comparison-unavailable", in: dashboard).exists
                        && !identified("token-usage-comparison-change", in: dashboard).exists,
                        "All returned history has no complete preceding interval and must not invent a comparison")
        }
        try withoutTokenUsageRequests("Inspecting the daily token table") {
            let export = try uniqueIdentified("token-usage-export", in: dashboard)
            try reveal(export, in: dashboard)
            try require(identified("token-usage-day-2033-05-18", in: dashboard).exists,
                        "The daily table must show the newest fixed source date")
        }
        try capture(dashboard, named: "usage-daily-table-en.png")
        try exerciseTokenRetryExportAvailability(in: dashboard)

        // Recreating the page and changing presentation must reuse the loaded
        // response. Only the page's own refresh button may issue another RPC.
        try withoutTokenUsageRequests("Changing token-usage language and theme") {
            try selectPage(.display, in: dashboard)
            try setLanguage(.simplifiedChinese, in: dashboard)
            dashboard = try dashboardWindow()
            try setTheme(.terminalLight, in: dashboard)
            try selectPage(.usage, in: dashboard)
            try chooseTokenRange(.all, in: dashboard)
            try assertTokenUsageContent(in: dashboard, visibleDays: 35)
        }
        try capture(dashboard, named: "usage-complete-zh-Hans.png")
        try withoutTokenUsageRequests("Switching chart styles in Simplified Chinese") {
            for style in [UITokenChartStyle.line, .bar] {
                try chooseTokenChartStyle(style, in: dashboard)
                try assertTokenUsageContent(in: dashboard, visibleDays: 35, includeSummary: false)
            }
        }

        try fixture.setTokenUsageMode("partial")
        try refreshTokenUsage(in: dashboard)
        try require(identified("token-usage-partial", in: dashboard).waitForExistence(timeout: 5),
                    "Missing aggregate fields and missing daily data must expose partial status")
        try require(identified("token-usage-empty-days", in: dashboard).exists,
                    "Missing daily buckets must not be represented as a zero-filled chart")
        try require(identified("token-usage-summary", in: dashboard).exists
                    && !identified("token-usage-chart", in: dashboard).exists,
                    "A partial response must retain available summaries and replace old daily data")
        try assertTokenMetric("token-usage-peak", contains: "—", in: dashboard)
        try capture(dashboard, named: "usage-partial-zh-Hans.png")

        try fixture.setTokenUsageMode("missing")
        try refreshTokenUsage(in: dashboard)
        try require(identified("token-usage-error-unavailable", in: dashboard).waitForExistence(timeout: 5),
                    "A missing summary must expose unavailable status")
        try require(identified("token-usage-summary", in: dashboard).exists,
                    "A temporary failure must retain the previous partial snapshot")
        try capture(dashboard, named: "usage-unavailable-zh-Hans.png")

        try fixture.setTokenUsageMode("unsupported")
        try refreshTokenUsage(in: dashboard)
        try require(identified("token-usage-error-unsupported", in: dashboard).waitForExistence(timeout: 5),
                    "An older server must expose the dedicated unsupported state")
        try require(!identified("token-usage-summary", in: dashboard).exists
                    && !identified("token-usage-chart", in: dashboard).exists,
                    "Unsupported service data must not masquerade as current token totals")
        try capture(dashboard, named: "usage-unsupported-zh-Hans.png")

        try fixture.setTokenUsageMode("complete")
        try refreshTokenUsage(in: dashboard)
        try assertTokenUsageContent(in: dashboard, visibleDays: 35)
        XCTAssertEqual(try fixture.requestCount(), quotaRequests,
                       "Token loading, ranges and retry must not issue quota requests")
        XCTAssertEqual(try fixture.cacheFingerprint(), quotaCache,
                       "Token usage must not rewrite the quota cache")
        XCTAssertEqual(try fixture.tokenUsageRequestCount(), initialUsageRequests + 7,
                       "One initial load and six explicit refreshes must produce exactly seven usage RPCs")
        XCTAssertEqual(try ownedApplicationPID(), originalPID)
        try fixture.assertSafePreferences()
        try quitNormally()
        try fixture.writeReport("usage-result.json", fields: [
            "scenario": "usage", "completed": true,
            "languages": ["en", "zh-Hans"], "themes": ["terminalDark", "terminalLight"],
            "visibleDayCounts": [7, 30, 35], "returnedDayCount": 35,
            "chartStyles": ["bar", "line"], "chartStylePreferenceVerified": true,
            "customRangeSelectionVerified": true, "customDateControlsPresent": true,
            "customInheritsSevenDaySourceRange": true, "customDateFieldEditingAcceptance": "not-tested",
            "reportedIntervalMetricsVerified": true, "completePeriodComparisonVerified": true,
            "incompletePeriodComparisonSuppressed": true, "imageExportButtonsPresent": true,
            "pngSaveSheetOpenedAndCancelled": true, "csvSaveSheetOpenedAndCancelled": true,
            "exportCancellationPreservesRangeAndData": true, "exportCancellationShowsNoError": true,
            "exportCancellationDoesNotFetchOrWriteQuotaCache": true,
            "exportSaveNotInvoked": true, "saveSheetsNotCaptured": true,
            "copyImageNotInvoked": true, "generalPasteboardNotAccessed": true,
            "pendingRetryObservedViaLiveRequest": true, "slowTokenUsageDelaySeconds": 3,
            "previousSummaryRetainedDuringPendingRetry": true,
            "imageActionsDisabledDuringPendingRetry": true, "imageActionsReenabledAfterRetry": true,
            "styleChangesDoNotFetch": true, "styleChangesPreserveRange": true,
            "partialDataVerified": true, "unavailableDataVerified": true,
            "unsupportedServiceVerified": true, "successfulRetryVerified": true,
            "rangeChangesDoNotFetch": true, "quotaRequestCountUnchanged": true,
            "quotaCacheUnchanged": true, "identityRequestsAllowed": false,
            "sourceData": "fixed-synthetic-account-aggregates", "rawTestResultsUploaded": false
        ])
    }

    private func waitForTokenUsageCompletion(after before: Int, in dashboard: XCUIElement) throws {
        try waitUntil("The synthetic token-usage request did not finish", timeout: 12) {
            let refresh = self.identified("token-usage-refresh", in: dashboard)
            return try self.fixture.tokenUsageRequestCount() == before + 1
                && self.fixture.requestsHaveExited()
                && refresh.exists && refresh.isEnabled
                && !self.identified("token-usage-loading", in: dashboard).exists
        }
        try waitForSettledRequests()
        XCTAssertEqual(try fixture.tokenUsageRequestCount(), before + 1)
    }

    private func exerciseTokenRetryExportAvailability(in dashboard: XCUIElement) throws {
        // Begin with the actual successful page, then produce an unavailable
        // response. No store state or SwiftUI environment is injected here.
        try fixture.setTokenUsageMode("missing")
        try refreshTokenUsage(in: dashboard)
        try require(identified("token-usage-error-unavailable", in: dashboard).waitForExistence(timeout: 5),
                    "The retry precondition must be a real failed usage response")
        try assertTokenMetric("token-usage-lifetime", contains: "1,234,567", in: dashboard)
        try require(identified("token-usage-daily-table", in: dashboard).value as? String == "35",
                    "The failed response must retain the successfully loaded daily rows")
        let png = try uniqueIdentified("token-usage-export-png", in: dashboard)
        let copy = try uniqueIdentified("token-usage-copy-image", in: dashboard)
        try require(png.isEnabled && copy.isEnabled,
                    "Retained data may be exported when no retry is in progress")
        // SwiftUI may repeat a non-actionable container identifier across its
        // layout nodes. Retention is proven by the unique lifetime metric.
        let summaries = dashboard.descendants(matching: .any).matching(identifier: "token-usage-summary")
        try require(summaries.count > 0, "The retained summary must still be present")
        _ = try uniqueIdentified("token-usage-lifetime", in: dashboard)
        let refresh = try uniqueIdentified("token-usage-refresh", in: dashboard)
        try revealTokenElementForCapture(refresh, in: dashboard)
        let before = try fixture.tokenUsageRequestCount()
        try fixture.setTokenUsageMode("slow")
        refresh.click()
        let identifiers = ["token-usage-export-png", "token-usage-copy-image", "token-usage-refresh", "token-usage-lifetime"]
        var lastObservation: [String: Any] = [
            "requestDelta": 0, "pendingBefore": false, "pendingAfter": false,
            "snapshotObserved": false, "knownNodes": [String: Any](),
            "oldLifetimeValueMatches": false, "summaryExists": false
        ]
        do {
            try waitUntil("A live pending retry must retain its old summary and disable both image actions", timeout: 2.5) {
                let delta = try self.fixture.tokenUsageRequestCount() - before
                let pendingBefore = try delta == 1 && !self.fixture.requestsHaveExited()
                lastObservation["requestDelta"] = delta
                lastObservation["pendingBefore"] = pendingBefore
                lastObservation["pendingAfter"] = false
                // Retain the last captured node facts even if a later polling
                // attempt finds that the short request has already completed.
                guard pendingBefore else { return false }
                // One AX round-trip. All properties below come from this same
                // immutable tree, never later live reads or a saved raw snapshot.
                let nodes = try self.boundedSnapshotNodes(
                    dashboard.snapshot(), overflowMessage: "The token page snapshot exceeded its bounded node limit"
                )
                let matches = Dictionary(uniqueKeysWithValues: identifiers.map { identifier in
                    (identifier, nodes.filter { $0.identifier == identifier })
                })
                var facts: [String: Any] = [:]
                for identifier in identifiers {
                    let found = matches[identifier] ?? []
                    facts[identifier] = ["count": found.count, "enabled": found.count == 1 && found[0].isEnabled]
                }
                func unique(_ identifier: String) -> (any XCUIElementSnapshot)? {
                    let found = matches[identifier] ?? []
                    return found.count == 1 ? found.first : nil
                }
                let disabled = unique("token-usage-export-png")?.isEnabled == false
                    && unique("token-usage-copy-image")?.isEnabled == false
                    && unique("token-usage-refresh")?.isEnabled == false
                let lifetimeMatches = unique("token-usage-lifetime").map {
                    [$0.label, $0.title, $0.value as? String ?? ""].joined(separator: " ").contains("1,234,567")
                } ?? false
                let summaryExists = nodes.contains { $0.identifier == "token-usage-summary" }
                let pendingAfter = try self.fixture.tokenUsageRequestCount() == before + 1
                    && !self.fixture.requestsHaveExited()
                lastObservation["snapshotObserved"] = true
                lastObservation["knownNodes"] = facts
                lastObservation["oldLifetimeValueMatches"] = lifetimeMatches
                lastObservation["summaryExists"] = summaryExists
                lastObservation["pendingAfter"] = pendingAfter
                return disabled && lifetimeMatches && summaryExists && pendingAfter
            }
        } catch {
            lastObservation["scenario"] = "usage"
            lastObservation["diagnosticOnly"] = true
            lastObservation["acceptanceVerified"] = false
            try fixture.writeReport("usage-pending-retry-diagnostic.json", fields: lastObservation)
            throw error
        }
        // The positive assertion above is bracketed by live process checks;
        // completing the response first cannot satisfy this pending-state test.
        try waitForTokenUsageCompletion(after: before, in: dashboard)
        try waitUntil("Image actions must be enabled again after the retry finishes") {
            png.isEnabled && copy.isEnabled
        }
        try assertTokenUsageContent(in: dashboard, visibleDays: 35)
        try fixture.setTokenUsageMode("complete")
    }

    private func openAndCancelTokenExport(_ identifier: String, in dashboard: XCUIElement) throws {
        try require(fixture.scenario == "usage" && language == .english
                    && ["token-usage-export-png", "token-usage-export"].contains(identifier),
                    "Only the two explicit English synthetic export actions may open a save sheet")
        try withoutTokenUsageRequests("Opening and cancelling a native token export save sheet") {
            try require(application.sheets.count == 0 && application.alerts.count == 0,
                        "An export check must start without another sheet or alert")
            let before = try tokenCustomRangeSignature(in: dashboard)
            let button = try uniqueIdentified(identifier, in: dashboard)
            try reveal(button, in: dashboard)
            try require(button.isEnabled && button.isHittable,
                        "The chosen token export action must be enabled and visible")
            button.click()

            let sheets = dashboard.sheets
            guard sheets.firstMatch.waitForExistence(timeout: 10) else {
                try writeTokenExportQueryDiagnostic(identifier, in: dashboard)
                throw UITestFailure("The selected fileExporter must present a native save sheet on Dashboard")
            }
            try require(sheets.count == 1 && application.alerts.count == 0,
                        "A token export must present exactly one save sheet without an error alert")
            let sheet = sheets.element(boundBy: 0)
            let cancel = sheet.buttons.matching(NSPredicate(format: "label == 'Cancel' OR title == 'Cancel'"))
            try require(cancel.count == 1 && cancel.element(boundBy: 0).isEnabled
                        && cancel.element(boundBy: 0).isHittable,
                        "The native save sheet must expose one standard enabled Cancel action")
            // Do not query path fields, browse folders, use keyboard shortcuts,
            // click Save, or capture this system surface in any artifact.
            cancel.element(boundBy: 0).click()
            try waitUntil("Cancelling the token export did not dismiss its save sheet") {
                self.application.sheets.count == 0
            }
            let deadline = Date().addingTimeInterval(0.6)
            repeat {
                try require(application.alerts.count == 0 && application.sheets.count == 0,
                            "Cancelling an export must not present a delayed error alert or another sheet")
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            } while Date() < deadline
            try require(button.isEnabled,
                        "Cancelling must restore the export action for another attempt")
            try require(try tokenCustomRangeSignature(in: dashboard) == before,
                        "Cancelling an export must preserve the selected source range and displayed data")
            try require(!identified("token-usage-image-feedback", in: dashboard).exists,
                        "Cancelling must not claim that an image was saved or copied")
            try assertTokenUsageContent(in: dashboard, visibleDays: 7, includeSummary: false)
        }
    }

    private func writeTokenExportQueryDiagnostic(_ identifier: String, in dashboard: XCUIElement) throws {
        try require(fixture.scenario == "usage" && language == .english
                    && ["token-usage-export-png", "token-usage-export"].contains(identifier),
                    "Export diagnostics must describe only a known synthetic export action")
        let format = identifier == "token-usage-export-png" ? "png" : "csv"
        let action = application.descendants(matching: .any).matching(identifier: identifier)
        func knownFailureCount(_ title: String) -> Int {
            application.descendants(matching: .any).matching(
                NSPredicate(format: "label == %@ OR title == %@", title, title)
            ).count
        }
        func surfaces(_ type: XCUIElement.ElementType) -> [String: Int] {
            let query = application.descendants(matching: type)
            return [
                "count": query.count,
                "containingCancel": query.containing(.button, identifier: "Cancel").count,
                "containingSave": query.containing(.button, identifier: "Save").count,
                "containingExport": query.containing(.button, identifier: "Export").count
            ]
        }
        // Count only known controls under the validated AUT. Never read window
        // titles, filenames, destination fields, clipboard data or raw AX trees.
        try fixture.writeReport("usage-\(format)-export-query-diagnostic.json", fields: [
            "scenario": "usage", "diagnosticOnly": true, "acceptanceVerified": false,
            "requestedExportFormat": format, "dashboardSheetCount": dashboard.sheets.count,
            "actionExistsAfterClick": action.count == 1,
            "actionEnabledAfterClick": action.count == 1 && action.element(boundBy: 0).isEnabled,
            "knownNodes": knownNodeDiagnostics([
                "token-usage-export-png", "token-usage-copy-image", "token-usage-export",
                "token-usage-page", "token-usage-image-feedback"
            ]),
            "applicationSheets": surfaces(.sheet), "applicationDialogs": surfaces(.dialog),
            "applicationWindows": surfaces(.window), "applicationAlerts": surfaces(.alert),
            "knownImageExportFailureMatchCount": knownFailureCount("Could not export the chart image"),
            "knownCSVExportFailureMatchCount": knownFailureCount("Could not export CSV"),
            "titlesPathsCoordinatesOrScreenshotsIncluded": false
        ])
    }

    private func tokenCustomRangeSignature(in dashboard: XCUIElement) throws -> [String: String] {
        var result: [String: String] = [:]
        for identifier in ["token-usage-custom-start", "token-usage-custom-end", "token-usage-daily-table",
                           "token-usage-range-total", "token-usage-range-average", "token-usage-range-peak",
                           "token-usage-range-coverage", "token-usage-comparison-change"] {
            let element = try uniqueIdentified(identifier, in: dashboard)
            result[identifier] = [element.label, element.title, element.value as? String ?? ""].joined(separator: " ")
        }
        return result
    }

    private func refreshTokenUsage(in dashboard: XCUIElement) throws {
        let before = try fixture.tokenUsageRequestCount()
        let refresh = try uniqueIdentified("token-usage-refresh", in: dashboard)
        try revealTokenElementForCapture(refresh, in: dashboard)
        try require(refresh.isEnabled, "The token page refresh action must be available")
        refresh.click()
        try waitForTokenUsageCompletion(after: before, in: dashboard)
    }

    private func withoutTokenUsageRequests(_ action: String, operation: () throws -> Void) throws {
        let before = try fixture.tokenUsageRequestCount()
        try withoutRequests(action, operation: operation)
        XCTAssertEqual(try fixture.tokenUsageRequestCount(), before,
                       "\(action) must not reload token usage")
    }

    private func chooseTokenRange(_ range: UITokenRange, in dashboard: XCUIElement) throws {
        try chooseTokenSegment(
            language.tokenRange(range), identifier: "token-usage-range", in: dashboard
        )
    }

    private func chooseTokenChartStyle(_ style: UITokenChartStyle, in dashboard: XCUIElement) throws {
        try chooseTokenSegment(
            language.tokenChartStyle(style), identifier: "token-usage-chart-style", in: dashboard
        )
        try waitUntil("The selected chart style was not persisted") {
            try self.fixture.preference("tokenUsageChartStyle.v1") as? String == style.rawValue
        }
    }

    private func chooseTokenSegment(
        _ title: String, identifier: String, in dashboard: XCUIElement
    ) throws {
        let control = try uniqueIdentified(identifier, in: dashboard)
        let matches = control.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ OR title == %@ OR value == %@", title, title, title
        ))
        func matchingButtons() -> [XCUIElement] {
            matches.allElementsBoundByIndex.filter {
                $0.elementType == .button || $0.elementType == .radioButton
            }
        }
        let initialCandidates = matchingButtons()
        try require(initialCandidates.count == 1 && initialCandidates[0].isEnabled,
                    "The token selector must expose one enabled radio button or button")
        // On macOS the segmented Picker is an accessibility RadioGroup, which
        // need not be hittable even when all of its native radio buttons are.
        // Scroll to the actual click target, then re-query and validate it.
        try revealTokenElementForCapture(initialCandidates[0], in: dashboard)
        let candidates = matchingButtons()
        try require(candidates.count == 1 && candidates[0].isEnabled && candidates[0].isHittable
                    && tokenElementIsFullyVisible(candidates[0], in: dashboard),
                    "The token selector must be one uniquely identified segmented choice")
        candidates[0].click()
        if candidates[0].elementType == .radioButton {
            do {
                try waitUntil("The clicked token radio button did not become selected") {
                    let current = matchingButtons()
                    return current.count == 1 && (current[0].isSelected || self.nativeSelectionIsOne(current[0]))
                }
            } catch {
                try writeTokenSelectionDiagnostic(identifier: identifier, expectedTitle: title,
                                                  candidates: matchingButtons(), in: dashboard)
                throw error
            }
        }
    }

    private func nativeSelectionIsOne(_ element: XCUIElement) -> Bool {
        let value = element.value
        return value as? String == "1" || (value as? NSNumber)?.doubleValue == 1
    }

    private func writeTokenSelectionDiagnostic(
        identifier: String, expectedTitle: String, candidates: [XCUIElement], in dashboard: XCUIElement
    ) throws {
        let allowed: [String: [String]] = [
            "token-usage-range": [UITokenRange.sevenDays, .thirtyDays, .all, .custom].map(language.tokenRange),
            "token-usage-chart-style": [UITokenChartStyle.bar, .line].map(language.tokenChartStyle)
        ]
        try require(fixture.scenario == "usage" && allowed[identifier]?.contains(expectedTitle) == true,
                    "Token selection diagnostics require a known selector and fixed localized choice")
        let candidate = candidates.count == 1 ? candidates[0] : nil
        let value = identified("token-usage-daily-table", in: dashboard).value
        let rowCount: Any
        if let text = value as? String, let count = Int(text), String(count) == text, (0...35).contains(count) {
            rowCount = count
        } else if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                  (0...35).contains(number.doubleValue), number.doubleValue.rounded(.towardZero) == number.doubleValue {
            rowCount = number.intValue
        } else {
            rowCount = "unknown"
        }
        try fixture.writeReport("usage-token-selection-diagnostic.json", fields: [
            "scenario": "usage", "diagnosticOnly": true, "acceptanceVerified": false,
            "selectorIdentifier": identifier, "expectedFixedChoice": expectedTitle, "candidateCount": candidates.count,
            "role": candidate.map { diagnosticRole($0.elementType) } ?? "unknown",
            "selected": candidate?.isSelected ?? false,
            "nativeValueIsOne": candidate.map { nativeSelectionIsOne($0) } ?? false,
            "hittable": candidate?.isHittable ?? false,
            "fullyVisible": candidate.map { tokenElementIsFullyVisible($0, in: dashboard) } ?? false,
            "syntheticTableRowCount": rowCount, "clickAttemptCount": 1,
            "customDateControlsPresent": identified("token-usage-custom-start", in: dashboard).exists
                || identified("token-usage-custom-end", in: dashboard).exists,
            "dynamicLabelsPathsOrCoordinatesIncluded": false
        ])
    }

    private func tokenElementIsFullyVisible(_ element: XCUIElement, in dashboard: XCUIElement) -> Bool {
        let page = identified("token-usage-page", in: dashboard)
        guard page.exists else { return false }
        let frame = element.frame
        let viewport = page.frame.intersection(dashboard.frame)
        return [frame.minX, frame.minY, frame.width, frame.height,
                viewport.minX, viewport.minY, viewport.width, viewport.height].allSatisfy(\.isFinite)
            && frame.width > 0 && frame.height > 0 && viewport.contains(frame)
    }

    private func revealTokenChartForCapture(in dashboard: XCUIElement) throws {
        let chart = try uniqueIdentified("token-usage-chart", in: dashboard)
        try revealTokenElementForCapture(chart, in: dashboard)
    }

    private func revealTokenElementForCapture(_ element: XCUIElement, in dashboard: XCUIElement) throws {
        let page = try uniqueIdentified("token-usage-page", in: dashboard)
        try require(page.elementType == .scrollView,
                    "Token evidence must scroll only the identified token page")
        func elementIsFullyVisible() -> Bool {
            let frame = element.frame
            let viewport = page.frame.intersection(dashboard.frame)
            return [frame.minX, frame.minY, frame.width, frame.height,
                    viewport.minX, viewport.minY, viewport.width, viewport.height].allSatisfy(\.isFinite)
                && frame.width > 0 && frame.height > 0 && viewport.contains(frame)
        }
        for _ in 0..<8 {
            if elementIsFullyVisible() { return }
            let frame = element.frame
            let viewport = page.frame.intersection(dashboard.frame)
            try require(frame.height <= viewport.height && frame.width <= viewport.width,
                        "The targeted token component must fit its page viewport")
            // Scroll by geometry: read-only charts/groups need not be hittable.
            // Keep this confined to the token page, not a nested daily table.
            let delta = frame.maxY > viewport.maxY
                ? -min(360, frame.maxY - viewport.maxY + 12)
                : min(360, viewport.minY - frame.minY + 12)
            page.scroll(byDeltaX: 0, deltaY: delta)
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        try require(elementIsFullyVisible(), "The complete token component must be inside its page viewport")
    }

    private func assertTokenUsageContent(
        in dashboard: XCUIElement, visibleDays: Int, includeSummary: Bool = true
    ) throws {
        var identifiers = ["token-usage-chart", "token-usage-daily-table", "token-usage-coverage"]
        if includeSummary {
            // Verify all summaries on entry and after explicit refresh. A range
            // change keeps the viewport at the chart, where LazyVGrid may have
            // removed offscreen summary cards from the accessibility tree.
            identifiers = [
                "token-usage-summary", "token-usage-lifetime", "token-usage-peak",
                "token-usage-current-streak", "token-usage-longest-streak", "token-usage-longest-turn"
            ] + identifiers
        }
        for identifier in identifiers {
            try require(identified(identifier, in: dashboard).waitForExistence(timeout: 5),
                        "A token summary, chart or daily-table component is missing: \(identifier)")
        }
        try waitUntil("The daily table did not reflect the selected local range") {
            self.identified("token-usage-daily-table", in: dashboard).value as? String == String(visibleDays)
        }
        try require(!identified("token-usage-error", in: dashboard).exists
                    && !identified("token-usage-partial", in: dashboard).exists,
                    "Complete synthetic usage must not expose an error or partial state")
        if includeSummary {
            try assertTokenMetric("token-usage-lifetime", contains: "1,234,567", in: dashboard)
        }
    }

    private func assertTokenMetric(_ identifier: String, contains expected: String, in dashboard: XCUIElement) throws {
        let element = try uniqueIdentified(identifier, in: dashboard)
        let text = [element.label, element.title, element.value as? String ?? ""].joined(separator: " ")
        try require(text.contains(expected), "A synthetic token metric is missing its expected value")
    }

    // MARK: - Guarded application lifecycle and request accounting

    private func prepare(scenario: String) throws {
        fixture = try SyntheticFixture.load(expectedScenario: scenario)
        try fixture.assertInitialPreferences()
        application = XCUIApplication(url: fixture.applicationURL)
        try require(application.state == .notRunning,
                    "Refuse to replace an already-running application")
        if scenario == "display" {
            nativeStatusWidths = try measureNativeStatusItemWidths()
        }
        application.launchArguments = ["--show-popover"]
        // Do not copy the runner environment: the AUT must not receive XCTest's
        // hosted-test guard or any credential/path-discovery overrides.
        application.launchEnvironment = [:]
        if scenario == "providers" {
            try require(fixture.claudeExecutable != nil && !fixture.readOnlyFocusProbeEnabled,
                        "Providers must use the manifest-validated fake Claude and unmodified AUT")
            let claudeConfig = try XCTUnwrap(fixture.claudeConfigDirectory,
                                             "Providers must carry the synthetic Claude state directory")
            application.launchEnvironment = ["PATH": fixture.root.path + ":/usr/bin:/bin",
                                             "CLAUDE_CONFIG_DIR": claudeConfig.path]
        }
        if fixture.readOnlyFocusProbeEnabled {
            // These five nonsecret values enable only the observer compiled
            // into this exact CI source copy, never ordinary Debug/Release.
            application.launchEnvironment = [
                "CODEX94_CI_READ_ONLY_FOCUS_PROBE": "1",
                "CODEX94_UI_FIXTURE_ROOT": fixture.root.path,
                "GITHUB_ACTIONS": "true", "RUNNER_ENVIRONMENT": "github-hosted", "RUNNER_OS": "macOS",
            ]
        }
        language = .english
        XCTAssertEqual(try fixture.requestCount(), fixture.selfCheckRateLimits)
        XCTAssertEqual(try fixture.tokenUsageRequestCount(), fixture.selfCheckTokenUsage)
    }

    private func launchPopover(expectedRequestDelta: Int) throws {
        try require(application.state == .notRunning,
                    "launch() would terminate an existing instance; refuse it")
        let before = try fixture.requestCount()
        application.launch()
        didLaunchApplication = true
        try require(identified("quota-popover-header", in: application).waitForExistence(timeout: 12),
                    "Production app did not expose its popover; verify separate UI launch, not TEST_HOST")
        try waitForRequestCompletion(after: before, delta: expectedRequestDelta)
        try fixture.assertSafePreferences()
        _ = try ownedApplicationPID()
    }

    private func launchWithoutPopover(expectedRequestDelta: Int) throws {
        try require(application.state == .notRunning && application.launchArguments.isEmpty,
                    "Cold retry verification requires a new app without automatic UI actions")
        let before = try fixture.requestCount()
        application.launch()
        didLaunchApplication = true
        try waitForRequestCompletion(after: before, delta: expectedRequestDelta)
        try require(!identified("quota-popover-header", in: application).exists,
                    "The cold launch must exhaust its own retries before the first popover action")
        try fixture.assertSafePreferences()
        _ = try ownedApplicationPID()
    }

    private func quitNormally() throws {
        try require(application.state != .notRunning, "The fixture app unexpectedly exited")
        application.typeKey("q", modifierFlags: .command)
        try require(application.wait(for: .notRunning, timeout: 10), "Cmd-Q must quit the fixture app normally")
        didLaunchApplication = false
    }

    private func openPopover(expectedRequestDelta: Int, rightClick: Bool = false) throws -> XCUIElement {
        try require(!identified("quota-popover-header", in: application).exists,
                    "This helper opens a closed popover; do not toggle an existing one")
        let before = try fixture.requestCount()
        let cacheBefore = try fixture.cacheFingerprint()
        if rightClick {
            try statusItem().rightClick()
        } else {
            try statusItem().click()
        }
        try require(identified("quota-popover-header", in: application).waitForExistence(timeout: 5),
                    "The owned status item did not open its popover")
        try waitForRequestCompletion(after: before, delta: expectedRequestDelta)
        if expectedRequestDelta == 0 {
            XCTAssertEqual(try fixture.cacheFingerprint(), cacheBefore,
                           "Opening a fresh or pre-request-unavailable popover must not rewrite quota cache")
        }
        return try currentPopover()
    }

    /// Long layout/language checks can legitimately take longer than the gate.
    /// Read only the synthetic cache time and select one exact expected delta;
    /// never accept a range of request counts or alter the saved snapshot.
    private func openPopoverWithConnectedData() throws -> XCUIElement {
        let fetchedAt = try fixture.cacheFetchedAt()
        let age = Date().timeIntervalSince(fetchedAt)
        try require(age >= 0, "The successful synthetic cache must not be future-dated")
        let expected: Int
        if age < 50 {
            expected = 0
        } else {
            // JSON ISO dates truncate subseconds. Wait beyond both that rounding
            // and the 60s gate instead of racing a boundary during an AX click.
            try waitUntil("The known cache did not reach the explicit refresh boundary", timeout: 12) {
                Date().timeIntervalSince(fetchedAt) >= 61
            }
            expected = 1
        }
        let popover = try openPopover(expectedRequestDelta: expected)
        try assertNoRecoveryAction(in: popover)
        return popover
    }

    private func manualRefresh(
        in popover: XCUIElement,
        expectedAttempts: Int = 1,
        verifyNoAutomaticRetry: Bool = false
    ) throws {
        let before = try fixture.requestCount()
        try commandButton(language.refresh, in: popover).click()
        try waitForRequestCompletion(
            after: before, delta: expectedAttempts, verifyNoAutomaticRetry: verifyNoAutomaticRetry
        )
    }

    private func waitForRequestCompletion(
        after before: Int,
        delta: Int,
        verifyNoAutomaticRetry: Bool = false
    ) throws {
        try require([0, 1, 4].contains(delta), "Each quota action needs an exact documented request budget")
        try waitUntil("The quota action did not finish its expected attempt budget", timeout: delta == 4 ? 110 : 10) {
            try self.fixture.requestCount() >= before + delta && self.fixture.requestsHaveExited()
        }
        try waitForSettledRequests()
        XCTAssertEqual(try fixture.requestCount(), before + delta,
                       "The quota action must consume exactly its expected request budget")
        if (delta == 4 && !verifiedRetryBudgetExhaustion) || verifyNoAutomaticRetry {
            // Observe beyond the real longest 60s backoff. Repeat navigation
            // cycles still require exactly four requests, but one full idle
            // observation per scenario avoids spending the 20-minute CI job
            // budget on identical 61s guards. No production timing is changed.
            let deadline = Date().addingTimeInterval(61)
            repeat {
                XCTAssertEqual(try fixture.requestCount(), before + delta,
                               "The quota retry budget must not create another attempt")
                XCTAssertTrue(try fixture.requestsHaveExited(),
                              "A completed retry cycle must not leave another child request active")
                RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            } while Date() < deadline
            if delta == 4 { verifiedRetryBudgetExhaustion = true }
        }
    }

    private func waitForSettledRequests() throws {
        var lastCount = try fixture.requestCount()
        var stableSince = Date()
        try waitUntil("The synthetic quota transaction did not settle", timeout: 10) {
            let count = try self.fixture.requestCount()
            if count != lastCount { lastCount = count; stableSince = Date() }
            let header = self.identified("quota-popover-header", in: self.application)
            let isRefreshing = header.exists
                && header.label.localizedCaseInsensitiveContains(self.language.refreshing)
            return try self.fixture.requestsHaveExited()
                && Date().timeIntervalSince(stableSince) >= 0.5
                && !isRefreshing
        }
    }

    private func withoutRequests(_ action: String, operation: () throws -> Void) throws {
        try waitForSettledRequests()
        let before = try fixture.requestCount()
        let cacheBefore = try fixture.cacheFingerprint()
        try operation()
        let deadline = Date().addingTimeInterval(0.35)
        repeat {
            XCTAssertEqual(try fixture.requestCount(), before, "\(action) must not fetch quota")
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        } while Date() < deadline
        XCTAssertEqual(try fixture.cacheFingerprint(), cacheBefore,
                       "\(action) must not rewrite the fixture's quota cache")
        try fixture.assertSafePreferences()
    }

    // MARK: - Application-scoped UI queries

    private func identified(_ identifier: String, in root: XCUIElement) -> XCUIElement {
        root.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func uniqueIdentified(_ identifier: String, in root: XCUIElement) throws -> XCUIElement {
        let query = root.descendants(matching: .any).matching(identifier: identifier)
        try require(query.firstMatch.waitForExistence(timeout: 5), "Required app-owned UI identifier is missing: \(identifier)")
        try require(query.count == 1, "A semantic UI identifier must expose exactly one element: \(identifier)")
        return query.element(boundBy: 0)
    }

    private func elementWithText(_ text: String, in root: XCUIElement) -> XCUIElement {
        root.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ OR title == %@", text, text
        )).firstMatch
    }

    private func commandButton(_ title: String, in root: XCUIElement) throws -> XCUIElement {
        let matches = root.buttons.matching(NSPredicate(
            format: "label CONTAINS %@ OR title CONTAINS %@", title, title
        ))
        try require(matches.firstMatch.waitForExistence(timeout: 5), "A localized command button is missing")
        try require(matches.count == 1, "A localized command must be a unique independent button")
        return matches.element(boundBy: 0)
    }

    private func currentPopover() throws -> XCUIElement {
        let popovers = application.popovers.containing(.any, identifier: "quota-popover-header")
        if popovers.count == 1 { return popovers.element(boundBy: 0) }
        let windows = application.windows.containing(.any, identifier: "quota-popover-header")
        try require(windows.count == 1, "A single app-owned popover surface is required")
        return windows.element(boundBy: 0)
    }

    private func dashboardWindow() throws -> XCUIElement {
        let windows = application.windows.matching(NSPredicate(
            format: "label == 'Codex94' OR title == 'Codex94'"
        ))
        try require(windows.firstMatch.waitForExistence(timeout: 5), "Dashboard did not open")
        try require(windows.count == 1, "Dashboard navigation must reuse one window")
        return windows.element(boundBy: 0)
    }

    private func openDashboard(from popover: XCUIElement) throws -> XCUIElement {
        try withoutRequests("Opening Dashboard") {
            try commandButton(language.dashboard, in: popover).click()
            _ = try dashboardWindow()
        }
        return try dashboardWindow()
    }

    private func statusItem() throws -> XCUIElement {
        let ownItems = application.statusItems.allElementsBoundByIndex
        let named = ownItems.filter { $0.label.contains("Codex94") || $0.title.contains("Codex94") }
        if named.count == 1 { return named[0] }
        if ownItems.count == 1 { return ownItems[0] }
        let menuItems = application.menuBarItems.matching(NSPredicate(
            format: "label CONTAINS 'Codex94' OR title CONTAINS 'Codex94'"
        )).allElementsBoundByIndex.filter { (20...160).contains($0.frame.width) }
        try require(menuItems.count == 1, "The application must expose exactly one quota status item")
        return menuItems[0]
    }

    private func assertStatusItemWidth(_ width: CGFloat) throws {
        let item = try statusItem()
        guard let nativeWidth = nativeStatusWidths[Int(width)] else {
            throw UITestFailure("A pre-launch native status-item geometry reference is required")
        }
        try require(item.elementType == .statusItem,
                    "Compare the native status-item AX surface, not an unrelated menu item")
        let observed = item.frame.width
        XCTAssertEqual(observed, nativeWidth, accuracy: 1,
                       "The status item's AX width must match a native status item with the same requested length")
        if let previous = observedStatusWidths[String(Int(width))] {
            XCTAssertEqual(observed, previous, accuracy: 0.1,
                           "Returning to the same requested length must reproduce its status-item width")
        }
        observedStatusWidths[String(Int(width))] = observed
        try require(item.frame.height > 0, "The actual status item must have visible geometry")
    }

    private func measureNativeStatusItemWidths() throws -> [Int: CGFloat] {
        // Runs only after the CI/root/signature/preferences guards, before AUT
        // launch. Own exactly one temporary native item; do not activate an app,
        // set autosaveName, inspect other menu items or change system settings.
        let reference = NSStatusBar.system.statusItem(withLength: 58)
        defer { NSStatusBar.system.removeStatusItem(reference) }
        guard let button = reference.button else { throw UITestFailure("Native status-item reference is unavailable") }
        let referenceLabel = "Codex94 synthetic width reference"
        button.title = ""
        button.setAccessibilityLabel(referenceLabel)
        var widths: [Int: CGFloat] = [:]
        var measurements: [[String: Any]] = []
        var referenceFailures: [String] = []
        for requested in [58, 50, 28, 132] {
            reference.length = CGFloat(requested)
            var previous: NSSize?
            var stableSamples = 0
            var accessible: (any NSAccessibilityProtocol)?
            try waitUntil("Native status-item geometry did not become stable") {
                button.window?.contentView?.layoutSubtreeIfNeeded()
                guard let element = NSAccessibility.unignoredDescendant(of: button) as? any NSAccessibilityProtocol else {
                    return false
                }
                let size = element.accessibilityFrame().size
                guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return false }
                stableSamples = previous == size ? stableSamples + 1 : 0
                previous = size
                accessible = element
                return stableSamples >= 3
            }
            guard let accessible else {
                throw UITestFailure("The native reference must expose one unignored accessibility surface")
            }
            let role = accessible.accessibilityRole()
            let axFrame = accessible.accessibilityFrame()
            let rawFrame = button.accessibilityFrame()
            let alignment = button.alignmentRect(forFrame: button.frame)
            measurements.append([
                "requestedLength": requested, "reportedLength": reference.length,
                "buttonFrameWidth": button.frame.width, "buttonFrameHeight": button.frame.height,
                "alignmentWidth": alignment.width, "alignmentHeight": alignment.height,
                "rawButtonAXWidth": rawFrame.width, "rawButtonAXHeight": rawFrame.height,
                "unignoredAXWidth": axFrame.width, "unignoredAXHeight": axFrame.height,
                "unignoredRole": role?.rawValue ?? "missing",
            ])
            if abs(reference.length - CGFloat(requested)) > 0.01 {
                referenceFailures.append("Native length \(requested) changed to \(reference.length)")
            }
            if role != .button {
                referenceFailures.append("Native status-item button role is \(role?.rawValue ?? "missing"), not AXButton")
            }
            widths[requested] = axFrame.width
        }
        try fixture.writeReport("status-item-reference.json", fields: [
            "method": "native-unignored-status-item", "measurements": measurements,
            "applicationNotLaunched": true, "rawTestResultsUploaded": false,
        ])
        if let combined = widths[58], let percentage = widths[50], let ring = widths[28],
           let dual = widths[132],
           dual - combined > 2, combined - percentage > 2, percentage - ring > 2 {
            // Adjacent +/-1pt acceptance ranges must be disjoint. A stale
            // reference that never changed width must not bless a stuck AUT.
        } else {
            referenceFailures.append("Native reference widths must decrease with distinct nonoverlapping ranges")
        }
        try require(referenceFailures.isEmpty, referenceFailures.joined(separator: "; "))
        return widths
    }

    private func selectPage(_ page: UIPage, in dashboard: XCUIElement) throws {
        try withoutRequests("Selecting a Dashboard page") {
            let title = language.page(page)
            // macOS CI exposes sidebar text through value while label/title are empty.
            let labels = dashboard.descendants(matching: .any).matching(NSPredicate(
                format: "label == %@ OR title == %@ OR value == %@", title, title, title
            ))
            func isUsableFrame(_ frame: CGRect) -> Bool {
                [frame.minX, frame.minY, frame.maxX, frame.maxY, frame.width, frame.height]
                    .allSatisfy(\.isFinite) && frame.width > 0 && frame.height > 0
            }

            // A SwiftUI List label may be exposed as a row or group. Bound its
            // hit target by the actual divider, not the configured maximum width.
            // A populated SwiftUI table makes a hosted macOS AX sampling pass
            // take several seconds. Keep the two-sample stability requirement
            // and allow both complete passes within a bounded soft deadline.
            let deadline = Date().addingTimeInterval(20)
            var sidebarLabel: XCUIElement?
            var previousFrame: CGRect?
            var previousType: XCUIElement.ElementType?
            var previousSidebarFrame: CGRect?
            var lastValidSidebarFrame: CGRect?
            var lastValidWindowFrame: CGRect?
            var stableSamples = 0
            var matchingCount = 0
            var eligibleCount = 0
            var splitterCount = 0
            var eligibleSplitterCount = 0
            var diagnostics: [String] = []
            var splitterDiagnostics: [String] = []
            repeat {
                try require(dashboard.exists, "Dashboard closed while locating its sidebar")
                let windowFrame = dashboard.frame
                try require(isUsableFrame(windowFrame) && windowFrame.width >= 280,
                            "Dashboard must expose finite visible geometry")
                let splitters = dashboard.splitters.allElementsBoundByIndex
                splitterCount = splitters.count
                try require(splitterCount <= 8, "Too many Dashboard splitters to establish a sidebar boundary")
                var dividerFrames: [CGRect] = []
                splitterDiagnostics = []
                for splitter in splitters {
                    guard splitter.exists else { continue }
                    let frame = splitter.frame
                    let validFrame = isUsableFrame(frame)
                    let isSidebarDivider = validFrame && windowFrame.contains(frame)
                        && frame.height > frame.width
                        && frame.minX > windowFrame.minX
                        && frame.minX - windowFrame.minX <= 280
                    if splitterDiagnostics.count < 4 {
                        let relative = validFrame
                            ? String(describing: frame.offsetBy(dx: -windowFrame.minX, dy: -windowFrame.minY))
                            : "nonfinite-or-empty"
                        splitterDiagnostics.append("splitterFrame=\(relative), boundary=\(isSidebarDivider)")
                    }
                    if isSidebarDivider { dividerFrames.append(frame) }
                }
                eligibleSplitterCount = dividerFrames.count
                let sidebarFrame: CGRect?
                if dividerFrames.count == 1 {
                    let divider = dividerFrames[0]
                    sidebarFrame = CGRect(
                        x: windowFrame.minX, y: divider.minY,
                        width: divider.minX - windowFrame.minX, height: divider.height
                    )
                    lastValidSidebarFrame = sidebarFrame
                    lastValidWindowFrame = windowFrame
                } else {
                    sidebarFrame = nil
                    lastValidSidebarFrame = nil
                    lastValidWindowFrame = nil
                }
                let matches = labels.allElementsBoundByIndex
                matchingCount = matches.count
                try require(matchingCount <= 16, "Too many exact Dashboard sidebar label matches")
                var candidates: [(element: XCUIElement, frame: CGRect, type: XCUIElement.ElementType)] = []
                diagnostics = []
                for element in matches {
                    guard element.exists else { continue }
                    let frame = element.frame
                    let type = element.elementType
                    let enabled = element.isEnabled
                    let hittable = element.isHittable
                    let validFrame = isUsableFrame(frame)
                    let insideSidebar = validFrame && (sidebarFrame?.contains(frame) == true)
                    if diagnostics.count < 6 {
                        let relative = validFrame
                            ? String(describing: frame.offsetBy(dx: -windowFrame.minX, dy: -windowFrame.minY))
                            : "nonfinite-or-empty"
                        diagnostics.append("role=\(type.rawValue), relativeFrame=\(relative), enabled=\(enabled), hittable=\(hittable), sidebar=\(insideSidebar)")
                    }
                    if insideSidebar && enabled && hittable {
                        candidates.append((element, frame, type))
                    }
                }
                eligibleCount = candidates.count
                if candidates.count == 1, let sidebarFrame {
                    let candidate = candidates[0]
                    if previousFrame == candidate.frame && previousType == candidate.type
                        && previousSidebarFrame == sidebarFrame {
                        stableSamples += 1
                    } else {
                        stableSamples = 1
                    }
                    previousFrame = candidate.frame
                    previousType = candidate.type
                    previousSidebarFrame = sidebarFrame
                    if stableSamples >= 2 {
                        sidebarLabel = candidate.element
                        break
                    }
                } else {
                    previousFrame = nil
                    previousType = nil
                    previousSidebarFrame = nil
                    stableSamples = 0
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            } while Date() < deadline
            guard let sidebarLabel else {
                var probeSaved = false
                do {
                    try captureDashboardSidebarProbe(
                        in: dashboard, sidebarFrame: lastValidSidebarFrame,
                        windowFrame: lastValidWindowFrame, page: page
                    )
                    probeSaved = true
                } catch {
                    // Preserve the navigation failure without exposing a raw
                    // diagnostic-write error or turning missing evidence into a pass.
                }
                throw UITestFailure("A unique stable Dashboard sidebar item was not available; exact=\(matchingCount), eligible=\(eligibleCount), splitters=\(splitterCount), eligibleSplitters=\(eligibleSplitterCount); \(splitterDiagnostics.joined(separator: "; ")); \(diagnostics.joined(separator: "; ")); sidebarProbeSaved=\(probeSaved)")
            }
            sidebarLabel.click()
            let marker: XCUIElement
            switch page {
            case .overview: marker = identified("overview-page", in: dashboard)
            case .usage:
                marker = identified(fixture.scenario == "providers"
                    && (try? fixture.preference("codexMonitoringEnabled.v1") as? Bool) == false
                    ? "providers-disabled" : "token-usage-page", in: dashboard)
            case .providers: marker = identified("provider-settings-page", in: dashboard)
            case .connection: marker = identified("connection-menu-bar-reset", in: dashboard)
            case .display: marker = identified("menu-bar-layout", in: dashboard)
            case .startup: marker = identified("launch-at-login-toggle", in: dashboard)
            case .diagnostics: marker = elementWithText(language.copyDiagnostics, in: dashboard)
            case .about: marker = identified("about-version", in: dashboard)
            }
            try require(marker.waitForExistence(timeout: 5), "Dashboard selected the wrong destination")
        }
    }

    private func captureDashboardSidebarProbe(
        in dashboard: XCUIElement, sidebarFrame: CGRect?, windowFrame: CGRect?, page: UIPage
    ) throws {
        // Failure-only evidence. Geometry outside the last validated sidebar may
        // be inspected, but text outside it is never read. No result selects a UI target.
        let geometryLimit = 256
        let textElementLimit = 32
        var report: [String: Any] = [
            "method": "bounded-sidebar-field-classification", "diagnosticOnly": true,
            "navigationVerified": false, "completeDisplaySmoke": false,
            "expectedLanguage": language.artifactName,
            "geometryLimit": geometryLimit, "textElementLimit": textElementLimit,
            "scannedGeometryCount": 0, "recordedElementCount": 0,
            "rawTextIncluded": false, "rawTestResultsUploaded": false,
        ]
        switch page {
        case .overview: report["expectedPage"] = "overview"
        case .usage: report["expectedPage"] = "usage"
        case .providers: report["expectedPage"] = "providers"
        case .connection: report["expectedPage"] = "connection"
        case .display: report["expectedPage"] = "display"
        case .startup: report["expectedPage"] = "startup"
        case .diagnostics: report["expectedPage"] = "diagnostics"
        case .about: report["expectedPage"] = "about"
        }
        func save() throws {
            try fixture.writeReport("dashboard-sidebar-probe.json", fields: report)
        }
        func isUsableFrame(_ frame: CGRect) -> Bool {
            [frame.minX, frame.minY, frame.maxX, frame.maxY, frame.width, frame.height]
                .allSatisfy(\.isFinite) && frame.width > 0 && frame.height > 0
        }
        guard let sidebarFrame, let windowFrame,
              isUsableFrame(sidebarFrame), isUsableFrame(windowFrame),
              windowFrame.contains(sidebarFrame), sidebarFrame.width <= 280,
              dashboard.exists, dashboard.frame == windowFrame else {
            report["validatedGeometryUnavailableOrChanged"] = true
            try save()
            return
        }
        func hasCurrentSidebarGeometry() -> Bool {
            guard dashboard.exists, dashboard.frame == windowFrame else { return false }
            let query = dashboard.splitters
            guard query.count <= 8 else { return false }
            let splitters = query.allElementsBoundByAccessibilityElement
            guard splitters.count <= 8 else { return false }
            var dividerFrames: [CGRect] = []
            for splitter in splitters {
                guard splitter.exists else { continue }
                let frame = splitter.frame
                if isUsableFrame(frame), windowFrame.contains(frame),
                   frame.height > frame.width, frame.minX > windowFrame.minX,
                   frame.minX - windowFrame.minX <= 280 {
                    dividerFrames.append(frame)
                }
            }
            guard dividerFrames.count == 1 else { return false }
            let divider = dividerFrames[0]
            let currentSidebarFrame = CGRect(
                x: windowFrame.minX, y: divider.minY,
                width: divider.minX - windowFrame.minX, height: divider.height
            )
            return currentSidebarFrame == sidebarFrame
                && dashboard.exists && dashboard.frame == windowFrame
        }
        guard hasCurrentSidebarGeometry() else {
            report["validatedGeometryUnavailableOrChanged"] = true
            try save()
            return
        }
        let query = dashboard.descendants(matching: .any)
        let rootCount = query.count
        report["rootElementCount"] = rootCount
        guard rootCount <= geometryLimit else {
            report["geometryLimitExceeded"] = true
            try save()
            return
        }
        // Keep each geometry sample bound to its AX element, not a changing index.
        let elements = query.allElementsBoundByAccessibilityElement
        report["snapshotElementCount"] = elements.count
        guard elements.count <= geometryLimit else {
            report["geometryLimitExceeded"] = true
            try save()
            return
        }
        var contained: [XCUIElement] = []
        var geometryCount = 0
        for element in elements {
            guard element.exists else { continue }
            let frame = element.frame
            geometryCount += 1
            if isUsableFrame(frame), sidebarFrame.contains(frame) { contained.append(element) }
        }
        report["scannedGeometryCount"] = geometryCount
        report["sidebarElementCount"] = contained.count
        guard contained.count <= textElementLimit else {
            report["textElementLimitExceeded"] = true
            try save()
            return
        }
        guard hasCurrentSidebarGeometry() else {
            report["validatedGeometryUnavailableOrChanged"] = true
            try save()
            return
        }
        report["sidebarRelativeFrame"] = [
            "x": Double(sidebarFrame.minX - windowFrame.minX),
            "y": Double(sidebarFrame.minY - windowFrame.minY),
            "width": Double(sidebarFrame.width), "height": Double(sidebarFrame.height),
        ]

        // Only these source-owned labels/keys may be named in the report. Unknown
        // field contents are neither serialized nor hashed, including non-string values.
        let vocabulary: [String: String] = [
            "connection.en": "Connection", "connection.zh-Hans": "连接",
            "display.en": "Display", "display.zh-Hans": "显示",
            "startup.en": "Startup", "startup.zh-Hans": "启动",
            "diagnostics.en": "Diagnostics", "diagnostics.zh-Hans": "诊断",
            "about.en": "About Codex94", "about.zh-Hans": "关于 Codex94",
            "connection.key": "dashboard.connection", "display.key": "dashboard.display",
            "startup.key": "dashboard.startup", "diagnostics.key": "dashboard.diagnostics",
            "about.key": "dashboard.about", "sidebar.en": "Sidebar",
        ]
        let entries = vocabulary.sorted { $0.key < $1.key }
        func classify(_ raw: Any?) -> [String: Any] {
            guard let text = raw as? String else {
                return ["isString": false, "isMissing": raw == nil]
            }
            guard text.utf8.prefix(4_097).count <= 4_096 else {
                return ["isString": true, "stringLimitExceeded": true]
            }
            let normalized = normalizedWhitespace(text)
            return [
                "isString": true, "isEmpty": text.isEmpty,
                "exactIDs": entries.filter { text == $0.value }.map { $0.key },
                "normalizedExactIDs": entries.filter { normalized == $0.value }.map { $0.key },
                "containsIDs": entries.filter { text.contains($0.value) }.map { $0.key },
            ]
        }
        var records: [[String: Any]] = []
        for element in contained {
            guard element.exists else { continue }
            let frame = element.frame
            guard isUsableFrame(frame), sidebarFrame.contains(frame) else { continue }
            var record: [String: Any] = [
                "role": element.elementType.rawValue,
                "relativeFrame": [
                    "x": Double(frame.minX - windowFrame.minX),
                    "y": Double(frame.minY - windowFrame.minY),
                    "width": Double(frame.width), "height": Double(frame.height),
                ],
                "enabled": element.isEnabled, "hittable": element.isHittable,
                "selected": element.isSelected,
            ]
            // Window bounds alone cannot detect a narrower sidebar. Revalidate
            // the divider immediately before reading each element's text fields.
            guard hasCurrentSidebarGeometry() else {
                report["validatedGeometryUnavailableOrChanged"] = true
                report.removeValue(forKey: "sidebarRelativeFrame")
                try save()
                return
            }
            guard element.exists, element.frame == frame else { continue }
            record["label"] = classify(element.label)
            record["title"] = classify(element.title)
            record["value"] = classify(element.value)
            records.append(record)
        }
        report["recordedElementCount"] = records.count
        report["elements"] = records
        try save()
    }

    private func picker(
        id: String? = nil, label: String, values: [String], in root: XCUIElement
    ) throws -> XCUIElement {
        if let id {
            let element = try uniqueIdentified(id, in: root)
            if element.elementType == .popUpButton || element.elementType == .menuButton { return element }
            let children = element.popUpButtons.allElementsBoundByIndex + element.menuButtons.allElementsBoundByIndex
            try require(children.count == 1, "An identified Picker must contain one native popup control")
            return children[0]
        }
        let controls = root.popUpButtons.allElementsBoundByIndex + root.menuButtons.allElementsBoundByIndex
        let named = controls.filter { $0.label == label || $0.title == label || $0.identifier == label }
        if named.count == 1 { return named[0] }
        let byValue = controls.filter { control in
            let value = control.value as? String ?? ""
            return values.contains(value) || values.contains(control.label) || values.contains(control.title)
        }
        try require(byValue.count == 1, "A labeled native Picker could not be uniquely resolved")
        return byValue[0]
    }

    private func choose(_ option: String, in control: XCUIElement, container: XCUIElement) throws {
        try reveal(control, in: container)
        control.click()
        let labels = option == shortName(fixture.longName)
            ? [option, fixture.longName.trimmingCharacters(in: .whitespacesAndNewlines)] : [option]
        let items = application.menuItems.matching(NSPredicate(
            format: "label IN %@ OR title IN %@", labels, labels
        ))
        try require(items.firstMatch.waitForExistence(timeout: 4), "The requested synthetic menu option is missing")
        let hittable = items.allElementsBoundByIndex.filter(\.isHittable)
        try require(hittable.count == 1, "Only one visible menu option may be chosen")
        try require(hittable[0].isEnabled, "The requested menu option must be enabled")
        hittable[0].click()
    }

    private func chooseModel(_ option: String, in popover: XCUIElement) throws {
        let control = try picker(label: language.quotaModel,
                                 values: ["Codex", fixture.sparkName, shortName(fixture.longName),
                                          fixture.longName.trimmingCharacters(in: .whitespacesAndNewlines)], in: popover)
        try choose(option, in: control, container: popover)
        try waitUntil("The browsed bucket did not change") {
            let header = self.identified("quota-popover-header", in: self.application)
            if option == "Codex" { return !header.label.contains(self.fixture.sparkName) && !header.label.contains("Synthetic Future Model") }
            return header.label.contains(option == self.fixture.sparkName ? self.fixture.sparkName : "Synthetic Future Model")
        }
    }

    private func chooseQuota(_ option: String, in root: XCUIElement) throws {
        let names = ["Codex", fixture.sparkName, shortName(fixture.longName)]
        let values = [language.automatic] + names.flatMap { name in
            ["\(name) · \(language.weekly)", "\(name) · \(language.fiveHourChoice)"]
        }
        try choose(option, in: picker(id: "menu-bar-quota-picker", label: language.menuBarQuota, values: values, in: root), container: root)
    }

    private func setLanguage(_ next: UILanguage, in dashboard: XCUIElement) throws {
        if next == language { return }
        try withoutRequests("Changing application language") {
            let control = try picker(label: language.languageLabel, values: ["English", "简体中文"], in: dashboard)
            try choose(next == .english ? "English" : "简体中文", in: control, container: dashboard)
            try waitUntil("The application language preference did not change") {
                try self.fixture.preference("language") as? String == next.rawValue
            }
            language = next
        }
    }

    /// The display scenario starts in English, with a fresh preferences domain.
    /// Switch live and return to Classic before the existing pixel comparisons.
    private func exerciseInterfaceThemes(in dashboard: XCUIElement) throws {
        let appearance = try fixture.preference("theme") as? String
        let originalSelection = try selectedQuotaPreference()
        try withoutRequests("Changing the dashboard and panel themes") {
            let panel = try picker(id: "popover-theme", label: "", values: [], in: dashboard)
            try choose("Glacier", in: panel, container: dashboard)
            try waitUntil("The panel override did not persist") {
                try self.fixture.preference("popoverTheme.v1") as? String == "glacier"
            }
            for theme in ["grove", "nightfall", "ledger", "glacier", "orbit", "classic"] {
                let button = self.identified("interface-theme-" + theme, in: dashboard)
                try self.require(button.waitForExistence(timeout: 5), "Missing theme choice: " + theme)
                try self.reveal(button, in: dashboard)
                button.click()
                try self.waitUntil("The selected theme did not persist: " + theme) {
                    try self.fixture.preference("interfaceTheme.v1") as? String == theme
                }
                XCTAssertEqual(try self.fixture.preference("theme") as? String, appearance)
                XCTAssertEqual(try self.fixture.preference("popoverTheme.v1") as? String, "glacier")
                XCTAssertEqual(try self.selectedQuotaPreference(), originalSelection)
            }
            let restore = try picker(id: "popover-theme", label: "", values: [], in: dashboard)
            try choose("Follow interface theme", in: restore, container: dashboard)
            try waitUntil("Following the dashboard should remove the panel override") {
                try self.fixture.preference("popoverTheme.v1") == nil
            }
        }
    }

    private func setTheme(_ theme: UITheme, in dashboard: XCUIElement) throws {
        if try fixture.preference("theme") as? String == theme.rawValue { return }
        try withoutRequests("Changing application theme") {
            let control = try picker(label: language.themeLabel,
                                     values: UITheme.allCases.map(language.theme), in: dashboard)
            try choose(language.theme(theme), in: control, container: dashboard)
            try waitUntil("The application theme preference did not change") {
                try self.fixture.preference("theme") as? String == theme.rawValue
            }
        }
    }

    private func chooseLayout(_ layout: String, in dashboard: XCUIElement) throws {
        let control = try picker(id: "menu-bar-layout", label: "", values: [], in: dashboard)
        try choose(language.layout(layout), in: control, container: dashboard)
        try waitUntil("The live layout preference did not change") {
            try self.fixture.preference("menuBarLayout.v1") as? String == layout
        }
    }

    private func reveal(_ element: XCUIElement, in container: XCUIElement) throws {
        if element.isHittable { return }
        let scrollViews = container.scrollViews.allElementsBoundByIndex
        guard let scroll = scrollViews.max(by: { $0.frame.width < $1.frame.width }) else {
            throw UITestFailure("A required control is not visible in its own window")
        }
        for _ in 0..<6 {
            scroll.scroll(byDeltaX: 0, deltaY: -280)
            if element.isHittable { return }
        }
        for _ in 0..<6 {
            scroll.scroll(byDeltaX: 0, deltaY: 280)
            if element.isHittable { return }
        }
        throw UITestFailure("A required app control could not be made visible with bounded scrolling")
    }

    // MARK: - Real layout, complete Reset labels and color controls

    private func boundedSnapshotNodes(
        _ snapshot: any XCUIElementSnapshot, overflowMessage: String
    ) throws -> [any XCUIElementSnapshot] {
        var pending: [any XCUIElementSnapshot] = [snapshot]
        var nodes: [any XCUIElementSnapshot] = []
        while let node = pending.popLast() {
            let children = node.children
            guard nodes.count + pending.count + children.count + 1 <= 1_024 else {
                throw UITestFailure(overflowMessage)
            }
            nodes.append(node)
            pending.append(contentsOf: children)
        }
        return nodes
    }

    private func assertNoRecoveryAction(in popover: XCUIElement) throws {
        let header = try uniqueIdentified("quota-popover-header", in: popover)
        try require(!header.label.isEmpty && header.frame.width > 0,
                    "A negative recovery assertion requires a populated accessible tree")
        try require(!identified("quota-recovery-button", in: popover).exists,
                    "Successful data without an issue must not offer a recovery action")
    }

    private func assertQuotaLayout(in popover: XCUIElement, spark: Bool, longName: Bool = false) throws {
        // Wait using the existing unique live queries, then measure only one
        // immutable popover snapshot. Mixing cached content bounds with later
        // live row frames can mistake a translated popover for changed padding.
        _ = try uniqueIdentified("quota-popover-header", in: popover)
        _ = try commandButton(language.quit, in: popover)
        let kinds = spark ? ["fiveHour", "weekly"] : ["weekly"]
        for kind in kinds {
            _ = try uniqueIdentified("quota-window-" + kind, in: popover)
        }
        let snapshot = try popover.snapshot()
        let nodes = try boundedSnapshotNodes(
            snapshot, overflowMessage: "The quota popover snapshot exceeded its bounded node limit"
        )
        func uniqueSnapshot(_ identifier: String) throws -> any XCUIElementSnapshot {
            let matches = nodes.filter { $0.identifier == identifier }
            guard matches.count == 1, let match = matches.first else {
                throw UITestFailure("The quota snapshot must contain exactly one known element: " + identifier)
            }
            return match
        }
        let header = try uniqueSnapshot("quota-popover-header")
        let quitMatches = nodes.filter {
            $0.elementType == .button && ($0.label.contains(language.quit) || $0.title.contains(language.quit))
        }
        guard quitMatches.count == 1, let quit = quitMatches.first else {
            throw UITestFailure("The quota snapshot must contain exactly one known Quit button")
        }
        let candidates = ([snapshot] + nodes.dropFirst().filter { $0.elementType == .group }).filter { element in
            let frame = element.frame
            return abs(frame.width - 500) <= 1 && frame.height > 0
                && frame.insetBy(dx: -1, dy: -1).contains(header.frame)
                && frame.insetBy(dx: -1, dy: -1).contains(quit.frame)
        }
        guard let content = candidates.max(by: { $0.frame.height < $1.frame.height }) else {
            throw UITestFailure("The real popover must expose its 500pt content region without using window chrome as padding")
        }
        let bounds = content.frame
        let topToBottom = header.frame.midY < quit.frame.midY
        let bottomGap = topToBottom ? bounds.maxY - quit.frame.maxY : quit.frame.minY - bounds.minY
        let paintTopGap = topToBottom ? header.frame.minY - bounds.minY : bounds.maxY - header.frame.maxY
        let headerPadding: CGFloat = 15
        let ringDiameter: CGFloat = 34
        let ringStroke: CGFloat = 3
        let geometryTolerance: CGFloat = 1
        XCTAssertEqual(bottomGap, 8, accuracy: 1, "Only the natural 8pt command padding may remain below Quit")
        // Also check the outer surface: choosing a naturally-sized inner stack
        // alone could hide the original fixed-height blank-space regression.
        // Measure native chrome from its horizontal inset, rather than treating
        // an arbitrary vertical gap below the content as harmless window chrome.
        let outer = snapshot.frame
        let horizontalChrome = max(max(bounds.minX - outer.minX, outer.maxX - bounds.maxX), 0)
        let outerBottomGap = topToBottom ? outer.maxY - quit.frame.maxY : quit.frame.minY - outer.minY
        try fixture.writeReport("quota-layout-\(layoutMeasurementIndex).json", fields: [
            "method": "single-snapshot-stroke-aware-accessibility-bounds", "language": language.rawValue,
            "snapshotNodeCount": nodes.count,
            "bucket": longName ? "long-name" : (spark ? "spark" : "codex"),
            "contentWidth": bounds.width, "contentHeight": bounds.height,
            "headerWidth": header.frame.width, "headerHeight": header.frame.height,
            "paintTopGap": paintTopGap, "commandBottomGap": bottomGap,
            "outerBottomGap": outerBottomGap, "horizontalChrome": horizontalChrome,
            "logicalHeaderPadding": headerPadding, "ringDiameter": ringDiameter,
            "centeredRingStrokeWidth": ringStroke, "geometryTolerance": geometryTolerance,
        ])
        layoutMeasurementIndex += 1
        XCTAssertLessThanOrEqual(outerBottomGap, 8 + horizontalChrome + 2,
                                 "The real outer popover must not retain a blank fixed-height tail")
        // The accessibility bounds include the 3pt centered Circle.stroke:
        // its paint can extend 1.5pt beyond the 34pt ring's layout frame. Taller
        // text can instead define this union's top, so retain both strict bounds
        // rather than assuming every language has a ring-dominated header.
        XCTAssertGreaterThanOrEqual(paintTopGap, headerPadding - ringStroke / 2 - geometryTolerance,
                                    "Header paint must retain the 15pt padding minus only its centered stroke")
        XCTAssertLessThanOrEqual(paintTopGap, headerPadding + geometryTolerance,
                                 "Header paint must not acquire additional blank top padding")
        XCTAssertGreaterThanOrEqual(header.frame.height, ringDiameter + ringStroke - geometryTolerance,
                                    "The complete stroke-inclusive 34pt header ring must not be compressed")
        if spark {
            XCTAssertTrue(header.label.contains(longName ? fixture.longName.trimmingCharacters(in: .whitespaces) : fixture.sparkName),
                          "A shortened visual title must keep the full accessible bucket name")
        }
        if !spark { XCTAssertFalse(nodes.contains { $0.identifier == "quota-window-fiveHour" }) }
        var rowFrames: [CGRect] = []
        for kind in kinds {
            let row = try uniqueSnapshot("quota-window-" + kind)
            let resetKey = spark ? (kind == "fiveHour" ? "sparkFiveHour" : "sparkWeekly") : "codexWeekly"
            let absolute = try fixture.absoluteReset(resetKey, language: language)
            XCTAssertTrue(row.label.contains(absolute), "The actual quota row must contain the complete localized Reset")
            XCTAssertTrue(row.label.contains("UTC"), "The reset's date-specific UTC offset must be accessible")
            // The merged AX element encloses visible content, not unused space
            // in SwiftUI's invisible maxWidth frame. The unit test of the actual
            // production row keeps the exact 464pt / separate Reset / wrapping
            // assertions; here check its real paint bounds and aligned insets.
            XCTAssertTrue(row.frame.width.isFinite && row.frame.width > 0,
                          "The quota row must expose nonempty finite content bounds")
            XCTAssertLessThanOrEqual(row.frame.width, bounds.width - 36 + geometryTolerance,
                                     "Visible quota content must fit the full-width row")
            XCTAssertEqual(row.frame.minX - bounds.minX, 18, accuracy: geometryTolerance,
                           "Quota and Reset content must keep the row's 18pt leading inset")
            XCTAssertGreaterThanOrEqual(bounds.maxX - row.frame.maxX, 18 - geometryTolerance,
                                        "Quota and Reset content must preserve the trailing inset")
            XCTAssertGreaterThan(row.frame.height, 25, "Reset must have its own line below the unchanged quota row")
            XCTAssertTrue(bounds.insetBy(dx: -1, dy: -1).contains(row.frame), "Rows must remain inside the natural popover")
            XCTAssertFalse(row.frame.intersects(header.frame), "Header and quota rows must be independent frames")
            XCTAssertFalse(row.frame.intersects(quit.frame), "Quota content must not overlap Quit")
            rowFrames.append(row.frame)
        }
        if rowFrames.count == 2 { XCTAssertFalse(rowFrames[0].intersects(rowFrames[1])) }
    }

    private func assertOverview(in dashboard: XCUIElement, scrollToLastRow: Bool = false) throws {
        let action = scrollToLastRow ? "Scrolling Overview" : "Rendering Overview"
        try withoutRequests(action) {
            let page = try uniqueIdentified("overview-page", in: dashboard)
            let codex = try uniqueIdentified("overview-bucket-0", in: page)
            let spark = try uniqueIdentified("overview-bucket-1", in: page)
            @MainActor
            func exposes(_ text: String, in element: XCUIElement) -> Bool {
                ([element] + element.descendants(matching: .any).allElementsBoundByIndex).contains { candidate in
                    [candidate.label, candidate.title, candidate.value as? String ?? ""].contains {
                        $0.contains(text)
                    }
                }
            }
            try require(exposes("Codex", in: codex),
                        "The first Overview bucket must use the default display name")
            try require(exposes(fixture.sparkName, in: spark),
                        "The second Overview bucket must use its service-provided display name")

            try require(!identified("overview-bucket-0-fiveHour", in: page).exists,
                        "Overview must not invent a missing Codex 5-hour window")
            _ = try uniqueIdentified("overview-bucket-0-weekly", in: page)
            _ = try uniqueIdentified("overview-bucket-1-fiveHour", in: page)
            let finalRow = try uniqueIdentified("overview-bucket-1-weekly", in: page)
            if scrollToLastRow { try reveal(finalRow, in: dashboard) }

            let accessibleElements = [page] + page.descendants(matching: .any).allElementsBoundByIndex
            for element in accessibleElements {
                let visibleStrings = [element.label, element.title, element.value as? String ?? ""]
                try require(
                    visibleStrings.allSatisfy { !$0.contains("default-v2") && !$0.contains("model-special") },
                    "Overview must not expose an opaque quota bucket identifier"
                )
            }
        }
    }

    private func assertAbout(in dashboard: XCUIElement) throws {
        try withoutRequests("Inspecting About metadata") {
            let version = try uniqueIdentified("about-version", in: dashboard)
            let expected = "\(fixture.expectedVersion) (\(fixture.expectedBuild))"
            let visibleStrings = [version.label, version.title, version.value as? String ?? ""]
            try require(visibleStrings.contains(where: { normalizedWhitespace($0).contains(expected) }),
                        "About must expose the manifest-validated version and build")
            let copy = try uniqueIdentified("copy-version", in: dashboard)
            try require(copy.isEnabled, "Copy Version must be available without touching the clipboard")
            let project = try uniqueIdentified("project-link", in: dashboard)
            try require(project.isEnabled, "The Project link must be available in About")
        }
    }

    private func assertDashboardReset(in dashboard: XCUIElement, spark: Bool) throws {
        let reset = try uniqueIdentified("connection-menu-bar-reset", in: dashboard)
        let expected = try fixture.absoluteReset(spark ? "sparkWeekly" : "codexWeekly", language: language)
        let other = try fixture.absoluteReset(spark ? "codexWeekly" : "sparkWeekly", language: language)
        XCTAssertTrue(reset.label.contains(expected), "Connection must describe the actual menu-bar quota")
        XCTAssertFalse(reset.label.contains(other), "The browsed model must not replace the saved menu-bar quota")
        try require(reset.frame.width > 0 && reset.frame.height > 0, "Reset details need their own accessible frame")
    }

    private func assertColorControls(in dashboard: XCUIElement) throws {
        try withoutRequests("Reading independently named color controls") {
            var labels: [String] = []
            for role in Self.colorRoles {
                let control = try colorControl(role, in: dashboard)
                try reveal(control, in: dashboard)
                XCTAssertEqual(control.label.isEmpty ? control.title : control.label, language.colorLabel(role))
                XCTAssertTrue(control.isEnabled)
                XCTAssertGreaterThan(control.frame.width, 0)
                XCTAssertGreaterThan(control.frame.height, 0)
                labels.append(control.label.isEmpty ? control.title : control.label)
            }
            XCTAssertEqual(Set(labels).count, 4,
                           "Four roles must remain independently named controls even when scrolled")
        }
    }

    private func colorControl(_ role: String, in dashboard: XCUIElement) throws -> XCUIElement {
        let matches = dashboard.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ OR label == %@ OR title == %@",
            "status-accent-" + role, language.colorLabel(role), language.colorLabel(role)
        )).allElementsBoundByIndex.filter { $0.elementType == .colorWell || $0.elementType == .button }
        try require(matches.count == 1, "Each color role needs one independently named color well or button")
        return matches[0]
    }

    private func setColor(_ hex: String, role: String, in dashboard: XCUIElement) throws {
        let control = try colorControl(role, in: dashboard)
        try reveal(control, in: dashboard)
        control.click()
        let colorPanels = application.windows.matching(NSPredicate(
            format: "label == 'Colors' OR title == 'Colors' OR label == '颜色' OR title == '颜色'"
        ))
        try require(colorPanels.firstMatch.waitForExistence(timeout: 5), "The standard app-owned color panel did not open")
        try require(colorPanels.count == 1, "Only the app's own color panel may be edited")
        let panel = colorPanels.element(boundBy: 0)
        let sliderModes = panel.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS[c] 'sliders' OR title CONTAINS[c] 'sliders' OR label CONTAINS '滑块'"
        )).allElementsBoundByIndex.filter {
            $0.elementType == .button || $0.elementType == .radioButton || $0.elementType == .tab
        }
        try require(sliderModes.count == 1, "The native color panel must expose its Color Sliders mode")
        sliderModes[0].click()
        let modePopups = panel.popUpButtons.allElementsBoundByIndex
        try require(modePopups.count == 1, "The color slider mode must be unambiguous")
        try choose("RGB Sliders", in: modePopups[0], container: panel)
        let fields = panel.textFields.allElementsBoundByIndex
        let named = fields.filter {
            $0.label.localizedCaseInsensitiveContains("hex") || $0.title.localizedCaseInsensitiveContains("hex")
                || $0.label.contains("十六进制")
        }
        let hexFields = named.isEmpty ? fields.filter {
            ($0.value as? String ?? "").range(of: "^#?[0-9A-Fa-f]{6}$", options: .regularExpression) != nil
        } : named
        try require(hexFields.count == 1, "Only the native RGB hex field may receive a color value")
        hexFields[0].click()
        hexFields[0].typeKey("a", modifierFlags: .command)
        hexFields[0].typeText(hex)
        hexFields[0].typeKey(.return, modifierFlags: [])
        try waitUntil("The edited role did not persist its sRGB color") {
            let colors = try self.fixture.preference("statusAccentOverrides.v1") as? [String: String]
            return colors?[role] == hex
        }
        panel.typeKey("w", modifierFlags: .command)
        try waitUntil("The app-owned color panel did not close") { !panel.exists }
    }

    private func assertColor(_ hex: String, in element: XCUIElement, minimumPixels: Int = 12) throws {
        let screenshot = element.screenshot()
        guard let source = CGImageSourceCreateWithData(screenshot.pngRepresentation as CFData, nil),
              let original = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let value = UInt32(hex, radix: 16) else { throw UITestFailure("Could not inspect the synthetic app screenshot") }
        let width = original.width
        let height = original.height
        try require(width > 0 && height > 0 && height <= 8_000_000 / width,
                    "Only bounded app-owned screenshots may be inspected")
        let target = [CGFloat((value >> 16) & 255), CGFloat((value >> 8) & 255), CGFloat(value & 255)]
        // Normalize decoded pixels to explicit sRGB RGBA; sampling and acceptance thresholds are unchanged.
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let matches = try bytes.withUnsafeMutableBytes { raw -> Int in
            guard let context = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: colorSpace,
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { throw UITestFailure("Could not normalize the synthetic app screenshot") }
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            context.draw(original, in: CGRect(x: 0, y: 0, width: width, height: height))
            let buffer = raw.bindMemory(to: UInt8.self)
            var count = 0
            for y in stride(from: 0, to: height, by: 2) {
                for x in stride(from: 0, to: width, by: 2) {
                    let offset = (y * width + x) * 4
                    if (0..<3).allSatisfy({ abs(CGFloat(buffer[offset + $0]) - target[$0]) <= 18 }) {
                        count += 1
                        if count >= minimumPixels { return count }
                    }
                }
            }
            return count
        }
        if matches >= minimumPixels { return }
        throw UITestFailure("The requested status color was not rendered in the owned app element")
    }

    private func capture(_ element: XCUIElement, named filename: String) throws {
        // No desktop screenshots, Connection paths, Diagnostics or clipboard.
        if filename.hasPrefix("usage-") {
            try require(fixture.scenario == "usage"
                        && identified("token-usage-page", in: element).exists
                        && !identified("overview-page", in: element).exists
                        && !identified("connection-menu-bar-reset", in: element).exists
                        && !identified("menu-bar-layout", in: element).exists
                        && !identified("copy-diagnostics", in: element).exists
                        && !identified("about-version", in: element).exists,
                        "Usage artifacts may contain only the fixed synthetic aggregate page")
        } else if filename.hasPrefix("dashboard-") {
            try require(identified("overview-page", in: element).exists
                        && !identified("connection-menu-bar-reset", in: element).exists
                        && !identified("menu-bar-layout", in: element).exists
                        && !identified("copy-diagnostics", in: element).exists
                        && !identified("about-version", in: element).exists,
                        "Dashboard artifacts may contain only the Overview page")
        } else {
            try require(identified("quota-popover-header", in: element).exists,
                        "Popover artifacts must be cropped to the application's own surface")
        }
        try fixture.writeArtifact(element.screenshot().pngRepresentation, named: filename)
    }

    // MARK: - Recovery: click-functional acceptance and separate keyboard evidence

    private func exerciseRecoveryByClick(_ destination: UIPage) throws -> XCUIElement {
        let popover = try currentPopover()
        let button = try uniqueIdentified("quota-recovery-button", in: popover)
        try require(button.elementType == .button && button.isEnabled && button.isHittable,
                    "Recovery must be an independent visible enabled button, not the ignored banner text")
        XCTAssertEqual(button.label.isEmpty ? button.title : button.label, language.recovery(destination))
        let before = try fixture.requestCount()
        let cacheBefore = try fixture.cacheFingerprint()
        button.click()
        let dashboard = try dashboardWindow()
        let marker = destination == .connection
            ? identified("connection-menu-bar-reset", in: dashboard)
            : elementWithText(language.copyDiagnostics, in: dashboard)
        try require(marker.waitForExistence(timeout: 5), "Recovery opened the wrong Dashboard section")
        try waitForSettledRequests()
        XCTAssertEqual(try fixture.requestCount(), before, "Recovery navigation must not request quota")
        XCTAssertEqual(try fixture.cacheFingerprint(), cacheBefore, "Recovery navigation must not rewrite the fixture cache")
        try require(!identified("quota-popover-header", in: application).exists,
                    "Recovery must close the popover when Dashboard opens")
        return dashboard
    }

    private func capturePendingKeyboardDiagnostic(
        button: XCUIElement, destination: UIPage, popover: XCUIElement
    ) throws {
        // Diagnostic only: never turn missing AX permission into a skip/pass,
        // prompt, settings change, click-as-keyboard substitution, or unverified focus claim.
        // XCTest owns these events; only the fixture app's surface is captured.
        var tooltipVerified = false
        var tooltipMatches: [[String: Any]] = []
        var helpTagCount = 0
        var helpTagTextCounts: [Int] = []
        var helpTagCompleteMatches: [Bool] = []
        var afterTabsFocus = ReadOnlyFocusStage.unavailableFlags
        try withoutRequests("Collecting keyboard-only focus evidence") {
            button.hover()
            let help = application.descendants(matching: .any).matching(NSPredicate(
                format: "label == %@ OR title == %@ OR value == %@",
                language.recoveryHelp(destination), language.recoveryHelp(destination),
                language.recoveryHelp(destination)
            ))
            tooltipVerified = help.firstMatch.waitForExistence(timeout: 5) && help.count == 1
            tooltipMatches = help.allElementsBoundByIndex.prefix(4).map { element in
                ["elementType": element.elementType.rawValue,
                 "width": element.frame.width, "height": element.frame.height,
                 "labelMatches": element.label == language.recoveryHelp(destination),
                 "titleMatches": element.title == language.recoveryHelp(destination),
                 "valueMatches": element.value as? String == language.recoveryHelp(destination)]
            }
            // A native tooltip may split its text into accessible lines. Only
            // inspect a bounded help-tag subtree belonging to this fixture AUT;
            // whitespace normalization must still preserve the complete text.
            let tags = application.helpTags
            helpTagCount = tags.count
            if helpTagCount <= 4 {
                let expected = normalizedWhitespace(language.recoveryHelp(destination))
                for tag in tags.allElementsBoundByIndex {
                    let texts = tag.staticTexts
                    helpTagTextCounts.append(texts.count)
                    guard texts.count <= 8 else {
                        helpTagCompleteMatches.append(false)
                        continue
                    }
                    let fragments = texts.allElementsBoundByIndex.sorted {
                        if $0.frame.minY != $1.frame.minY { return $0.frame.minY < $1.frame.minY }
                        return $0.frame.minX < $1.frame.minX
                    }.map { element in
                        if !element.label.isEmpty { return element.label }
                        if !element.title.isEmpty { return element.title }
                        return element.value as? String ?? ""
                    }
                    let candidates = [tag.label, tag.title, tag.value as? String ?? "", fragments.joined(separator: " ")]
                    helpTagCompleteMatches.append(candidates.contains { normalizedWhitespace($0) == expected })
                }
            }
            tooltipVerified = tooltipVerified || (helpTagCount == 1 && helpTagCompleteMatches == [true])
            let header = try uniqueIdentified("quota-popover-header", in: popover)
            try require(header.buttons.count == 0, "Only the noninteractive header may activate the popover window")
            // Observe whether this existing static-content click actually
            // makes the popover key. Do not add activation/focus operations.
            _ = captureReadOnlyFocusObservation(.beforeHeader)
            header.click()
            try capture(popover, named: "popover-keyboard-focus-0.png")
            for step in 1...6 {
                application.typeKey(.tab, modifierFlags: [])
                try capture(try currentPopover(), named: "popover-keyboard-focus-\(step).png")
            }
            afterTabsFocus = captureReadOnlyFocusObservation(.afterTabs)
        }
        try fixture.writeReport("keyboard-navigation-probe.json", fields: [
            "method": "xctest-tab-after-window-activation", "tabCount": 6,
            "windowActivation": "noninteractive-header-click",
            "runnerFullKeyboardAccessEnabled": NSApplication.shared.isFullKeyboardAccessEnabled,
            "directAXTrust": AXIsProcessTrusted(), "localizedTooltipVerified": tooltipVerified,
            "matchingTooltipElements": tooltipMatches,
            "helpTagCount": helpTagCount, "helpTagTextCounts": helpTagTextCounts,
            "helpTagCompleteMatches": helpTagCompleteMatches,
            "nextProbe": "not-attempted-keyboard-acceptance-pending",
            "activationVerified": false, "keyboardAcceptance": "pending",
            "localizedTooltipAcceptance": "pending-hosted-runner",
            "usedForClickFunctionalAcceptance": false, "permissionPromptsRequested": false,
            "rawTestResultsUploaded": false,
        ])
        let focusTargetVerified = afterTabsFocus["focusedElementIsRecoveryButton"] == true
        try fixture.writeReport("keyboard-activation-probe.json", fields: [
            "method": "not-attempted-keyboard-acceptance-pending",
            "spaceAttempted": false, "focusTargetVerified": focusTargetVerified,
            "activationObserved": false, "destinationObserved": false,
            "popoverClosedObserved": false,
            "pendingReason": focusTargetVerified ? "acceptance-policy-pending" : "recovery-focus-not-proven",
            "keyboardAcceptance": "pending", "usedForClickFunctionalAcceptance": false,
            "requestsAndCacheUnchanged": true, "completeRecoverySmoke": false,
            "localizedTooltipVerified": tooltipVerified,
            "localizedTooltipAcceptance": "pending-hosted-runner",
            "permissionPromptsRequested": false,
        ])
    }

    private func captureReadOnlyFocusObservation(_ stage: ReadOnlyFocusStage) -> [String: Bool] {
        guard fixture.readOnlyFocusProbeEnabled else { return ReadOnlyFocusStage.unavailableFlags }
        var flags = ReadOnlyFocusStage.unavailableFlags
        do {
            try fixture.requestReadOnlyFocusObservation(stage)
            let deadline = Date().addingTimeInterval(2)
            repeat {
                if let observed = try fixture.readReadOnlyFocusObservation(stage) {
                    flags = observed
                    break
                }
                RunLoop.current.run(until: min(deadline, Date().addingTimeInterval(0.025)))
            } while Date() < deadline
        } catch {
            // No raw errors/paths, XCTFail, skip, additional input, or replacement
            // error. Missing diagnostic data must not hide the original recovery
            // failure; all state flags are unknown unless observationAvailable.
        }
        do {
            try fixture.writeReadOnlyFocusArtifact(flags, stage: stage)
        } catch {
            print("CIReadOnlyFocusDiagnosticArtifactSaved=false")
        }
        return flags
    }

    private func normalizedWhitespace(_ value: String) -> String {
        value.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private func ownedApplicationPID() throws -> pid_t {
        // Bundle-scoped enumeration only, never systemwide AX or arbitrary apps.
        let instances = NSRunningApplication.runningApplications(withBundleIdentifier: fixture.bundleID)
        try require(instances.count == 1, "The isolated fixture must own exactly one production app instance")
        let running = instances[0]
        guard let bundleURL = running.bundleURL, let executableURL = running.executableURL else {
            throw UITestFailure("The fixture application's public bundle metadata is unavailable")
        }
        _ = try SyntheticFixture.registeredPath(bundleURL.path, expected: fixture.applicationURL.path)
        _ = try SyntheticFixture.registeredPath(executableURL.path, expected: fixture.applicationBinaryURL.path)
        guard let bundle = Bundle(url: bundleURL) else { throw UITestFailure("The fixture product bundle is invalid") }
        XCTAssertEqual(bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String, fixture.expectedVersion)
        XCTAssertEqual(bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String, fixture.expectedBuild)
        return running.processIdentifier
    }

    private func assertStartupReadOnly(in dashboard: XCUIElement) throws {
        try withoutRequests("Opening the Startup page") {
            try selectPage(.startup, in: dashboard)
            let toggle = try uniqueIdentified("launch-at-login-toggle", in: dashboard)
            try require(!toggle.isEnabled,
                        "The disposable app outside Applications must never mutate Login Items")
            try require(!identified("launch-at-login-error", in: dashboard).exists,
                        "Reading system status must not invent an operation failure")
        }
    }

    private func chooseSyntheticExecutable(in dashboard: XCUIElement) throws {
        let chooseButton = try commandButton(language.choose, in: dashboard)
        try reveal(chooseButton, in: dashboard)
        chooseButton.click()
        try waitUntil("The native Open panel must use the application's chosen language") {
            self.application.buttons.matching(NSPredicate(
                format: "label == %@ OR title == %@", self.language.choose, self.language.choose
            )).allElementsBoundByIndex.contains { $0.isHittable }
        }
        // Go to Folder targets a single manifest-validated file. No shell,
        // clipboard, Finder navigation, automatic lookup or login command.
        application.typeKey("g", modifierFlags: [.command, .shift])
        let pathFields = application.textFields.matching(NSPredicate(
            format: "identifier == %@", "PathTextField"
        ))
        try waitUntil("The native Go to Folder field did not become actionable") {
            guard pathFields.count == 1 else { return false }
            let candidate = pathFields.element(boundBy: 0)
            return candidate.exists && candidate.isHittable && candidate.isEnabled
        }
        try require(pathFields.count == 1,
                    "The identified native Go to Folder field must be unambiguous")
        let pathField = pathFields.element(boundBy: 0)
        pathField.click()
        pathField.typeKey("a", modifierFlags: .command)
        pathField.typeText(fixture.executable.path)
        pathField.typeKey(.return, modifierFlags: [])
        try waitUntil("Go to Folder did not return to the native Open panel") {
            !pathField.exists || !pathField.isHittable
        }
        try require(application.state == .runningForeground,
                    "The isolated application must own the native Open panel")
        try require(chooseButton.exists && !chooseButton.isHittable,
                    "The modal Open panel must still block the underlying Choose control")
        // This Return accepts only the native file chooser's default action.
        // Recovery-button keyboard acceptance remains a separate pending gate.
        application.typeKey(.return, modifierFlags: [])
    }

    private func selectedQuotaPreference() throws -> Data {
        guard let data = try fixture.preference("menuBarQuotaSelection.v2") as? Data else {
            throw UITestFailure("The normal application launch must migrate the legacy weekly preference")
        }
        return data
    }

    private func shortName(_ name: String) -> String {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.count > 30 ? String(normalized.prefix(29)) + "…" : normalized
    }

    private func waitUntil(_ message: String, timeout: TimeInterval = 5, condition: () throws -> Bool) throws {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if try condition() { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        } while Date() < deadline
        throw UITestFailure(message)
    }

    private func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        guard try condition() else { throw UITestFailure(message) }
    }

    private static let colorRoles = ["healthy", "warning", "critical", "error"]
    private static let nonColorPreferenceKeys = [
        "menuBarQuotaSelection.v2", "menuBarLayout.v1", "identityMode", "hasChosenIdentityMode",
        "manualCodexPath", "refreshInterval", "theme", "language", "tokenUsageChartStyle.v1"
    ]
}

// MARK: - Test-only fixture contract; no product imports or launch backdoors

private struct UITestFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

private extension CGPoint {
    func equalToWithinOnePoint(_ other: CGPoint) -> Bool {
        abs(x - other.x) <= 1 && abs(y - other.y) <= 1
    }
}

private enum ReadOnlyFocusStage: String, CaseIterable {
    case beforeHeader = "before-header"
    case afterTabs = "after-tabs"
    case afterSpace = "after-space"

    var requestName: String { "focus-\(rawValue).request" }
    var responseName: String { "focus-\(rawValue).response.json" }
    var artifactName: String { "focus-observation-\(rawValue).json" }

    static let unavailableFlags: [String: Bool] = [
        "observationAvailable": false, "instrumentedAUT": true,
        "readOnlyDiagnostic": true, "productRecoveryVerified": false,
        "applicationActive": false, "applicationHasKeyWindow": false,
        "popoverShown": false, "popoverWindowAvailable": false,
        "popoverIsKeyWindow": false, "applicationKeyWindowIsPopover": false,
        "focusedElementAvailable": false, "focusedElementIdentityKnown": false,
        "focusedElementIdentityUnknown": true, "focusedElementIsRecoveryButton": false,
    ]
}
private enum UIPage { case overview, usage, providers, connection, display, startup, diagnostics, about }
private enum UITheme: String, CaseIterable { case system, terminalDark, terminalLight }
private enum UITokenRange { case sevenDays, thirtyDays, all, custom }
private enum UITokenChartStyle: String { case bar, line }

private enum UILanguage: String, CaseIterable {
    case english, simplifiedChinese
    private var chinese: Bool { self == .simplifiedChinese }
    var artifactName: String { chinese ? "zh-Hans" : "en" }
    var locale: Locale { Locale(identifier: artifactName) }
    var dashboard: String { chinese ? "仪表盘" : "Dashboard" }
    var quit: String { chinese ? "退出 Codex94" : "Quit Codex94" }
    var refresh: String { chinese ? "刷新" : "Refresh" }
    var refreshing: String { chinese ? "正在刷新" : "Refreshing" }
    var connectionFailed: String { chinese ? "无法读取额度" : "Could not read quota" }
    var cachedStatus: String { chinese ? "缓存数据" : "Cached data" }
    var nextAttemptPrefix: String { chinese ? "下次自动尝试：" : "Next automatic attempt: " }
    var openProviderSettings: String { chinese ? "选择监控服务…" : "Choose services…" }
    var choose: String { chinese ? "选择…" : "Choose…" }
    var quotaModel: String { chinese ? "额度模型" : "Quota model" }
    var menuBarQuota: String { chinese ? "菜单栏额度" : "Menu bar quota" }
    var weekly: String { chinese ? "每周" : "Weekly" }
    var fiveHourChoice: String { chinese ? "5时" : "5h" }
    var automatic: String { chinese ? "自动" : "Auto" }
    var languageLabel: String { chinese ? "语言" : "Language" }
    var themeLabel: String { chinese ? "明暗模式" : "Appearance" }
    var copyDiagnostics: String { chinese ? "复制脱敏诊断" : "Copy redacted diagnostics" }
    var notExecutable: String { chinese ? "Codex 文件不可执行" : "Codex is not executable" }
    var fallback: String { chinese ? "已保存额度暂不可用；当前显示自动" : "Saved quota unavailable; showing Auto" }
    var loginGuidance: String {
        chinese ? "请先在 Codex 中登录，再回到 Codex94 点击刷新。Codex94 不会代你执行登录。"
            : "Sign in in Codex, then return to Codex94 and choose Refresh. Codex94 does not sign in for you."
    }
    func page(_ page: UIPage) -> String {
        switch page {
        case .overview: chinese ? "总览" : "Overview"
        case .usage: chinese ? "Token 统计" : "Token usage"
        case .providers: chinese ? "服务" : "Services"
        case .connection: chinese ? "连接" : "Connection"
        case .display: chinese ? "显示" : "Display"
        case .startup: chinese ? "启动" : "Startup"
        case .diagnostics: chinese ? "诊断" : "Diagnostics"
        case .about: chinese ? "关于 Codex94" : "About Codex94"
        }
    }
    func tokenRange(_ range: UITokenRange) -> String {
        switch range {
        case .sevenDays: chinese ? "7 天" : "7 days"
        case .thirtyDays: chinese ? "30 天" : "30 days"
        case .all: chinese ? "全部返回" : "All returned"
        case .custom: chinese ? "自选日期" : "Custom"
        }
    }
    func tokenChartStyle(_ style: UITokenChartStyle) -> String {
        switch style {
        case .bar: chinese ? "柱状图" : "Bar chart"
        case .line: chinese ? "折线图" : "Line chart"
        }
    }
    func theme(_ theme: UITheme) -> String {
        switch theme {
        case .system: chinese ? "跟随系统" : "Follow System"
        case .terminalDark: chinese ? "深色" : "Dark"
        case .terminalLight: chinese ? "浅色" : "Light"
        }
    }
    func layout(_ rawValue: String) -> String {
        switch rawValue {
        case "percentageOnly": chinese ? "仅百分比" : "Percentage Only"
        case "ringOnly": chinese ? "仅圆环" : "Ring Only"
        case "dualWindow": chinese ? "5 小时 + 每周" : "5-hour + weekly"
        default: chinese ? "圆环 + 百分比" : "Ring + Percentage"
        }
    }
    func colorLabel(_ role: String) -> String {
        switch role {
        case "healthy": chinese ? "50–100% · 充足" : "50–100% · Healthy"
        case "warning": chinese ? "20–49% · 偏低" : "20–49% · Warning"
        case "critical": chinese ? "0–19% · 紧张" : "0–19% · Critical"
        default: chinese ? "不可用 · 无成功数据" : "Unavailable · No successful data"
        }
    }
    func recovery(_ page: UIPage) -> String {
        page == .connection ? (chinese ? "打开连接设置" : "Open Connection")
            : (chinese ? "打开诊断" : "Open Diagnostics")
    }
    func recoveryHelp(_ page: UIPage) -> String {
        if page == .connection {
            return chinese ? "打开连接设置，不会请求额度。" : "Open Connection settings without requesting quota."
        }
        return chinese ? "打开本地诊断页面，不会请求额度。" : "Open the local diagnostics page without requesting quota."
    }
}

private struct SyntheticFixture {
    let root: URL
    let scenario: String
    let bundleID: String
    let expectedVersion: String
    let expectedBuild: String
    let sourceRevision: String
    let executable: URL
    let invalidExecutable: URL
    let modeURL: URL
    let requestLogURL: URL
    let claudeExecutable: URL?
    let claudeModeURL: URL?
    let claudeRequestLogURL: URL?
    let claudeConfigDirectory: URL?
    let artifacts: URL
    let applicationURL: URL
    let applicationBinaryURL: URL
    let candidateBinarySHA256: String
    let readOnlyFocusProbeEnabled: Bool
    let quotaCacheURL: URL
    let sparkName: String
    let longName: String
    let resetsAt: [String: TimeInterval]
    let timeZone: TimeZone
    let initialPreferences: [String: Any]
    let selfCheckRateLimits: Int
    let selfCheckTokenUsage: Int

    static func load(expectedScenario: String) throws -> SyntheticFixture {
        let environment = ProcessInfo.processInfo.environment
        guard environment["GITHUB_ACTIONS"] == "true",
              environment["RUNNER_ENVIRONMENT"] == "github-hosted",
              environment["RUNNER_OS"] == "macOS", getuid() != 0,
              let rootPath = environment["CODEX94_UI_FIXTURE_ROOT"] else {
            throw UITestFailure("UI smoke tests require a preseeded, fresh GitHub-hosted Mac; local execution is refused")
        }
        // Foundation's resolvingSymlinksInPath also abbreviates /private/tmp
        // to /tmp. That spelling change is not a symlink in our fixture. Use
        // POSIX identity instead, keeping /private/tmp as the sole authority.
        let components = rootPath.split(separator: "/", omittingEmptySubsequences: false)
        let name: String
        if components.count == 4, components[0].isEmpty,
           components[1] == "private", components[2] == "tmp" {
            name = String(components[3])
        } else if components.count == 3, components[0].isEmpty, components[1] == "tmp" {
            name = String(components[2])
        } else {
            throw UITestFailure("The synthetic fixture root is outside the exact private temporary directory")
        }
        guard name.hasPrefix("codex94-ui-v1-"), name.count > "codex94-ui-v1-".count else {
            throw UITestFailure("The synthetic fixture root is not an approved canonical temporary directory")
        }
        let canonicalRoot = try registeredPath(rootPath, expected: "/private/tmp/" + name)
        let root = URL(fileURLWithPath: canonicalRoot, isDirectory: true)
        try validate(root, type: .typeDirectory, mode: 0o700)
        let manifestURL = root.appendingPathComponent("manifest.json")
        let manifest = try readJSON(manifestURL, maximumBytes: 131_072)
        guard manifest["schemaVersion"] as? Int == 1,
              manifest["scenario"] as? String == expectedScenario,
              ["display", "recovery", "usage", "floating", "providers"].contains(expectedScenario),
              manifest["initialQuotaMode"] as? String == (expectedScenario == "floating" ? "serverError" : "normal"),
              manifest["fixtureRoot"] as? String == root.path,
              manifest["bundleID"] as? String == "com.defyan94.codex94",
              let runner = manifest["runner"] as? [String: String],
              runner == ["environment": "github-hosted", "os": "macOS"],
              let expectedVersion = manifest["expectedVersion"] as? String,
              expectedVersion.range(
                  of: #"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$"#,
                  options: .regularExpression
              ) != nil,
              let expectedBuild = manifest["expectedBuild"] as? String,
              expectedBuild.range(of: #"^[1-9][0-9]*$"#, options: .regularExpression) != nil,
              let sourceRevision = manifest["sourceRevision"] as? String,
              sourceRevision.range(of: "^[0-9a-f]{40}$", options: .regularExpression) != nil,
              let initial = manifest["initialPreferences"] as? [String: Any],
              let rawResets = manifest["resetsAt"] as? [String: NSNumber],
              let sparkName = manifest["sparkName"] as? String,
              let longName = manifest["longName"] as? String,
              manifest["timeZoneIdentifier"] as? String == "system" else {
            throw UITestFailure("The synthetic fixture manifest does not match the approved UI contract")
        }
        func child(_ key: String, _ name: String, directory: Bool = false) throws -> URL {
            let url = root.appendingPathComponent(name, isDirectory: directory)
            guard manifest[key] as? String == url.path else { throw UITestFailure("A fixture path escaped its exact allowlist") }
            try validate(url, type: directory ? .typeDirectory : .typeRegular, mode: directory ? 0o700 : nil)
            return url
        }
        let control = root.appendingPathComponent("control", isDirectory: true)
        try validate(control, type: .typeDirectory, mode: 0o700)
        let executable = try child("executable", "codex")
        let invalidExecutable = try child("invalidExecutable", "invalid-codex")
        let modeURL = try child("modePath", "control/mode.json")
        let requestLogURL = try child("requestLogPath", "request-log.jsonl")
        var claudeExecutable: URL?
        var claudeModeURL: URL?
        var claudeRequestLogURL: URL?
        var claudeConfigDirectory: URL?
        if expectedScenario == "providers" {
            let fake = try child("claudeExecutable", "claude")
            try validate(fake, type: .typeRegular, mode: 0o700)
            guard FileManager.default.isExecutableFile(atPath: fake.path),
                  let expectedHash = manifest["claudeExecutableSHA256"] as? String,
                  let isolation = manifest["claudeIsolation"] as? [String: Any],
                  Set(isolation.keys) == Set(["realConfigurationAbsent", "knownExecutablesAbsent"]),
                  isolation.values.allSatisfy({ value in
                      guard let number = value as? NSNumber else { return false }
                      return CFGetTypeID(number) == CFBooleanGetTypeID() && number.boolValue
                  }) else {
                throw UITestFailure("Providers require a private fake Claude and proven empty native Claude state")
            }
            let bytes = try read(fake, maximumBytes: 131_072)
            let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            guard hash == expectedHash else { throw UITestFailure("The fake Claude differs from its prepared hash") }
            claudeExecutable = fake
            claudeModeURL = try child("claudeModePath", "control/claude-mode.json")
            claudeRequestLogURL = try child("claudeRequestLogPath", "claude-request-log.jsonl")
            try validate(claudeModeURL!, type: .typeRegular, mode: 0o600)
            try validate(claudeRequestLogURL!, type: .typeRegular, mode: 0o600)
            // The synthetic Claude Code state file lives outside HOME and is
            // handed to the AUT only through CLAUDE_CONFIG_DIR.
            claudeConfigDirectory = try child("claudeConfigDirectory", "control/claude-config", directory: true)
            try validate(claudeConfigDirectory!, type: .typeDirectory, mode: 0o700)
            let stateFile = claudeConfigDirectory!.appendingPathComponent(".claude.json")
            try validate(stateFile, type: .typeRegular, mode: 0o600)
            guard !(try read(stateFile, maximumBytes: 65_536)).isEmpty else {
                throw UITestFailure("The synthetic Claude usage cache must not be empty")
            }
            guard try read(claudeRequestLogURL!, maximumBytes: 1_048_576).isEmpty else {
                throw UITestFailure("Claude usage must not run during fixture preparation")
            }
        } else if ["claudeExecutable", "claudeExecutableSHA256", "claudeModePath", "claudeRequestLogPath", "claudeIsolation",
                   "claudeConfigDirectory"]
            .contains(where: { manifest[$0] != nil }) {
            throw UITestFailure("Claude fixture paths are restricted to the Providers scenario")
        }
        let artifacts = try child("artifactDirectory", "artifacts", directory: true)
        let testEntitlements = try child("testEntitlements", "ui-test.entitlements")
        try validateRunnerPermissions(
            manifest: manifest, declaration: testEntitlements, control: control, artifacts: artifacts
        )
        let readOnlyFocusProbeEnabled = try validateReadOnlyFocusProbe(
            manifest: manifest, root: root, scenario: expectedScenario
        )
        guard let artifactPath = environment["CODEX94_UI_ARTIFACT_ROOT"] else {
            throw UITestFailure("The UI artifact environment must match the exact manifest directory")
        }
        _ = try registeredPath(artifactPath, expected: artifacts.path)
        let applicationURL = root.appendingPathComponent("DerivedData/Build/Products/Debug/Codex94.app", isDirectory: true)
        guard manifest["applicationProduct"] as? String == applicationURL.path else {
            throw UITestFailure("The build product path must match the pre-launch manifest")
        }
        try validate(applicationURL, type: .typeDirectory)
        let infoURL = applicationURL.appendingPathComponent("Contents/Info.plist")
        guard let info = try PropertyListSerialization.propertyList(
            from: read(infoURL, maximumBytes: 131_072), options: [], format: nil
        ) as? [String: Any],
              info["CFBundleIdentifier"] as? String == "com.defyan94.codex94",
              info["CFBundleShortVersionString"] as? String == expectedVersion,
              info["CFBundleVersion"] as? String == expectedBuild,
              info["CFBundleExecutable"] as? String == "Codex94" else {
            throw UITestFailure(
                "The exact fixture-root build product must be Codex94 \(expectedVersion) (\(expectedBuild))"
            )
        }
        let applicationBinaryURL = applicationURL.appendingPathComponent("Contents/MacOS/Codex94")
        guard FileManager.default.isExecutableFile(atPath: applicationBinaryURL.path) else {
            throw UITestFailure("The exact candidate application binary is not executable")
        }
        let candidateBytes = try read(applicationBinaryURL, maximumBytes: 268_435_456)
        let candidateBinarySHA256 = SHA256.hash(data: candidateBytes).map { String(format: "%02x", $0) }.joined()
        try validateApplicationPermissionSeparation(applicationURL)
        // This exact cache belongs to the application domain that prepare.py
        // proved absent before launch. It is read only after the CI/root guard,
        // never scanned, exported, restored or deleted by the test runner.
        // A sandboxed XCTest runner's Foundation home is its own container,
        // not the nonsandboxed AUT's home. Resolve only this UID's account
        // home metadata; never infer the AUT domain from a container path.
        let quotaCacheURL = try accountHomeDirectory()
            .appendingPathComponent("Library/Application Support/Codex94/quota-snapshot.json")
        guard let appPaths = manifest["applicationPaths"] as? [String: String],
              appPaths["quotaCache"] == quotaCacheURL.path else {
            throw UITestFailure("The pre-launch manifest must bind the exact synthetic application cache")
        }
        guard FileManager.default.isExecutableFile(atPath: executable.path),
              !FileManager.default.isExecutableFile(atPath: invalidExecutable.path),
              let expectedHash = manifest["executableSHA256"] as? String else {
            throw UITestFailure("Only the validated fake executable and deliberately non-executable fixture may be used")
        }
        let executableBytes = try read(executable, maximumBytes: 131_072)
        let actualHash = SHA256.hash(data: executableBytes).map { String(format: "%02x", $0) }.joined()
        guard actualHash == expectedHash else { throw UITestFailure("The fake executable differs from the prepared fixture") }
        let prepared = try readJSON(root.appendingPathComponent("prepared.json"), maximumBytes: 4_096)
        guard prepared["schemaVersion"] as? Int == 1, prepared["selfCheckRateLimits"] as? Int == 1,
              prepared["selfCheckTokenUsage"] as? Int == (expectedScenario == "usage" ? 1 : 0),
              Set(rawResets.keys) == Set(["codexWeekly", "sparkFiveHour", "sparkWeekly"]),
              rawResets["codexWeekly"]?.doubleValue == 2_000_000_000,
              rawResets["sparkFiveHour"]?.doubleValue == 2_000_003_600,
              rawResets["sparkWeekly"]?.doubleValue == 2_000_007_200,
              sparkName == "GPT-5.3-Codex-Spark",
              longName == String(repeating: "Synthetic Future Model ", count: 6) else {
            throw UITestFailure("The fake protocol self-check or fixed synthetic quota data is missing")
        }
        try validateTokenUsageFixture(manifest["tokenUsage"])
        return SyntheticFixture(
            root: root, scenario: expectedScenario, bundleID: "com.defyan94.codex94",
            expectedVersion: expectedVersion, expectedBuild: expectedBuild,
            sourceRevision: sourceRevision,
            executable: executable, invalidExecutable: invalidExecutable, modeURL: modeURL,
            requestLogURL: requestLogURL, claudeExecutable: claudeExecutable,
            claudeModeURL: claudeModeURL, claudeRequestLogURL: claudeRequestLogURL,
            claudeConfigDirectory: claudeConfigDirectory, artifacts: artifacts,
            applicationURL: applicationURL, applicationBinaryURL: applicationBinaryURL,
            candidateBinarySHA256: candidateBinarySHA256, readOnlyFocusProbeEnabled: readOnlyFocusProbeEnabled,
            quotaCacheURL: quotaCacheURL,
            sparkName: sparkName, longName: longName,
            resetsAt: rawResets.mapValues(\.doubleValue), timeZone: .autoupdatingCurrent,
            initialPreferences: initial, selfCheckRateLimits: 1,
            selfCheckTokenUsage: expectedScenario == "usage" ? 1 : 0
        )
    }

    private static func validateTokenUsageFixture(_ value: Any?) throws {
        guard let fixture = value as? [String: Any] else {
            throw UITestFailure("The fixed synthetic usage dataset is missing")
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let first = calendar.date(from: DateComponents(year: 2033, month: 4, day: 14)) else {
            throw UITestFailure("The fixed synthetic source dates are invalid")
        }
        let days: [[String: Any]] = (0..<35).map { index in
            let date = calendar.date(byAdding: .day, value: index, to: first)!
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            return [
                "startDate": String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!),
                "tokens": index == 31 ? 0 : (index + 1) * 1_000,
            ]
        }
        let expected: [String: Any] = [
            "summary": [
                "lifetimeTokens": 1_234_567, "peakDailyTokens": 450_000,
                "longestRunningTurnSec": 3_671, "currentStreakDays": 7, "longestStreakDays": 21,
            ],
            "dailyUsageBuckets": days,
        ]
        guard NSDictionary(dictionary: fixture).isEqual(to: expected) else {
            throw UITestFailure("Usage screenshots require the complete fixed synthetic dataset")
        }
    }

    func assertInitialPreferences() throws {
        for (key, expected) in initialPreferences {
            let actual = try preference(key)
            guard let actual, NSDictionary(dictionary: [key: actual]).isEqual(to: [key: expected]) else {
                throw UITestFailure("The synthetic application preferences were not seeded before launch")
            }
        }
        guard try preference("menuBarQuotaSelection.v2") == nil else {
            throw UITestFailure("Fresh legacy preference migration requires a new, unreused app domain")
        }
        if scenario == "floating" {
            guard try preference("floatingWindowPinned.v1") as? Bool == true,
                  try preference("floatingWindowPosition.v1") == nil else {
                throw UITestFailure("Floating smoke requires the default pinned state and no prior saved position")
            }
        }
        if scenario == "providers" {
            guard let syntheticCLIEnabled = try preference("claude.cliUsageEnabled.v1") as? NSNumber,
                  CFGetTypeID(syntheticCLIEnabled) == CFBooleanGetTypeID(), syntheticCLIEnabled.boolValue,
                  try preference("claude.popoverShowsFable.v1") == nil,
                  try preference("codexMonitoringEnabled.v1") as? Bool == true,
                  try preference("claudeMonitoringEnabled.v1") as? Bool == false,
                  try preference("menuBarServiceMode.v1") as? String == "single",
                  try preference("primaryProvider.v1") as? String == "codex" else {
                throw UITestFailure("Providers must start Codex-only with explicit synthetic CLI opt-in and no saved Fable option")
            }
        }
        try assertSafePreferences()
    }

    func assertSafePreferences() throws {
        let path = try preference("manualCodexPath") as? String
        let registered = path.map { reported in
            [executable.path, invalidExecutable.path].contains { expected in
                (try? Self.registeredPath(reported, expected: expected)) == expected
            }
        } ?? false
        guard try preference("identityMode") as? String == "quotaOnly",
              try preference("hasChosenIdentityMode") as? Bool == true,
              try preference("refreshInterval") as? Int == 30,
              registered else {
            throw UITestFailure("Synthetic quota-only/manual-path/30-minute fixture boundaries changed")
        }
        if scenario == "providers" {
            // The smoke itself turns the synthetic CLI opt-in off and back on
            // through the Services toggle, so only its boolean type is fixed here;
            // assertInitialPreferences requires it to start on and the smoke
            // asserts that it ends on.
            guard let syntheticCLIEnabled = try preference("claude.cliUsageEnabled.v1") as? NSNumber,
                  CFGetTypeID(syntheticCLIEnabled) == CFBooleanGetTypeID(),
                  try preference("claude.refreshInterval.v1") as? Int == 30,
                  try preference("codexMonitoringEnabled.v1") is Bool,
                  try preference("claudeMonitoringEnabled.v1") is Bool,
                  let mode = try preference("menuBarServiceMode.v1") as? String,
                  ["single", "compactBoth", "both"].contains(mode) else {
                throw UITestFailure("Providers must retain the 30-minute fixture policy and a boolean synthetic CLI opt-in")
            }
            if let showsFable = try preference("claude.popoverShowsFable.v1") {
                guard let number = showsFable as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else {
                    throw UITestFailure("The optional Fable presentation preference must be a strict boolean")
                }
            }
        }
        guard let style = try preference("tokenUsageChartStyle.v1") as? String,
              UITokenChartStyle(rawValue: style) != nil else {
            throw UITestFailure("The synthetic chart style must remain bar or line")
        }
    }

    func preference(_ key: String) throws -> Any? {
        var allowed: Set<String> = [
            "menuBarQuotaSelection.v2", "menuBarLayout.v1", "statusAccentOverrides.v1", "displayMode",
            "identityMode", "hasChosenIdentityMode", "manualCodexPath", "refreshInterval", "theme", "language",
            "tokenUsageChartStyle.v1"
        ]
        if scenario == "display" {
            allowed.formUnion(["interfaceTheme.v1", "popoverTheme.v1"])
        }
        if scenario == "floating" {
            allowed.formUnion(["floatingWindowPinned.v1", "floatingWindowPosition.v1"])
        }
        if scenario == "providers" {
            allowed.formUnion(["codexMonitoringEnabled.v1", "claudeMonitoringEnabled.v1",
                               "menuBarServiceMode.v1", "primaryProvider.v1", "floatingProvider.v1",
                               "claude.refreshInterval.v1", "claude.cliUsageEnabled.v1", "claude.popoverShowsFable.v1"])
        }
        guard allowed.contains(key) else { throw UITestFailure("Refuse to read a non-allowlisted preference key") }
        // Exact AUT/current-user/any-host domain only; no runner-container,
        // global-default or ByHost fallback. The UI runner needs the matching
        // read-only shared-preference entitlement. Missing access must fail the
        // pre-launch seed assertions, never trigger permission or data writes.
        // Do not synchronize, enumerate, export or mutate the preference domain.
        return CFPreferencesCopyValue(
            key as CFString, bundleID as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost
        )
    }

    func preferenceSnapshot(keys: [String]) throws -> NSDictionary {
        var values: [String: Any] = [:]
        for key in keys { values[key] = try preference(key) ?? NSNull() }
        return NSDictionary(dictionary: values)
    }

    func floatingPosition() throws -> [String: Double]? {
        guard scenario == "floating" else { throw UITestFailure("Saved floating position is scenario-scoped") }
        guard let value = try preference("floatingWindowPosition.v1") else { return nil }
        guard let bytes = value as? Data, bytes.count <= 1_024,
              let position = try JSONSerialization.jsonObject(with: bytes) as? [String: NSNumber],
              Set(position.keys) == Set(["x", "y"]),
              position.values.allSatisfy({ CFGetTypeID($0) != CFBooleanGetTypeID() && $0.doubleValue.isFinite }) else {
            throw UITestFailure("Floating position must contain only the two finite saved coordinates")
        }
        return position.mapValues(\.doubleValue)
    }

    func cacheFingerprint() throws -> NSDictionary {
        guard FileManager.default.fileExists(atPath: quotaCacheURL.path) else {
            return ["exists": false] as NSDictionary
        }
        try Self.validate(quotaCacheURL, type: .typeRegular, mode: 0o600)
        let bytes = try Self.read(quotaCacheURL, maximumBytes: 1_048_576)
        let info = try FileManager.default.attributesOfItem(atPath: quotaCacheURL.path)
        guard let modified = info[.modificationDate] as? Date,
              let inode = info[.systemFileNumber] as? NSNumber else {
            throw UITestFailure("The synthetic quota cache metadata is unavailable")
        }
        return [
            "exists": true,
            "sha256": SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined(),
            "modified": modified, "inode": inode,
        ] as NSDictionary
    }

    func claudeCacheFingerprint() throws -> NSDictionary {
        guard scenario == "providers", let directory = claudeConfigDirectory,
              directory == root.appendingPathComponent("control/claude-config", isDirectory: true) else {
            throw UITestFailure("Claude cache inspection is restricted to the fixed Providers fixture")
        }
        try Self.validate(directory, type: .typeDirectory, mode: 0o700)
        let file = directory.appendingPathComponent(".claude.json")
        try Self.validate(file, type: .typeRegular, mode: 0o600)
        let bytes = try Self.read(file, maximumBytes: 65_536)
        let info = try FileManager.default.attributesOfItem(atPath: file.path)
        guard let modified = info[.modificationDate] as? Date,
              let inode = info[.systemFileNumber] as? NSNumber else {
            throw UITestFailure("The synthetic Claude cache metadata is unavailable")
        }
        return [
            "sha256": SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined(),
            "modified": modified, "inode": inode,
        ] as NSDictionary
    }

    func cacheFetchedAt() throws -> Date {
        try Self.validate(quotaCacheURL, type: .typeRegular, mode: 0o600)
        let cache = try Self.readJSON(quotaCacheURL, maximumBytes: 1_048_576)
        guard cache["version"] as? Int == 2,
              let rawDate = cache["fetchedAt"] as? String,
              let date = ISO8601DateFormatter().date(from: rawDate) else {
            throw UITestFailure("The synthetic successful cache has no valid fetch timestamp")
        }
        return date
    }

    func setMode(_ mode: String, defaultUsedPercent: Int = 68, includeSpark: Bool = true) throws {
        guard ["normal", "notLoggedIn", "serverError", "longName", "slow"].contains(mode),
              (0...100).contains(defaultUsedPercent) else { throw UITestFailure("Invalid synthetic quota mode") }
        try Self.validate(modeURL, type: .typeRegular)
        let data = try JSONSerialization.data(withJSONObject: [
            "mode": mode, "defaultUsedPercent": defaultUsedPercent,
            "sparkUsedPercent": 12, "includeSpark": includeSpark
        ], options: [.sortedKeys])
        // This is the sole mutable input file, inside the freshly owned fixture.
        // Atomic replacement does not alter the app's cache or request log.
        try data.write(to: modeURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: modeURL.path)
    }

    func requestCount() throws -> Int { try requestEvents().filter { $0 == "rateLimits" }.count }

    func tokenUsageRequestCount() throws -> Int { try requestEvents().filter { $0 == "tokenUsage" }.count }

    func claudeUsageRequestCount() throws -> Int {
        guard scenario == "providers", let claudeRequestLogURL else {
            throw UITestFailure("Claude request accounting is Providers-only")
        }
        let data = try Self.read(claudeRequestLogURL, maximumBytes: 1_048_576)
        guard let text = String(data: data, encoding: .utf8) else { throw UITestFailure("Invalid bounded Claude log") }
        // Ignore an unfinished last line until its newline is appended. Empty
        // complete lines and unknown fields are rejected, not counted as usage.
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).dropLast()
        for line in lines {
            guard !line.isEmpty, let value = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  Set(value.keys) == Set(["event", "mode"]), value["event"] as? String == "usage",
                  let mode = value["mode"] as? String, ["normal", "error", "slow"].contains(mode) else {
                throw UITestFailure("The fake Claude log violated its fixed usage/mode schema")
            }
        }
        return lines.count
    }

    func setClaudeMode(_ mode: String) throws {
        guard scenario == "providers", let claudeModeURL, ["normal", "error", "slow"].contains(mode) else {
            throw UITestFailure("Claude mode writes are limited to the Providers control file")
        }
        try Self.validate(claudeModeURL, type: .typeRegular, mode: 0o600)
        try JSONSerialization.data(withJSONObject: ["mode": mode], options: [.sortedKeys])
            .write(to: claudeModeURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: claudeModeURL.path)
    }

    /// Mutates only the already-created synthetic cache inside the existing
    /// control exception. No extra sandbox directory or production path is writable.
    func setClaudeLocalCacheExpired(_ expired: Bool, refreshReportedAt: Bool = false) throws {
        guard scenario == "providers", let directory = claudeConfigDirectory,
              directory == root.appendingPathComponent("control/claude-config", isDirectory: true),
              !refreshReportedAt || !expired else {
            throw UITestFailure("Historical report transitions require the fixed Providers control cache")
        }
        try Self.validate(directory, type: .typeDirectory, mode: 0o700)
        let file = directory.appendingPathComponent(".claude.json")
        try Self.validate(file, type: .typeRegular, mode: 0o600)
        guard var document = try JSONSerialization.jsonObject(with: Self.read(file, maximumBytes: 65_536)) as? [String: Any],
              var report = document["cachedUsageUtilization"] as? [String: Any],
              report["accountUuid"] as? String == "00000000-0000-4000-8000-000000000001",
              (report["fetchedAtMs"] as? NSNumber)?.int64Value == 1_767_225_600_000,
              var utilization = report["utilization"] as? [String: Any] else {
            throw UITestFailure("The history transition cannot replace an unrecognized cache")
        }
        for (key, originalReset) in [("five_hour", "2033-05-19T06:30:00+00:00"),
                                     ("seven_day", "2033-05-19T19:00:00+00:00")] {
            guard var window = utilization[key] as? [String: Any] else { throw UITestFailure("Missing synthetic shared window") }
            window["resets_at"] = expired ? "2026-01-01T01:00:00+00:00" : originalReset
            utilization[key] = window
        }
        if var limits = utilization["limits"] as? [[String: Any]] {
            for index in limits.indices {
                limits[index]["resets_at"] = expired ? "2026-01-01T01:00:00+00:00" : "2033-05-19T19:00:00+00:00"
            }
            utilization["limits"] = limits
        }
        report["utilization"] = utilization
        if refreshReportedAt {
            // Advance only this known synthetic report, once the fixed-date
            // history assertions are complete. No account or quota is captured.
            report["fetchedAtMs"] = Int64(Date().timeIntervalSince1970 * 1_000)
        }
        document["cachedUsageUtilization"] = report
        try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys]).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }

    func setTokenUsageMode(_ mode: String) throws {
        guard scenario == "usage", ["complete", "partial", "missing", "unsupported", "slow"].contains(mode) else {
            throw UITestFailure("Invalid synthetic token-usage mode")
        }
        try Self.validate(modeURL, type: .typeRegular)
        let data = try JSONSerialization.data(withJSONObject: [
            "mode": "normal", "defaultUsedPercent": 68, "sparkUsedPercent": 12,
            "includeSpark": true, "tokenUsageMode": mode,
        ], options: [.sortedKeys])
        try data.write(to: modeURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: modeURL.path)
    }

    func requestsHaveExited() throws -> Bool {
        let events = try requestEvents()
        return events.filter { $0 == "launch" }.count == events.filter { $0 == "exit" }.count
    }

    private func requestEvents() throws -> [String] {
        let data = try Self.read(requestLogURL, maximumBytes: 1_048_576)
        guard let text = String(data: data, encoding: .utf8) else { throw UITestFailure("The bounded fake request log is invalid") }
        // Writers hold flock and append one line. An incomplete last line is
        // retried by the bounded wait; never parse or print raw RPC payloads.
        let complete: String
        if text.hasSuffix("\n") {
            complete = text
        } else if let lastNewline = text.lastIndex(of: "\n") {
            complete = String(text.prefix(through: lastNewline))
        } else {
            // Empty logs and an in-progress first line contain no complete event.
            return []
        }
        return try complete.split(separator: "\n").map { line in
            guard let value = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  Set(value.keys) == Set(["event", "pid", "mode"]),
                  let event = value["event"] as? String,
                  (["version", "launch", "initialize", "rateLimits", "exit"]
                    + (scenario == "usage" ? ["tokenUsage"] : [])).contains(event),
                  value["pid"] is NSNumber,
                  let mode = value["mode"] as? String,
                  ["normal", "notLoggedIn", "serverError", "longName", "slow"].contains(mode) else {
                throw UITestFailure("The fake rejected the protocol or observed an unauthorized identity request")
            }
            return event
        }
    }

    func absoluteReset(_ key: String, language: UILanguage) throws -> String {
        guard let seconds = resetsAt[key] else { throw UITestFailure("Unknown fixed reset fixture") }
        let date = Date(timeIntervalSince1970: seconds)
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = language.locale
        calendar.timeZone = timeZone
        let formatter = DateFormatter()
        formatter.locale = language.locale
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate("yMMMdjm")
        let offset = timeZone.secondsFromGMT(for: date)
        let minutes = abs(offset) / 60
        let zone = String(format: "UTC%@%02ld:%02ld", offset < 0 ? "-" : "+", minutes / 60, minutes % 60)
        let prefix = language == .english ? "Reset: " : "重置时间："
        return prefix + formatter.string(from: date) + " (" + zone + ")"
    }

    func writeReport(_ name: String, fields: [String: Any]) throws {
        var report = fields
        report["candidateBinarySHA256"] = candidateBinarySHA256
        report["sourceRevision"] = sourceRevision
        report["version"] = expectedVersion
        report["build"] = expectedBuild
        report["runnerSandboxEnabled"] = true
        report["runnerWritableDirectoryCount"] = 2
        report["runnerPreferenceAccessReadOnly"] = true
        report["uiPermissionsExcludedFromAUT"] = true
        report["instrumentedAUT"] = readOnlyFocusProbeEnabled
        report["readOnlyFocusDiagnostic"] = readOnlyFocusProbeEnabled
        let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        try writeArtifact(data, named: name)
    }

    // A separate, fixed Boolean-only channel. Requests, responses and public
    // reports are all exclusive 0600 creations, never updates or replacements.
    func requestReadOnlyFocusObservation(_ stage: ReadOnlyFocusStage) throws {
        guard readOnlyFocusProbeEnabled else { throw UITestFailure("The read-only CI observer is disabled") }
        let directory = root.appendingPathComponent("control", isDirectory: true)
        try Self.writeNewPrivateProbeFile(Data(), named: stage.requestName, in: directory)
    }

    func readReadOnlyFocusObservation(_ stage: ReadOnlyFocusStage) throws -> [String: Bool]? {
        guard readOnlyFocusProbeEnabled else { throw UITestFailure("The read-only CI observer is disabled") }
        let directory = root.appendingPathComponent("control", isDirectory: true)
        try Self.validate(directory, type: .typeDirectory, mode: 0o700)
        let url = directory.appendingPathComponent(stage.responseName)
        var info = stat()
        if Darwin.lstat(url.path, &info) != 0 {
            guard errno == ENOENT else { throw UITestFailure("The fixed focus response is unavailable") }
            return nil
        }
        try Self.validate(url, type: .typeRegular, mode: 0o600)
        guard info.st_nlink == 1, info.st_size >= 0, info.st_size <= 4_096 else {
            throw UITestFailure("The focus response is outside its private size/type contract")
        }
        let bytes = try Self.read(url, maximumBytes: 4_096)
        // The AUT creates once, then writes; a bounded incomplete read may be
        // retried, never interpreted as a focus result or printed verbatim.
        guard let object = try? JSONSerialization.jsonObject(with: bytes),
              let raw = object as? [String: Any] else { return nil }
        guard Set(raw.keys) == Set(ReadOnlyFocusStage.unavailableFlags.keys),
              raw.values.allSatisfy({ value in
                  guard let number = value as? NSNumber else { return false }
                  return CFGetTypeID(number) == CFBooleanGetTypeID()
              }),
              let flags = raw as? [String: Bool],
              flags["observationAvailable"] == true, flags["instrumentedAUT"] == true,
              flags["readOnlyDiagnostic"] == true, flags["productRecoveryVerified"] == false,
              flags["focusedElementIdentityKnown"] != flags["focusedElementIdentityUnknown"],
              flags["focusedElementIsRecoveryButton"] != true || flags["focusedElementIdentityKnown"] == true else {
            throw UITestFailure("The read-only observer may report only its fixed Boolean schema")
        }
        return flags
    }

    func writeReadOnlyFocusArtifact(_ flags: [String: Bool], stage: ReadOnlyFocusStage) throws {
        guard readOnlyFocusProbeEnabled,
              Set(flags.keys) == Set(ReadOnlyFocusStage.unavailableFlags.keys) else {
            throw UITestFailure("The focus artifact is outside its fixed Boolean schema")
        }
        let bytes = try JSONSerialization.data(withJSONObject: flags, options: [.prettyPrinted, .sortedKeys])
        try Self.writeNewPrivateProbeFile(bytes, named: stage.artifactName, in: artifacts)
    }

    private static func writeNewPrivateProbeFile(_ data: Data, named name: String, in directory: URL) throws {
        let requestNames = Set(ReadOnlyFocusStage.allCases.map(\.requestName))
        let artifactNames = Set(ReadOnlyFocusStage.allCases.map(\.artifactName))
        guard data.count <= 4_096,
              (directory.lastPathComponent == "control" && data.isEmpty && requestNames.contains(name))
                || (directory.lastPathComponent == "artifacts" && artifactNames.contains(name)) else {
            throw UITestFailure("The focus file is outside its exact stage allowlist")
        }
        try validate(directory, type: .typeDirectory, mode: 0o700)
        let directoryDescriptor = Darwin.open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard directoryDescriptor >= 0 else { throw UITestFailure("The fixed focus directory is unavailable") }
        defer { Darwin.close(directoryDescriptor) }
        var directoryInfo = stat()
        guard Darwin.fstat(directoryDescriptor, &directoryInfo) == 0,
              directoryInfo.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR),
              directoryInfo.st_uid == getuid(), directoryInfo.st_mode & 0o7777 == 0o700 else {
            throw UITestFailure("The fixed focus directory changed before creation")
        }
        let descriptor = Darwin.openat(directoryDescriptor, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else { throw UITestFailure("Do not replace or follow an existing focus file") }
        defer { Darwin.close(descriptor) }
        var info = stat()
        guard Darwin.fstat(descriptor, &info) == 0,
              info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG), info.st_uid == getuid(),
              info.st_mode & 0o7777 == 0o600, info.st_nlink == 1 else {
            throw UITestFailure("The new focus file must be private and singly owned")
        }
        try data.withUnsafeBytes { buffer in
            guard let base = buffer.baseAddress else { return }
            var offset = 0
            while offset < buffer.count {
                let count = Darwin.write(descriptor, base.advanced(by: offset), buffer.count - offset)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { throw UITestFailure("Could not finish the bounded focus observation") }
                offset += count
            }
        }
    }

    func writeArtifact(_ data: Data, named filename: String) throws {
        let fixed: Set<String> = [
            "popover-en.png", "popover-zh-Hans.png", "dashboard-en.png", "dashboard-zh-Hans.png",
            "popover-startup.png", "popover-refreshing.png", "popover-stale.png", "popover-unavailable-en.png",
            "popover-unavailable-zh-Hans.png", "display-result.json", "recovery-click-functional-result.json",
            "status-item-reference.json", "dashboard-sidebar-probe.json"
        ]
        let display: Set<String> = scenario == "display" ? [
            "popover-retry-scheduled-en.png",
            "retry-text-quota-plan.json", "retry-text-quota-reason.json",
            "retry-text-connection-plan.json", "retry-text-connection-reason.json"
        ] : []
        let usage: Set<String> = scenario == "usage" ? [
            "usage-complete-en.png", "usage-seven-days-en.png", "usage-complete-zh-Hans.png",
            "usage-daily-table-en.png", "usage-line-seven-days-en.png", "usage-custom-seven-days-en.png",
            "usage-partial-zh-Hans.png", "usage-unavailable-zh-Hans.png",
            "usage-unsupported-zh-Hans.png", "usage-result.json",
            "usage-png-export-query-diagnostic.json", "usage-csv-export-query-diagnostic.json",
            "usage-token-selection-diagnostic.json", "usage-pending-retry-diagnostic.json"
        ] : []
        let providers: Set<String> = scenario == "providers" ? [
            "providers-both-en.png", "providers-compact-en.png", "providers-claude-error-en.png",
            "providers-claude-only-en.png", "providers-local-cache-en.png", "providers-disabled-en.png",
            "providers-history-en.png", "dashboard-providers-history-en.png", "providers-history-rings-en.png",
            "providers-mixed-fable-en.png", "providers-mixed-history-fable-en.png",
            "providers-history-fable-en.png", "providers-local-cache-fable-off-en.png",
            "providers-health-current-error-en-dark.png", "providers-health-current-error-zh-Hans-light.png",
            "providers-statusline-install-required-en-dark.png",
            "providers-statusline-install-required-zh-Hans-light.png",
            "providers-result.json", "providers-viewport-three.json", "providers-viewport-four.json",
            "providers-reopen-codex-left.json", "providers-reopen-codex-right.json",
            "providers-reopen-claude-left.json", "providers-reopen-claude-right.json",
            "providers-viewport-three-geometry-failure.png", "providers-viewport-four-geometry-failure.png",
            "providers-reopen-codex-left-geometry-failure.png", "providers-reopen-codex-right-geometry-failure.png",
            "providers-reopen-claude-left-geometry-failure.png", "providers-reopen-claude-right-geometry-failure.png",
            "providers-settings-entry.json", "providers-mode-single.json", "providers-mode-compactBoth.json", "providers-mode-both.json"
        ] : []
        let floating: Set<String> = scenario == "floating" ? [
            "floating-cold-en.png", "floating-compact-en.png", "floating-expanded-en.png",
            "floating-single-window-en.png", "floating-dual-window-en.png",
            "floating-cached-failure-en.png", "floating-result.json", "floating-window-query-diagnostic.json",
            "floating-dashboard-toggle-diagnostic.json"
        ] : []
        let variants = Set(UILanguage.allCases.flatMap { language in
            UITheme.allCases.map { "popover-long-\(language.artifactName)-\($0.rawValue).png" }
        })
        let keyboardProbe = Set((0...6).map { "popover-keyboard-focus-\($0).png" })
            .union(["keyboard-navigation-probe.json", "keyboard-activation-probe.json"])
        let layoutMeasurements = Set((0..<32).map { "quota-layout-\($0).json" })
        guard fixed.union(display).union(variants).union(keyboardProbe).union(layoutMeasurements).union(usage).union(floating).union(providers)
            .contains(filename) else {
            throw UITestFailure("Artifact filename is outside the explicit allowlist")
        }
        try Self.validate(artifacts, type: .typeDirectory, mode: 0o700)
        let url = artifacts.appendingPathComponent(filename)
        guard !FileManager.default.fileExists(atPath: url.path) else {
            throw UITestFailure("Do not overwrite an existing UI artifact")
        }
        try data.write(to: url, options: .withoutOverwriting)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private static func readJSON(_ url: URL, maximumBytes: Int) throws -> [String: Any] {
        guard let value = try JSONSerialization.jsonObject(with: read(url, maximumBytes: maximumBytes)) as? [String: Any] else {
            throw UITestFailure("Expected a bounded synthetic JSON object")
        }
        return value
    }

    private static func read(_ url: URL, maximumBytes: Int) throws -> Data {
        try validate(url, type: .typeRegular)
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let size = attributes[.size] as? NSNumber, size.intValue <= maximumBytes else {
            throw UITestFailure("The synthetic fixture file exceeds its size bound")
        }
        return try Data(contentsOf: url)
    }

    /// Accept only a registered canonical path or its one system /tmp spelling.
    /// Arbitrary symlink entries into a valid directory are not alternate roots.
    static func registeredPath(_ reported: String, expected: String) throws -> String {
        guard try posixRealPath(expected) == expected else {
            throw UITestFailure("A registered fixture path must be POSIX-canonical and contain no symlink components")
        }
        if reported != expected {
            guard expected.hasPrefix("/private/tmp/"),
                  reported == String(expected.dropFirst("/private".count)),
                  try posixRealPath("/tmp") == "/private/tmp" else {
                throw UITestFailure("A reported path is neither the registered fixture nor its exact system tmp alias")
            }
        }
        guard try posixRealPath(reported) == expected else {
            throw UITestFailure("The reported path does not resolve to the exact registered fixture")
        }
        return expected
    }

    private static let sandboxEntitlement = "com.apple.security.app-sandbox"
    private static let filesReadWriteEntitlement = "com.apple.security.temporary-exception.files.absolute-path.read-write"
    private static let preferencesReadOnlyEntitlement = "com.apple.security.temporary-exception.shared-preference.read-only"
    private static let preferencesReadWriteEntitlement = "com.apple.security.temporary-exception.shared-preference.read-write"

    private static func validateReadOnlyFocusProbe(
        manifest: [String: Any], root: URL, scenario: String
    ) throws -> Bool {
        guard let probe = manifest["readOnlyFocusProbe"] as? [String: Any],
              let enabled = probe["enabled"] as? Bool,
              enabled == (scenario == "recovery"), manifest["instrumentedAUT"] as? Bool == enabled else {
            throw UITestFailure("The manifest must distinguish the instrumented recovery AUT from the normal product")
        }
        if !enabled {
            guard Set(probe.keys) == Set(["enabled"]) else {
                throw UITestFailure("The display scenario must use the unmodified production project")
            }
            return false
        }
        let hashKeys = ["originalAppDelegateSHA256", "instrumentedAppDelegateSHA256", "templateSHA256", "trackedBuildInputsSHA256"]
        let sourceDirectory = root.appendingPathComponent("recovery-source", isDirectory: true)
        guard Set(probe.keys) == Set(hashKeys + ["enabled", "temporarySourceDirectory"]),
              probe["temporarySourceDirectory"] as? String == sourceDirectory.path,
              hashKeys.allSatisfy({ key in
                  (probe[key] as? String)?.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil
              }), probe["originalAppDelegateSHA256"] as? String != probe["instrumentedAppDelegateSHA256"] as? String else {
            throw UITestFailure("The temporary source copy must have exact path and distinct source provenance")
        }
        try validate(sourceDirectory, type: .typeDirectory, mode: 0o700)
        let injectedSource = sourceDirectory.appendingPathComponent("Codex94/App/AppDelegate.swift")
        try validate(injectedSource, type: .typeRegular, mode: 0o600)
        let bytes = try read(injectedSource, maximumBytes: 262_144)
        let actualHash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        guard actualHash == probe["instrumentedAppDelegateSHA256"] as? String else {
            throw UITestFailure("The recovery observer source differs from its prepared copy")
        }
        for stage in ReadOnlyFocusStage.allCases {
            for name in [stage.requestName, stage.responseName] {
                let path = root.appendingPathComponent("control").appendingPathComponent(name).path
                var info = stat()
                guard Darwin.lstat(path, &info) == -1, errno == ENOENT else {
                    throw UITestFailure("The read-only observer requires fresh, unreused stage files")
                }
            }
        }
        return true
    }

    private static func validateRunnerPermissions(
        manifest: [String: Any], declaration: URL, control: URL, artifacts: URL
    ) throws {
        let writableDirectories = [control.path + "/", artifacts.path + "/"]
        let readOnlyDomains = ["com.defyan94.codex94"]
        guard let permissions = manifest["testPermissions"] as? [String: Any],
              Set(permissions.keys) == Set(["writableDirectories", "readOnlyPreferenceDomains"]),
              let declaredDirectories = permissions["writableDirectories"] as? [String],
              declaredDirectories.sorted() == writableDirectories.sorted(),
              permissions["readOnlyPreferenceDomains"] as? [String] == readOnlyDomains,
              let declared = try PropertyListSerialization.propertyList(
                  from: read(declaration, maximumBytes: 65_536), options: [], format: nil
              ) as? [String: Any],
              Set(declared.keys) == Set([filesReadWriteEntitlement, preferencesReadOnlyEntitlement]),
              let declaredReadWrite = declared[filesReadWriteEntitlement] as? [String],
              declaredReadWrite.sorted() == writableDirectories.sorted(),
              declared[preferencesReadOnlyEntitlement] as? [String] == readOnlyDomains,
              declared[preferencesReadWriteEntitlement] == nil else {
            throw UITestFailure("The declared UI permissions must match the exact fixture directories and read-only AUT domain")
        }

        // SecTask represents only this runner process. Query individual public
        // entitlement keys; never enumerate tasks or inspect any keychain data.
        guard let task = SecTaskCreateFromSelf(nil) else {
            throw UITestFailure("The current UI runner's signed task is unavailable")
        }
        func entitlement(_ key: String) throws -> CFTypeRef? {
            var error: Unmanaged<CFError>?
            let value = SecTaskCopyValueForEntitlement(task, key as CFString, &error)
            if let error {
                _ = error.takeRetainedValue()
                throw UITestFailure("Could not read a required entitlement from the current UI runner")
            }
            return value
        }
        guard let sandbox = try entitlement(sandboxEntitlement),
              CFGetTypeID(sandbox) == CFBooleanGetTypeID(), sandbox as? Bool == true,
              let actualDirectories = try entitlement(filesReadWriteEntitlement) as? [String],
              actualDirectories.sorted() == writableDirectories.sorted(),
              try entitlement(preferencesReadOnlyEntitlement) as? [String] == readOnlyDomains,
              try entitlement(preferencesReadWriteEntitlement) == nil else {
            throw UITestFailure("The running UI test host must be sandboxed with only the two registered writable directories and read-only AUT preferences")
        }
    }

    private static func validateApplicationPermissionSeparation(_ applicationURL: URL) throws {
        // The URL was already checked against the manifest and exact build
        // product allowlist. Inspect its signed metadata without launching it,
        // modifying trust, accessing the keychain, or exporting signing data.
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(applicationURL as CFURL, [], &staticCode) == errSecSuccess,
              let staticCode else {
            throw UITestFailure("The exact candidate application's code-signing metadata is unavailable")
        }
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(
            staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &information
        ) == errSecSuccess, let information = information as? [String: Any],
              information[kSecCodeInfoIdentifier as String] as? String == "com.defyan94.codex94" else {
            throw UITestFailure("The candidate must have the expected application signing identifier")
        }
        let entitlements: [String: Any]
        if let value = information[kSecCodeInfoEntitlementsDict as String] {
            guard let dictionary = value as? [String: Any] else {
                throw UITestFailure("The candidate's embedded entitlement dictionary is invalid")
            }
            entitlements = dictionary
        } else {
            // An absent dictionary is safe only if there is no unparsed blob.
            guard information[kSecCodeInfoEntitlements as String] == nil else {
                throw UITestFailure("The candidate has entitlements that could not be interpreted")
            }
            entitlements = [:]
        }
        guard entitlements[filesReadWriteEntitlement] == nil,
              entitlements[preferencesReadOnlyEntitlement] == nil,
              entitlements[preferencesReadWriteEntitlement] == nil else {
            throw UITestFailure("UI-test-only temporary permissions must never be embedded in the candidate application")
        }
    }

    private static func accountHomeDirectory() throws -> URL {
        let uid = getuid()
        guard uid != 0, let account = Darwin.getpwuid(uid),
              account.pointee.pw_uid == uid, let homePointer = account.pointee.pw_dir else {
            throw UITestFailure("The current CI UID's system account home is unavailable")
        }
        // Copy immediately: getpwuid owns this buffer. Inspect no other account
        // fields, enumerate no users, and never print the returned home path.
        let path = String(cString: homePointer)
        guard path.hasPrefix("/"), !path.utf8.contains(0) else {
            throw UITestFailure("The current CI UID's account home must be an absolute path")
        }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try validate(directory, type: .typeDirectory)
        return directory
    }

    private static func posixRealPath(_ path: String) throws -> String {
        guard path.hasPrefix("/"), !path.utf8.contains(0) else {
            throw UITestFailure("Fixture paths must be absolute POSIX paths without embedded nulls")
        }
        let resolved = path.withCString { source -> String? in
            guard let result = Darwin.realpath(source, nil) else { return nil }
            defer { Darwin.free(result) }
            return String(cString: result)
        }
        guard let resolved else { throw UITestFailure("Could not resolve a registered fixture path") }
        return resolved
    }

    private static func validate(_ url: URL, type: FileAttributeType, mode: Int? = nil) throws {
        var info = stat()
        let result = url.path.withCString { Darwin.lstat($0, &info) }
        let expectedType: mode_t
        switch type {
        case .typeDirectory: expectedType = mode_t(S_IFDIR)
        case .typeRegular: expectedType = mode_t(S_IFREG)
        default: throw UITestFailure("Only regular fixture files and directories are permitted")
        }
        guard result == 0, info.st_mode & mode_t(S_IFMT) == expectedType,
              info.st_uid == getuid() else {
            throw UITestFailure("Fixture file type or owner is not the current disposable runner")
        }
        // lstat rejects a symlink at the leaf; realpath equality rejects aliases
        // in any parent component, including the known synthetic cache path.
        guard try posixRealPath(url.path) == url.path else {
            throw UITestFailure("Fixture files must not traverse symbolic links")
        }
        if let mode, Int(info.st_mode & 0o7777) != mode {
            throw UITestFailure("The fixture file permissions must remain private")
        }
    }
}
