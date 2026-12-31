# Component ownership and reuse

This describes ownership and reuse constraints for the published
[`4.3.3 (37)` release](https://github.com/DEFY-AN94/codex94/releases/tag/v4.3.3),
published on 2026-12-31 (Australia/Melbourne). It includes the changes
developed for the unpublished `4.1.8 (32)` candidate and retains the
unpublished `4.0.2 (23)` work carried into 4.1.0.
Test results and final package acceptance are separate evidence; this document
defines component responsibilities, not a substitute for those records.

## Windows tray preview

- `windows/QuotaReader` owns executable and home checks, bounded child
  processes, the app-server exchange and quota parsing. The CLI probe and
  Windows tray both call `QuotaClient.ReadOnceAsync`. Neither is an Xcode target.
- `UsageSession` owns one cancellable operation and the most recent successful
  report. The panel, icon and floating strip share it. `RefreshSchedule` uses
  elapsed time for intervals and retries, wall time for freshness and a
  consumed reset watermark for the current connection. Manual mode disables
  automatic admission. All display-only operations remain local.
- `RpcFailure` converts a matched error envelope into a closed category and
  an optional bounded delay. Provider messages are never forwarded. Timeouts,
  interrupted transport, network errors and temporary server failures share
  one recovery sequence even when no snapshot exists. After 5, 20 and 60
  seconds, the delay is the shorter of the selected interval and two minutes.
  Throttling uses the selected interval as a floor. Valid longer service
  delays take precedence. A success clears recovery. Explicit authentication
  failures and invalid protocol data cannot initiate a retry.
- `PreferencesStore` loads a bounded, versioned settings file and saves it via
  a same-directory replacement. The optional home comparison tag can only
  restore a newly located desktop CLI. Selecting a different program clears
  prior state. Demo data is a separate presentation and never enters the session.
- `TrayHost` owns icon handles, the single dispatcher timer, activation and
  power/display events. It creates WPF surfaces on demand. The panel stays
  open on explicit launch and dismisses on focus loss when used as a flyout.
  `FloatingStrip` delegates reads to the session. Movement and expansion
  never start requests. Geometry fits the active monitor's work area.

## 4.4.0 candidate — interface themes

- `PreferencesStore.theme` still controls AppKit appearance. The optional
  `popoverTheme` overrides `interfaceTheme` for the panel only. A style change
  keeps the window controller and data stores alive. Only the paint layers
  and preview transition. Classic uses the existing sidebar and quota views.
- `QuotaBoard` projects enabled providers' reported windows. Overview takes
  the first displayable Codex bucket with data, the popover takes the browsed
  bucket, and Claude uses its shared windows. Each reading carries a provider,
  bucket and window identity. Local focus in Nightfall and Orbit has no path
  back to menu-bar selection. `ThemedClaudeHistory` consumes the card's
  existing history decision and model visibility. Its neutral meters use
  historical percentages directly and never create live quota windows.
- `AppDelegate` forwards native close events to `QuotaPopoverSession`.
  The session resets the themed view identity at did-close and consumes a
  pending toggle once. Display changes and closing the panel do not replace
  the hosting controller, provider stores or saved model selection.
- `QuotaBoardLayout` and `ThemedPopoverContents` share percentage, meter,
  timing and accessible reset presentation. A local time redraw never fetches.
  The panel retains the fixed width and bounded service viewport with commands
  below it. More actions reuses the same single-read warning and store method.
- Token views and offscreen PNG rendering receive the same color theme.
  The native status item retains its separate layout and four user color roles.
  Preferences, cached data and generated screenshots never supply executable
  theme code or external resources.

## 4.3.3 — quota feedback and account boundaries

- `QuotaTrend.assessment(at:)` supplies both an estimate and the reasons it
  may be absent. Views only format those results. A relative-time redraw cannot
  start a request, change report time or alter the sampling window.
- `AppStore` retires the previous request generation, pending Reset work,
  retry state, notifications and Token context before the new Codex read.
  `ClaudeQuotaStore` cancels queued local inspections and one-shot intent,
  retires the previous CLI, and filters reports by the in-memory switch time
  across monitoring restarts. A new statusline report still needs adoption.
- The Codex parser records a single example of a recognized numeric duration
  outside the supported classes. An otherwise valid response keeps its
  recognized windows. The compatibility notice cannot affect Reset or alerts.
- The standalone Windows probe has no Xcode target. Its only provider request
  follows the local initialization handshake and reads rate limits. The
  Windows CI job exercises a synthetic executable and never loads real accounts.
  With explicit opt-in, `CurrentCodexHome` validates the directory specified
  by the current process’s `CODEX_HOME` and supplies it to both CLI launches.
  The Mac app does not use this option.

## 4.3.2 — observation and presentation

- `ClaudeLocalReadQueue` coalesces demand on the main actor. Production
  schedules the bounded Claude Code usage-cache read and decoding at utility
  priority. The queue holds one live ticket and one pending purpose. A
  pending purpose supersedes the previous percentages. Observed account
  changes, logout and loss of a known file still invalidate old data. A
  partial rewrite alone leaves the last accepted report eligible. A CLI
  preference change revokes queued clicks and keeps forced time rechecks.
  Stop invalidates the ticket. Restart waits for local inspection before
  displaying any retained report. CLI completion also waits for the local
  decision. Wake and clock changes apply expiry to the visible report
  immediately without selecting a new source or delivering notifications.
  Synthetic tests inject a scheduler.
- The popover and Connection share the first two Codex permission choices.
  Opening Services or browsing the Dashboard leaves the choice unset.
  Overview and Token usage link to Connection until the user chooses.
- `ClaudeResetSchedule` tracks attempts separately from corresponding
  fresh windows. `ClaudeQuotaStore` owns polling and all CLI decisions.
  `MenuBarQuotaPicker` and `QuotaPopoverLayout` own selection UI and sizing.
  Neither starts a refresh. The preview uses the App language explicitly
  across the sheet boundary and keeps generated command content literal.
- Each store owns `QuotaPaceHistory`. Up to 32 current buckets keep a
  series per window, with one latest sample per minute over at most one hour.
  A known future reset is required. When matching reports to a trend,
  allow up to one second on either side of its first reported reset.
  This reference stays fixed as samples roll off. A report at or after
  either the original or the preceding reset starts a new series. Lookup,
  expiry and forecasting use the latest exact reset. Neither store changes
  the reset in the snapshot, notification policy or refresh schedule.
  A larger shift, changed plan or duration, detected stream or account
  change, correction, refill, backwards timestamp or gap over 35 minutes
  starts a new baseline. A repeated report adds no weight.
  No new persistent state is involved. A source without identity cannot
  establish account continuity.
- `QuotaPaceView` uses the original report time. A trend needs a span of
  at least one minute. Its latest sample must be less than ten minutes old.
  A projection needs at least three observations over ten minutes or more,
  two decreases, at least one percentage point consumed and quota left.
  Rate is the drop divided by elapsed hours. Project from the last sample,
  suppress elapsed estimates and treat a tie as reaching reset. An hourly
  rate of 6 percentage points with 12% left implies about two hours at that
  pace. Cached values never display a forecast. Charts have no timers,
  storage, network access or influence on notifications and scheduling.

## 4.3.1 release: installation location and input hardening

Version `4.3.1 (35)` adds the following ownership rules on top of
`4.3.0 (34)`. It introduces no new source file, stored file or dependency. An
earlier build did not pass acceptance. The fixed build passed CI, and on
2026-11-17 the maintainer accepted it after exercising the statusline
connection, with one known issue in the install preview (see below). The
evidence and what that acceptance did not exercise are recorded in
[the release workflow](RELEASING.md#431-release-verification--2026-11-18).

### Stable-install rule

`LaunchAtLoginController` still owns the stable-install rule.
`LaunchAtLoginController.isCurrentBundleStableInstall()` is the single
production answer for every feature that persists the App's path outside the
bundle: Login Items and the statusline command. `ClaudeStatuslineInstaller`
takes that answer once at construction (tests inject `stableInstall:`) and
applies it to preview and to the locked install only. Setup state, bridge
health, report eligibility, removal and forget-record recovery do not depend on
it. Forget-record recovery keeps its own, unchanged requirement that the
manifest's command equal the command for the current executable path, so it
succeeds only from the path that created the connection. `ClaudeQuotaStore`
exposes the decision and the setup view projects it through pure helpers; do
not add a second path rule.

### Install preview presentation

`ClaudeStatuslineSetupView` presents the install preview with `sheet(item:)`
from one optional `ClaudeStatuslineInstallPreview`, which is `Identifiable` by
the installation ID that every preview mints. The sheet receives that value as
its content. Do not add a separate presentation flag, and do not build sheet
content from view state that `body` does not read: such a sheet can be
presented empty, with no action to close it.

Known issue: the sheet's content does not follow the language chosen in
Codex94. During acceptance it appeared in English, the first system language,
while Simplified Chinese was chosen. The windows get the chosen language from
`codex94Environment` on their root views, and this is the only `sheet`
modifier in the App. The suspected cause, not confirmed by a test, is that
the sheet's content does not receive that locale; see
[#79](https://github.com/DEFY-AN94/codex94/issues/79).

### Canonical and settings-file encodings

The installer keeps one canonical encoding, `encode()`, for manifest, backup
and comparison bytes. Changing it would report installed connections as
conflicts. Only the two writes of the user's settings file, on install and on
removal, use `encodeSettingsFile()`, the same value without escaped slashes.
Those bytes are never compared or persisted as the canonical form.

### Codex quota cache read

`SnapshotCache.load()` reads through `ClaudeLocalFile.readStamped` with the
current-owner requirement and a 1 MiB bound, and returns no snapshot on any
refusal without deleting or rewriting the file; `save()` is unchanged. It
passes `allowingSymlinkedAncestors`, which skips only the walk that refuses a
symlinked parent directory: `save()` writes through a relocated home or
Application Support folder and the cache must load back. The path shape is
still required (absolute, no dot segments), the file itself is still opened
with `O_NOFOLLOW`, and every descriptor check applies as for other callers.

### App-server integers and replay parameters

`CodexAppServerClient` and `RateLimitsParser` share one file-private helper,
`AppServerInteger`. It keeps the accepted wire shapes (JSON numbers, fractions
truncated toward zero, integer strings) and refuses Booleans, non-finite values
and numbers `Int` cannot hold, including a floating-point 2^63.
`RateLimitsParser` additionally treats a reset time outside the supported date
range as absent and keeps the window. `StrictJSONInteger` and
`StrictJSONPercentage` remain the stricter rules for the fields that already
use them.

`ClaudeUsageScreen.snapshot(from:)` caps control-sequence parameters from above
once at parse time instead of guarding each cursor expression. Negatives need
no bound, and a parameter too long for `Int` still parses as omitted.

## 4.3.0 release: window routing, bridge activity and CLI admission

Version `4.3.0 (34)` extends those responsibilities as follows.
Its rules supersede the historical freshness policy below.
OAuth/HTTP research is not part of the production dependency graph.

### Application Settings

The application Settings command/Command-comma forwards to AppDelegate's existing
Dashboard route. The same AppKit controller and AppStore own the window for every
entry point. Restore a minimized window, preserve its section/frame and avoid a
second Settings content tree or a temporary empty-window redirect. The popover
button does not own a competing shortcut. Navigation adds no quota read; the
Token page retains its separate first-load behavior.

### Bridge-health sidecar

The bridge records observable capture outcomes independently of the v1 quota
record. `ClaudeBridgeHealthStore` owns a fixed `statusline-health.json` sibling
of the existing quota file, capped at 4 KiB. Its schema contains installation,
recorded time and a fixed outcome, not quota, account or raw input. Installation
locking, safe file reads/writes and generation revalidation remain shared with
the installer/cache. Avoid recursive acquisition of that lock. At most one
record per fifteen seconds for an installation is written across processes;
it represents the latest recorded activity, not a complete event history.

The installer exposes health only for the current matching installation. Legacy,
retired, absent and unreadable records remain distinguishable without adopting
another quota producer. The app uses its existing fifteen-second passive poll;
views project the health state without I/O. Removal only targets a matching
owned health record. Existing wrapper arguments, manifest and quota format stay
compatible with the previous App.

An observed invocation can have no quota fields or unchanged/expired values.
That still differs from no activity evidence, but cannot renew `reportedAt`,
notify, authenticate an account or cover a reset. Lock/write failures and early
exit may leave no health record; do not infer a specific cause from absence.
Health reporting is best-effort and cannot change statusline forwarding, exit
status, cancellation or subprocess cleanup.

### Report eligibility

`ClaudeQuotaFreshnessPolicy` keeps retained display, notification eligibility
and automatic-read deferral as separate pure decisions. Default eligibility is
strictly `0 <= age < 600` seconds for every source, with an unexpired usable
window and the existing source/context eligibility. Future timestamps are not
recent. The check interval does not extend this boundary. Source selection still
chooses one eligible report by its original time, with the local cache winning
ties; never merge windows across reports.

`reportedAt`, local receipt and bridge activity are different clocks. Re-reading
a file or receiving an unchanged statusline payload cannot renew report time.
Cached values remain visible until window expiry makes them history; the expiry
does not create a fresh 100% value. Weekly-only is valid. The notification
watermark and cycle baseline do not reset merely because data ages or falls
back to an older source.

### Automatic CLI policy and lifecycle

The store owns one polling task, one CLI read/retirement lifecycle and the source
slots. A pure automatic-read policy supplies admission/defer decisions; it does
not launch processes or create another timer. Ordinary launch, interval, wake,
popover and reset triggers first read passive state and assess the accepted
report. Pending/unverified streams and heartbeat records cannot defer a query.
A skipped due check advances its next decision time instead of firing on every
fifteen-second poll.

Normal checks retain the user's 1/5/15/30-minute cadence. Automatic starts have
a sixty-second minimum, and temporary failures share completion-based cooldowns
of 1/2/5/10/15 minutes, capped at fifteen minutes. Elapsed-time gates use an
injected monotonic clock; wall dates describe reports, resets and the next known
attempt. Wake/clock events, interval changes and automatic-option toggles do not
erase active gates. Failure/schedule state is memory-only; restart is not a
persistent account-wide rate limiter.

Authentication, missing CLI, setup or configuration failures require an explicit
retry or a relevant recovery/context change rather than short automatic retries.
Manual one-time reads bypass ordinary freshness deferral and automatic cooldown,
but never overlap running/retiring work or queue repeated clicks. Their success
or failure still updates shared automatic timing; manual errors remain scoped
to that explicit action. Passive-only rereads never start or enqueue CLI work.

Keep reset attempts distinct from successful new-cycle evidence. Only a valid
new period for the corresponding window satisfies that window's reset target;
a newer weekly report does not prove a five-hour reset succeeded. Missing
windows stay unknown and do not create immediate retry loops. Generation/read
guards reject old completions and diagnostics after context changes or shutdown.

See [the acceptance checklist](4.3.0-ACCEPTANCE.md) for the required
combination tests and the native acceptance that was not established.

## 4.2.0 release: source-health projection and per-read diagnostics

`ClaudeQuotaStore` owns the accepted source slots, current/history selection,
pending source confirmation and CLI lifecycle. `sourceHealth(at:)` uses the pure
`ClaudeSourceHealthPresentation` projection, keeping `DataState`
(`disabled/current/cached/history/unavailable`) separate from `OperationState`
(`idle/reading/retiring`). Views render its status and recovery action
without starting readers, changing notification baselines or adopting reports.
An operation's failure and the freshness of the displayed quota are separate:
a failed CLI read must not hide valid quota from a passive source.

`rereadPassiveSources()` calls the existing passive readers
without entering the CLI admission path, regardless of the automatic CLI
preference. It preserves original source timestamps and installation/account
eligibility. One-time CLI reads continue through the existing guarded action;
source adoption and statusline recovery continue through their existing
confirmation flows.

`ClaudeQuotaFetching.fetch(diagnosticObserver:)` binds a narrow observer to each
fetch; its default adapter preserves existing fake readers. The production
client keeps its existing diagnostic handler/OSLog event and separately forwards
that same event to the per-read observer without duplicating the log entry.
Each CLI diagnostic observation belongs to one read and monitoring generation.
The store accepts only that operation's completed summary while its context is
still valid; a retired or late callback cannot overwrite a later operation.
`ClaudeCLIReadDiagnosticRecord` pairs the accepted event with its own completion
time. That record is distinct from the active-read state and quota observation
time. It contains fixed categories, Boolean activity flags and
elapsed time, stays in memory, and is projected into the existing redacted
diagnostics flow without terminal text, raw errors, identity or paths.

The compatibility corpus is test-only. Claude terminal/query fixture replay and
the existing Codex RPC/discovery tests retain separate production paths. The
initial catalog's output-only schema does not execute or time a CLI session.
Tests use fixed clocks/controlled completions for state sequences
and a bounded subset of synthetic subprocess replay for transport behavior.
The production reader uses `ClaudeUsageReadTiming` for its 100 ms evaluation
cadence, 200 ms recognized-action settling, one-second parsed-window stability
and the usage-session deadline. It accepts monotonic elapsed time and performs
no I/O, parsing or input authorization. The usage deadline starts after PTY
launch and defaults to 20 seconds; the version probe and process cleanup retain
their separate budgets. A fixed wall clock can be injected for reset parsing
without replacing the real monotonic clock used by subprocess reads.
No fixture payload is evaluated as executable source. Bundle resources belong
to the unit-test target; Recovery copies each required tracked input explicitly.
See [CLI compatibility evidence](CLI_COMPATIBILITY.md) for the implemented sample
scope and its distinction from real CLI acceptance.

## Unpublished 4.1.8 changes included in 4.2.0: configuration, cancellation and retry continuity

The Claude configuration resolver owns only path/environment selection. The
local usage reader remains the sole global-state reader. The statusline
installer owns immutable installation identity in its wrapper and manifest;
the bridge validates that identity and configuration before forwarding or
capturing; the cache scopes report deduplication to that installation. The
store validates source eligibility before selecting current/history data or
evaluating notifications. A directory conflict is not only a setup label.

CLI option changes retire the client and remove its report without resetting
same-account notification history. Actual identity/context changes retain
their existing invalidation responsibilities.

Codex discovery uses one subprocess-lifecycle ticket for its entire candidate
search. AppStore captures it after retirement settles and before queueing
detached work. A cancellation stops candidate traversal; ordinary incompatible
versions retain fallback behavior. Token usage keeps its existing generation
invalidation and preserves stale/error presentation until a retry succeeds.

## 4.1.6 release: Fable popover visibility

`ClaudeModelLimitVisibility` owns presentation filtering for both current and
historical model rows. Dashboard callers retain its `.all` default. The popover
passes `.popover(showFable:)`: false hides every per-model row while preserving
the shared five-hour/weekly windows; true includes only the exact
`claude.model.fable` bucket. Other model rows remain available in Dashboard.

The popover's switch binds to the local Boolean preference
`claude.popoverShowsFable.v1`, default false, and applies without closing the
popover. Existing viewport sizing handles growth and shrinkage. This policy
does not filter provider snapshots or modify source selection, report age,
native quota pickers, Auto selection, notifications or refresh scheduling.
Toggling performs no provider read or quota-cache write. Keep the same policy
at both current and history call sites so expired reports cannot bypass the
saved visibility choice.

## 4.1.5 release: provider meters and adaptive popover height

Active and cached Claude model limits use `QuotaMeterRow` in the menu popover
and `QuotaCardMeter` in Dashboard, matching the shared-window geometry. Keep
their original model identifiers, precise percentages, reset information and
freshness semantics. These views do not read quota or alter source selection.
The provider viewport must follow both growth and shrinkage of its complete
content, with scrolling only above its maximum height; the command footer must
not reserve space for quota rows that are no longer present.
Claude-only content uses the same viewport so model-heavy reports stay bounded
and shrink when limits disappear; commands remain outside the scroll area.

### Dashboard history meters

`QuotaCardMeter` shares large percentage and continuous progress-bar geometry
between current Dashboard quotas and Claude history. It accepts only presentation
values; callers own current versus historical labels and accessibility text.
History uses the precise remaining percentage, retains its original source time
and current-unknown notice, and adds no countdown, snapshot, request or schedule.
Shared historical windows use the same side-by-side layout as current windows;
historical model limits use full-width meters below them. The terminal-style
popover continues to use `QuotaMeterRow`.

## 4.1.4 release: menu display and single-CLI ownership

`MenuBarQuotaDisplay` is a separate menu presentation value. Current display
reuses the current resolver; accepted history is eligible only when the current
snapshot is absent. Historical Auto selects the shared week before five-hour,
models require explicit selection, and missing manual choices remain unknown.
Native image input carries historical styling; source dates update tooltip and
accessibility text without invalidating unchanged pixels. Historical data does
not enter `QuotaSnapshot`, current Auto, notification policy or reset schedules.
Legacy dual-window metrics remain current-only. Historical options may be saved
through the existing quota-selection keys without manufacturing a snapshot.

Dashboard Display owns provider quota configuration. `ClaudeReadOnceActionView`
shares the existing action across Services and the popover. Report age uses the
accepted observation time, not file-read time; hiding the five-hour countdown is
view-only. `ClaudeQuotaStore.isRetiringCLI` blocks admission until shutdown and
fetch completion both settle. Auto-mode intent is coalesced behind cleanup;
manual one-time requests are never queued or automatically retried. The CLI
command/client and its owned-process termination mechanism are unchanged.

## 4.1.3 release: shared quota meter layout

`QuotaMeterRow` owns only label/bar/percentage/trailing-content geometry. It
accepts presentation values, not a snapshot, source, timer or action. Current
quota callers provide their reset countdown; the historical menu caller keeps
its explicit history heading and original time outside the meter. Exact
percentage text and colors use the unrounded value, while segmented fill keeps
the same integer projection as current quota. No historical meter updates the
native status-item rings, Auto, notifications or reset scheduling.

## 4.1.2 display release: historical quota is not current quota

`ClaudeQuotaHistoryPresentation` is an in-memory, display-only value derived from
one already accepted, selected report when no current snapshot can be produced.
It contains only source, original report time, quota windows and model limits;
account UUIDs and producer identifiers never enter the presentation value.
`ClaudeQuotaStore` owns its publication and clears it on disable or observed
identity invalidation. It preserves the existing source-selection, pending-report
confirmation and late-result generation rules. A file reread does not become a
new observation time; invalid/future report data is not invented into history.

`ClaudeQuotaHistoryView` is shared by the compact popover and Dashboard card.
`ClaudeQuotaHistoryFormatting` reuses the existing percentage, absolute-source-time
and relative-age formatters for those surfaces, native tooltip/accessibility text
and floating expanded detail. Native rings, floating main metrics, Auto choices
and notifications continue using only the existing `QuotaSnapshot` path.
Partially valid reports retain their current-window presentation; model-only
current quota semantics are unchanged. History adds no timer, disk record,
preference, data source or request. Expired statusline reports are not newly
adopted on cold start; persisted local usage data can be reread when still safe.

## 4.1.1 maintenance release

`4.1.1 (25)` keeps the existing sources and polling frequency. The store
isolates an observed cache account context from previously accepted backup
reports and in-flight CLI results. Missing, unsafe or decoded-invalid cache
state after a known account retires that context; a torn JSON write is transient.
A statusline fingerprint identifies a stream, not an authenticated account.
After context loss it needs explicit reconfirmation before it can be selected.
Each pending confirmation has an in-memory UUID captured by the dialog and
checked by the store; an old dialog cannot adopt a replacement report.
The first accepted report establishes a new notification baseline; falling
back to an older observation does not emit fresh recovery notifications.

Eligible reports must yield a usable snapshot at the reference time before
newest-report selection. A selected report remains whole and keeps its original
timestamp. The existing shared-window requirement for model limits is unchanged.

The file helper opens with `O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC` before checking
for a regular, bounded, single-link file. The local usage reader additionally
requires the current owner; existing statusline ownership semantics are retained.
A pre/post-read stamp mismatch is transient and is retried by the next existing
poll. The local reader normally skips unchanged bytes; a rejected future
`fetchedAtMs` has a bounded revalidation point and relevant clock/wake recovery.

`StrictJSONPercentage` centralizes finite, non-Boolean values in 0...100.
Statusline capture decodes windows and producer information from one JSON parse.
Projection still recomputes freshness/expiry every poll but publishes only
changed values. UI Auto captions use the existing quota resolver and do not
start a request. Validation of this release is recorded separately in
[RELEASING.md](RELEASING.md).

## Local usage cache as the primary Claude source (introduced in 4.1.0)

Version `4.1.0 (24)` introduced this source. It changed only the
Claude side; Codex ownership, preferences and cache v2 are unchanged.

### Source tiers

Claude data comes from three tiers. `ClaudeQuotaStore` owns one slot per tier,
the poll schedule and the notification baseline; it never merges slots.

1. **Primary: Claude Code's local usage cache.** Claude Code writes the result
   of its own plan-usage fetch, the data behind its `/usage` screen, into its
   global state file under the `cachedUsageUtilization` key; Claude Code
   2.1.208 and later keep it as "last-known usage". `ClaudeLocalUsageCacheReader`
   interprets that key and nothing else.
2. **Backup: the status-line connection (statusline bridge).** The existing
   passive connection is shown when its report is strictly newer than the
   cache, or when the cache is absent or unreadable. Producer-fingerprint
   confirmation is unchanged.
3. **Last option: the CLI `/usage` read.** It stays default-off behind
   `claude.cliUsageEnabled.v1` and keeps its quota-consumption warning. When
   enabled it runs on the existing refresh interval and its result participates
   in selection; disabling it discards only CLI data. `readOnceWithCLI()` runs
   the official CLI exactly once regardless of the switch. With the switch off,
   its one-shot client retires afterwards; when on, it reuses the regular client.
   If Claude Code writes an updated cache, the primary tier reads it on a later
   poll; Codex94 never writes or force-refreshes that file.

This replaces 4.0.1's rule that CLI mode never loads passive reports. That rule
isolated two mutually exclusive modes whose data could not be compared; 4.1.0
treats the same sources as tiers of one selection with comparable observation
times. Explicit mode switches no longer clear the other source's data. Instead
`ClaudeQuotaFreshnessPolicy.select` decides what is shown. The notification
baseline is kept across eligible tier switches with forward observation time.
An observed cache identity change or loss, a different statusline producer, or
a rejected CLI login resets it. Cross-source account identity is not proven. An
automatic CLI failure is projected while CLI data is shown or while the shown
passive report is out of date. A one-time failure is shown beside its button
only; a successful one-time report participates in normal quota selection.

### `ClaudeLocalUsageCacheReader` ownership

The reader owns the file location, the safe-open rules and the parse. The file
is `~/.claude.json`, or `$CLAUDE_CONFIG_DIR/.claude.json` when that variable is
set in Codex94's own environment, mirroring Claude Code. It opens read-only
with `O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC`, refuses symlinks anywhere in the path, foreign owners,
non-regular or hard-linked files and anything over 16 MiB, and never writes.
It records a size/mtime/inode stamp and returns `.unchanged` without parsing
when the stamp matches, except when a transient read or rejected future timestamp
needs revalidation.

From the usage key it keeps `fetchedAtMs` as the report time (when Claude Code
fetched usage, not when Codex94 read the file), `five_hour`/`seven_day`
utilization with strict ISO-8601 `resets_at`, and model-scoped weekly limits
(`weekly_scoped` entries, at most 16; the older `seven_day_opus`/`seven_day_sonnet`
keys are a fallback). Everything else in the file, including account email,
organization, project paths and MCP settings, is discarded as soon as the JSON
is decoded and is never retained, logged or exported. The `accountUuid` is
returned to the store, which compares it in memory with the previous reading
only to detect a different login and reset the notification baseline. It is
never persisted and never enters the diagnostics export; it is not account
verification for any other purpose.

Bytes that do not decode, for example mid-rewrite, are reported as
`.unparsable`: the store keeps its last good report as a candidate while the
published state reads `invalid`, and the completed write changes the stamp and
is parsed on the next poll. A decoded document without a usable
`cachedUsageUtilization` (after `/logout` or a layout change) is `.invalid` and
drops the previous report.
`ClaudeLocalUsageCacheState` (`absent`, `unreadable`, `invalid`, `valid`) is
published for Dashboard → Services and for the `claudeLocalCache` diagnostics
line; no path accompanies it.

### `ClaudeQuotaFreshnessPolicy`

The policy is pure. The store owns slots and schedule; the policy decides which
report is shown and whether it still counts as current.

- `select(localCache:statusline:cli:at:)` rejects candidates without a usable
  snapshot, starts with the cache and lets a backup
  replace it only when its `reportedAt` is strictly newer; equal times keep the
  primary. Exactly one report is shown, so percentages from different sources
  are never averaged or merged.
- In 4.1.0, `maximumAge(for:)` was 60 minutes for the cache, ten minutes
  for statusline and `max(10 min, refresh interval + 60 s)` for CLI.
  Since 4.3.0 all three sources require an age in `[0, 600)` seconds.
  Increasing the refresh interval does not extend this boundary.
- `isCurrent` also requires a non-empty snapshot. Windows whose reset time
  passed disappear and are never shown as 100% remaining. Past the age limit
  the UI shows the amber cached marker and the data time but keeps the numbers.

### Presentation and models

`ClaudeQuotaSource` gains `localCache` ahead of `statusline` and `cliUsage`.
`ClaudeQuotaReport` carries optional `modelLimits`; `snapshot(at:)` projects
them as extra weekly-only buckets with identifiers derived from the display
name (`claude.model.<slug>`), so a "Fable" weekly limit appears under
**Per-model weekly limits** on the Claude card, in the menu-bar quota picker
and in automatic most-constrained selection. Older cached reports without the
field decode with an empty list. The Claude card shows the source name and the
**Claude Code fetched** time and has three new empty states: no cache yet (run
`claude` in a terminal and enter `/usage`, or use the one-time CLI read), cache
unreadable, and windows expired. Dashboard → Services gains a read-only
**Claude data sources** section showing the three tiers, the current source
and the local-cache state.

### Boundaries kept

No preference key, cache file, entitlement, network endpoint or installer step
is added. `AppUpdateClient.swift` remains the only network client; no HTTP,
OAuth, Keychain, cookie or token reading exists. `security_check.sh` now also
forbids `.credentials.json`, the `Claude Code-credentials` Keychain item,
`SecItemAdd`/`SecItemUpdate`/`SecItemDelete`, `SecKeychain` and the
`api/oauth/usage` endpoint string in production sources, and requires that the
literal `claude.json` appears only in `Services/ClaudeLocalUsageCacheReader.swift`.

Codex94 reads only files the official client leaves on the Mac because
[Anthropic's legal page](https://code.claude.com/docs/en/legal-and-compliance#authentication-and-credential-use)
(2026-02-20) restricts OAuth tokens to Claude Code and native Anthropic apps
and forbids third parties from collecting, storing or intermediating Claude.ai
credentials or session tokens. The paused OAuth work lives in draft PR #44 and
is not part of 4.1.0. Validation records for each revision are separate; see
[RELEASING.md](RELEASING.md).

## 4.0.2 candidate (carried into 4.1.0): callback safety and compact presentation

The system notification adapter accepts callbacks on the system's call-out
queue through an explicit `@Sendable` boundary. It passes transferable status
values and resumes continuations; it must not inherit a MainActor requirement
inside a UserNotifications completion block. The notification controller and
its published state remain on MainActor. Test authorization lookup, permission
completion and delivery completion from a background fake adapter, preserving
disabled defaults and cancellation/generation rules.

Dashboard and the popover reuse the same provider snapshots with different
presentations: large service cards in Dashboard, terminal-style compact rows
and a smaller reset-count display in the popover. This adds no quota request
or reset-consumption path.

`MenuBarServiceMode.compactBoth` renders two separate provider rings in one
native item. `single` retains one provider item; the saved `both` value retains
two independent native items. The existing `menuBarServiceMode.v1` key stores
the choice without migrating `both`. Single-provider items omit redundant
name labels. Keep provider values and stale/error states independent, and
retain the existing image-cache and shared-popover ownership.

The passive Claude source remains **Claude Code statusline output**. Ordinary
Claude App/web chat does not emit that local report, so a configured connection
without data is not evidence of a failed login. The official Usage-page action
opens a fixed HTTPS URL in the system browser; it does not scrape the page or
read cookies, credentials or quota JSON. No quota API is added, and the CLI
reader remains a separate default-off option.

## 4.0.1: independently enabled providers

Version `4.0.1 (22)` was the previous stable release. The `v4.0.0` tag is
retained as an unpublished candidate. Passive statusline reports are the
default Claude data source. The earlier optional CLI input-footer compatibility
fix is retained; it does not make that reader an automatic fallback.

`QuotaProviderID` identifies Codex and Claude. Existing Codex preference keys
and cache v2 stay compatible; new monitoring/display choices and Claude
preferences have their own keys. Monitoring defaults to Codex only. A display
selection never implicitly enables a provider or starts a request.
`claude.cliUsageEnabled.v1` is a separate default-off opt-in for the optional
CLI reader. Existing Claude monitoring preferences do not enable it during
migration. Without it, no CLI client is created and refreshes load only the
passive sources: the local statusline cache and, since 4.1.0, Claude Code's
local usage cache (see above). Turning it off retires in-flight work and clears
CLI reports while leaving statusline monitoring available.

Passive statusline is the default data path. The conditional OAuth proposal was
reviewed against [Anthropic's credential-use rules](https://code.claude.com/docs/en/legal-and-compliance#authentication-and-credential-use)
on 2026-10-03; its authorization prerequisite is not met, so no OAuth transport,
credential reader or refresh-token flow is added. Consequently, OAuth-specific
401/429 handling and automatic sign-in recovery are not claimed as implemented.

The [official statusline schema](https://code.claude.com/docs/en/statusline#available-data)
provides quota windows and a session identifier, but no verified account identity.
CLI mode therefore never loads passive reports as automatic fallback, and
explicit mode switches clear visible data from the previous source (4.1.0
replaces this with tiered selection; see above). Passive monitoring
persists the selected producer fingerprint; another or unknown producer requires
explicit adoption and resets notification comparisons. This is report-stream
isolation, not account authentication, and cannot detect an account change inside
the same session. Cached values are always labelled accordingly. Normal Claude
Code use must supply reports; ordinary App/web chat is not this source. The
monitor never sends a model prompt to populate reports.

`AppStore` composes the existing Codex state, `ClaudeQuotaStore` and global app
services. It routes enable/disable, wake, popover and shutdown events. Each
provider owns its request generation, single-flight operation, background task,
cached data and notification controller/policy. Disabled Codex also invalidates
its Token store. Old results cannot update the next enabled generation.

`ProviderPresentation` shares pure selection/options and snapshot projections
between native status items and the floating panel. `AppDelegate` owns one or
two native status items and one shared popover showing all enabled providers.
All-disabled mode retains a neutral settings entry. `MenuBarStatusRenderer`
keeps the existing sRGB non-template path and includes provider labels in its
image cache key. The floating window follows its saved provider selection and
resizes from the actual available windows.

`ClaudeCLIUsageClient` runs only official Claude Code's built-in `/usage` in an
owned directory. It uses bounded PTY output with screen replay, terminal-query
responses and the shared process-group lifecycle. Unknown terminal/login
screens fail explicitly. `ClaudeResetTextParser` parses supported displayed
dates without fabricating a reset at fetch time plus five hours.

`ClaudeStatuslineBridge` is selected before SwiftUI application startup. It
accepts stdin, forwards the user's previous statusline command and writes only
whitelisted quota data. `ClaudeStatuslineInstaller` owns preview, opt-in
configuration, key backup and conflict-aware removal. The Claude store owns
report freshness: cache reads and duplicate statusline reports cannot renew
quota age, reset-expired windows disappear, and unknown data is never 100%.

Claude reset reads reuse the store's existing 15-second poll; they add no timer.
Raw reported reset dates produce sorted, distinct `resetsAt + 5` targets, even
after their windows disappear from the display. A refresh accepted by the
single-flight path records its start time for due-target coverage. A request begun before a target that
finishes afterward leaves one follow-up read pending, while simultaneous manual,
background and reset reads remain single-flight. A failed reset attempt consumes
that target instead of retrying it every poll; normal refreshes and other due
targets remain eligible. Coverage belongs to the report source/producer context;
passive reports do not inherit a CLI request's coverage. Authentication failure and disable clear
the reset context, and clock rollback does not repeat a consumed target.
`nextAutomaticRefreshAt` is the earlier normal/reset due time, not a guarantee of
execution at that instant: the next poll and any in-flight read can delay it.

Shared quota models preserve Codex's strict integer wire/cache contract while
carrying an optional validated fractional percentage for Claude. Auto selection,
warning colors and notification thresholds compare precise values. Compact
menu-bar percentages are rounded; expanded quota text preserves one decimal.

Validation must cover both enabled services, either service alone, all disabled,
late results, quick re-enable, missing/fractional windows, source changes,
statusline restoration and process cleanup. Synthetic UI/render tests and
unattended live monitoring are separate release evidence.

| Owner | Responsibility |
| --- | --- |
| `AppDelegate` | Compose the running app, own one or two native status items and the shared popover, retain Dashboard and floating-window controllers, route mouse/hotkey actions, and register/remove platform observers. Forward wake and clock events to the store. |
| `DashboardWindowController` / `DashboardWindowState` | Own the reusable window lifecycle, size/restoration behavior, visibility, and selected page. Opening a page must not recreate application services. |
| `FloatingWindowController` / `FloatingWindowState` | Own the reusable native panel, placement/screen fitting, pinning, visibility, and expansion. Receive the existing store; do not own another quota fetcher or polling timer. |
| `AppStore` | Own quota state, cache writes, selection reconciliation, notification observations, freshness-gated popover reads, and single-flight/background/Reset coordination. Own and cancel the bounded transient retry budget; isolate unverified identity from child features. |
| `MenuBarStatusRenderer` | Own the native status-button image, visible-input render cache and appearance/backing-scale observer. Reuse pure SwiftUI content for transparent sRGB artwork; update only accessibility/tooltip text on freshness ticks. Never fetch quota. |
| `TokenUsageStore` | Own on-demand aggregate statistics and their request lifetime. Replace snapshots, reject obsolete results, and manage retired clients without coupling statistics failures to quota status. |
| `AppUpdateController` | Own the explicit GitHub metadata check and its UI state. It does not poll, download, install, or share quota authentication. |
| Token image export views/helpers | Render the current prepared chart without interaction controls or identity; own explicit PNG save/copy actions. Pass the pasteboard explicitly so tests can isolate it. |
| `CodexExecutableLocator` | Own explicit-path precedence, known bundled/standard CLI candidates, and bounded `--version` compatibility checks. Tests inject App roots and synthetic executables. |
| `ClaudeLocalUsageCacheReader` | Own the Claude Code state-file location (home or `CLAUDE_CONFIG_DIR`), the read-only `O_NOFOLLOW` open with its symlink/owner/type/size refusals, the size/mtime/inode stamp, and parsing of the `cachedUsageUtilization` key only. Return a report, the in-memory account identifier and a state; never write, retain other keys, or start a request. |
| `ClaudeQuotaFreshnessPolicy` | Own the pure source-tier selection (cache first; a backup replaces it only when strictly newer) and the per-source maximum ages. Decide only what is shown and whether it is current; own no slot, timer or I/O. |
| Platform and transport services | Own Codex subprocesses, notification delivery, hotkey registration, and the fixed update HTTP request. Keep bounded process-group termination in its existing service. |
| Pure models and support types | Own parsing, date/count rules, selection projections, chart preparation, formatting inputs, and scheduling decisions without starting I/O. |

## Rules for focused reuse

- Reuse a function when the field semantics match. `SourceDay` and
  `StrictJSONInteger` belong in `Support/ServiceValues.swift`, not in a
  Token-specific model imported by the quota parser. Missing is not zero;
  do not impose nonnegative-count rules on quota percentages that intentionally
  preserve extreme inputs before display clamping.
- A request's single-flight status and its source context are separate facts.
  Results from an obsolete executable/identity context must not update state,
  cache, preferences, notifications, or another feature's snapshot. Preserve
  queue completion so the current preference-triggered request can still run.
- Keep quota, Token usage, and update-check lifecycles separate. Their triggers,
  persistence, errors, and cancellation rules differ; shared task syntax alone
  is not a reason to replace them with one generic store.
- Project chart dates and aggregates from a snapshot/range once, then reuse
  them for marks, selection, interval comparison, tables, CSV, and PNG. Custom
  ranges use source-day coordinates; comparison requires complete intervals
  and a nonzero baseline before displaying percentage change. Reuse formatting
  within an explicit locale/calendar/time-zone context; do not share mutable formatter state across
  unrelated actors or silently change the service's date interpretation.
- Views receive state and narrow actions. Rendering relative time, changing
  style/range, or navigating recovery pages must not start quota requests or
  write its cache. AppKit window/input ownership stays at the platform boundary.
- Make the dependencies needed by a test injectable. Use controlled fetchers to
  pause old and new responses independently, and fake notification/update/input
  services instead of real accounts, system registration, or browser actions.
- Reset may retire a Token client in the background, but application shutdown
  must still drain owned clients with the existing bounded termination policy.
  Moving ownership must not weaken process-group cleanup or ignore old results.

## Validation seams

`AppStoreTests` covers quota ordering, cache/selection effects, wake/Reset
coordination, and shutdown. `TokenUsageStoreTests` covers request generations
and retired clients. Version `4.1.0` adds `ClaudeLocalUsageCacheReaderTests`
and `ClaudeQuotaFreshnessPolicyTests` for the safe-open refusals, strict
parsing, stamp reuse, tier selection and per-source ages; both passed in the local Xcode 27.0 run, and CI on Xcode 16.4 is pending. Parser and presentation tests cover strict values, dates,
gaps, chart projections, and CSV. External synthetic UI tests cover actual
window/navigation interactions separately from these model tests. Version
`3.1.0` adds Floating interactions and Token custom-range controls. Image tests
inspect PNG dimensions/format and cached/fresh image text, and use named
pasteboards; actual synthetic
images still need visual review for clipping, labels, theme, and stale status.
Cross-Space/fullscreen behavior needs native-panel acceptance, not a conclusion
from the collection-behavior flags alone.

The release gate builds the Universal App once; the DMG packager verifies its
complete payload and signing boundary. The source installer owns its lock,
staging, and rollback. Share small validation helpers where appropriate rather
than duplicating those ownership boundaries. See [CONTRIBUTING.md](../CONTRIBUTING.md)
and [the release workflow](RELEASING.md) for required evidence and distribution rules.


## 3.1.1: floating quota availability

`FloatingQuotaLayout` derives the strip's 480/680-point preferred width and
compact metrics from the actual selected bucket's optional 5-hour window.
Plan labels do not override real quota data, and a reported 0% remains a real
window. The cold placeholder uses the weekly-only layout.

The controller observes `AppStore.objectWillChange` on the next main-run-loop
turn, after forwarded preference and snapshot values have committed. It reads
the selected menu-bar bucket rather than the independently browsed popover
bucket, and resizes only when the quota layout changes. Fitting uses the
current panel position so a pending drag save cannot restore an older position.
Existing screen clamping, motion preferences, pin state and teardown remain
owned by the controller; layout changes do not request or cache quota data.

## 3.1.2: bundled executable discovery

`CodexExecutableLocator` checks the nested `CodexCLI.app` executable in the two
known `/Applications/ChatGPT.app` and `/Applications/Codex.app` roots before
legacy flat-resource paths. Homebrew and standard CLI fallbacks remain, while
an explicit manual choice is authoritative and is not bypassed on failure.
Discovery does not recursively search directories or read authentication data;
transport and quota-decoding responsibilities remain separate.

## 3.1.3: recovery and native status rendering

The transport validates quota first, then allows a short optional-account read.
The quota response's timestamp is retained across that optional wait. Explicit
authentication failure and shutdown still fail the request. The store owns the
bounded retry budget and cancels obsolete retry tasks with its existing
connection-generation boundary. Missing identity is not paired with a previous
account's details or Token snapshot; notification baselines are isolated too.

`MenuBarStatusRenderer` owns the native button image and reuses
`MenuBarStatusContent` to create transparent, sRGB, non-template artwork. It
rerenders only when visible inputs, appearance or backing scale change. Its
freshness timer updates accessibility/tooltip text only, without quota requests.
The maintainer separately confirmed the reported menu-bar Spaces color flash
was resolved on the tested Mac with the reviewed CI candidate. This does not
cover every macOS version, floating-panel behavior across Spaces, fullscreen,
or keyboard interaction. Static image tests alone do not establish animation
behavior; the exact candidate identity is in [RELEASING.md](RELEASING.md).


## 3.1.4: bounded recovery and schedule presentation

Quota request/transaction budgets are 10/20 seconds; Token usage remains 5/15,
and optional identity remains capped at 2 seconds. Transient quota failures
allow three extra attempts after 5/20/60-second delays. The store continues to
own single-flight reads, retry cancellation and the background/reset schedules.

`nextAutomaticRefreshAt` projects the earliest armed retry, background or reset
deadline only while waiting after a transient failure. Unknown wall-clock
estimates suppress the date. Views share a local `HH:mm:ss` formatter and
localized text; native status text changes do not invalidate its image cache.
No new polling timer is added. Failed transport stages log fixed categories and
durations at error level without server messages or payloads.
