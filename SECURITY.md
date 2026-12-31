# Security

## 4.4.0 candidate — local interface themes

Both style preferences select built-in SwiftUI views from a closed list.
There is no theme file loader, downloaded asset, new entitlement or provider
request path. Selecting a layout cannot change the app's authorization,
quota cache, selected model or automatic CLI policy. The themed panel uses
the existing one-time Claude action with its visible quota warning. Expanding
the menu of actions does not invoke the CLI.

## Windows tray preview

The tray and console probe share the same CLI boundary. The tray's **Find
desktop CLI** action asks Windows for the current user's installed Codex
package and checks only the bundled console program. An ambiguous package
result requires manual selection. Both entry points check the local path
and Windows executable subsystem before running the version check. This
prevents accidentally launching the similarly named GUI. It cannot verify
the publisher or prevent file replacement. Choose trusted programs only.

Choose the executable and confirm any current custom home before connecting.
The default interval is five minutes. Manual mode disables scheduled reads,
including wake, open, reset and retry triggers. Connection restoration is a
separate opt-in limited to the packaged desktop CLI. The tray re-resolves
the package on launch, compares a salted tag of the home choice and repeats
path checks before each read. A changed home requires reconnection. A saved
file cannot supply arbitrary executable paths, arguments, commands or home
directories. A matching directory does not prove account identity.

On Windows, error handling examines only a matched RPC envelope, a bounded
message prefix and fixed status/delay fields. Errors never supply commands
or request destinations. Malformed responses, ambiguous results and explicit
authentication or permission errors do not start automatic retries. Temporary
failures reuse the same single-flight reader, CLI checks and local pipes.
Recovery does not alter the machine's network, proxy settings or login.

Starting with `--tray` hides the main panel but still honors a remembered
connection. The CLI probe remains one-shot. Tests use synthetic hosts and
temporary settings. Neither the panel nor the strip can consume reset credits.

## 4.3.3 — account boundaries and Windows probe

The Mac account-change controls retire pending work and clear the selected
service's observation and alert context. For Codex, the saved quota is
discarded only after a bounded, owner-checked decode and a second file stamp
check. The operation never recursively removes a path. If validation or removal
fails, the App reports the failure and avoids replacing that file during the
current run until a successful retry. The Claude action neither writes to
provider files nor starts a CLI session. It retains the existing confirmation
and cooldown gates.

The independent [Windows experiment](windows/README.md) requires an explicit
native executable path and a one-shot request. Users must verify the chosen
executable's provenance. An expected name and version cannot prove trust.
Only the CLI handles login. The probe uses local standard streams, a bounded
response reader, fixed arguments and deadlines. Remote requests, malformed
frames and server errors cannot trigger tools or print the original payload.
By default a nonempty `CODEX_HOME` blocks the read. The Windows-only
`--use-current-codex-home` option selects the current process value once.
It accepts no path argument and requires an existing absolute directory on a
local fixed drive. The probe checks each path component for reparse points
before launching the CLI. It rejects roots, relative paths, network and device
paths, traversal and alternate data streams. Failure stops the read without
selecting a different home. Only use a trusted directory whose contents and
parents are under trusted control. A path check cannot establish that trust
or prevent subsequent changes to the filesystem.

CI uses a synthetic apphost without provider credentials. No Windows build
is installed or uploaded as a release asset by that job.

## 4.3.2 — local reads and display

The background reader retains the existing file checks, byte limits and
decoder. Its result must match an active request before the main actor can
apply it. A superseded read cannot start a CLI session. The store still owns
CLI admission and process retirement. Preview localization does not rewrite
the generated command or change installation, confirmation or removal rules.

Only presentation consumes session trends. A prediction cannot authorize
a refresh, defer a reset, send a notification, prove identity or make a
stale observation recent. No new file, cache field, credential access,
network destination, entitlement or permission is introduced. The CI
artifact actions remain pinned to full commits with unchanged permissions.

## 4.3.1: installation location and input hardening

Version `4.3.1 (35)` narrows existing inputs on top of `4.3.0 (34)`. It adds
no data source, file, permission, entitlement or network path.

A new statusline installation is refused unless the App runs from exactly
`/Applications/Codex94.app` or `~/Applications/Codex94.app`, the rule Launch at
Login already applies, because the generated command persists the App's
executable path in the user's Claude Code settings. The decision is taken once,
when the App creates its installer at launch, and is not evaluated again:
preview refuses on it first and the locked installation enforces the same
decision a second time. A refusal writes no manifest, backup or settings
change. Setup state, removal and conflict recovery never consult the rule, so
an existing connection is still shown and can be removed from any App location.
Removing an old record after a conflict keeps its earlier, unchanged
requirement that the App run from the same path that created the connection.

Installing or removing a connection writes the settings file without escaped
slashes. The canonical bytes used for the manifest, backup and conflict
comparison are unchanged, so connections created by earlier versions are still
recognized and removable.

The CLI screen replay caps every control-sequence parameter at an upper bound
when parsing, so extreme values in terminal output cannot overflow cursor
arithmetic and stop the App. A parameter too long to parse still counts as
omitted, and input that did not crash produces the same screen as before.

Codex app-server response ids, error codes and quota-window fields no longer
accept a JSON Boolean, a non-finite value or a number the native integer type
cannot represent, including a floating-point 2^63. Such a value is absent
instead of being wrapped into a plausible one: a quota window whose duration or
percentage is rejected is skipped, and a reset time that is rejected or outside
the supported date range is absent while its window is kept. Ordinary integers,
fractions (truncated toward zero) and integer strings parse as before, and
integer percentages outside 0–100 are still preserved and clamped at projection.

The Codex quota cache is read with the shared safe local-file reader. Its path
must be absolute without dot segments; the cache file itself is never followed
as a symbolic link and must be one singly linked regular file owned by the
current user, at most 1 MiB, opened with no wait on a FIFO. Symbolic links in
its parent directories are deliberately still allowed for this App-owned cache,
so a relocated home or Library folder keeps working. A cache that fails the
check is unreadable; the read never deletes or rewrites it, and cache writing
is unchanged.

Version 4.3.1 also fixes the install preview, which could open as an empty
sheet that could not be closed. The fix changes how the sheet is presented and
nothing else: the same preview is shown, and no file access, command or stored
format changes.

An earlier build did not pass acceptance because of that defect. The fixed
build passed CI, and on 2026-11-17 the maintainer accepted it after exercising
the statusline connection from a disk image and from a temporary copy in a
stable location. Removal from a stable location, the English App language, a
real CLI read and any Gatekeeper flow were not exercised. In that acceptance
the preview sheet appeared in English, the first macOS language, instead of
the Simplified Chinese chosen in Codex94
([#79](https://github.com/DEFY-AN94/codex94/issues/79)), which changes no file
access, command or stored format. Validation, the limits of that acceptance
and the final release evidence are recorded in
[the release workflow](docs/RELEASING.md#431-release-verification--2026-11-18).

## 4.3.0: local activity and automatic-read admission

Version `4.3.0 (34)` retains the existing official-client
authentication boundary. No OAuth, token, cookie, Keychain, direct Claude HTTP
client, entitlement or new external service is added. Separate HTTP research
does not enter the production build.

One new application-owned `statusline-health.json` sidecar records only schema,
installation identifier, observation time and a fixed outcome. It is capped at
4 KiB and at one write per fifteen seconds per installation across bridge
processes. Its path is derived from the existing private Claude support directory,
not supplied by statusline input. Safe local-file validation, private permissions,
atomic replacement and the installation lock protect it; the bridge revalidates
the current installation under that lock. Retired invocations cannot write a
new installation's activity. Removal targets only a matching owned record.
The existing quota cache schema and wrapper arguments remain unchanged.

Activity proves neither an account identity nor a server quota sample. It does
not alter report timestamps, notification baselines, source adoption or reset
coverage. A missing/unreadable diagnostic cannot prove the bridge was not called:
lock, permission and early-exit failures may prevent recording. Health writes
are best-effort and must not change the original statusline's output, exit status,
cancellation or process cleanup. No raw input, quota value, account/session data,
filesystem path or free-form error is persisted in the new record; its installation
identifier is not included in redacted diagnostic copies.

Version 4.3.0 separates cached display from strict recent-report eligibility
(less than ten minutes for all Claude sources). Only eligible accepted reports
may drive quota alerts or defer an automatic CLI attempt. Pending producers and
configuration/installation mismatches retain the existing isolation. Missing
five-hour data is not a failure when a valid weekly report exists.

Automatic CLI admission remains default-off, single-flight and bounded by the
existing process limits. Ordinary triggers first check the accepted report;
automatic starts are at least sixty seconds apart and transient failures share
completion-based 1/2/5/10/15-minute cooldowns. These deadlines and failure counts
are memory-only, and do not grant authority to read credentials or execute model
prompts. The explicitly requested one-time action remains distinct from automatic
admission and the passive-only reread action. Late results remain bound to their
original read/context. Codex's own refresh behavior is unchanged.

Earlier boundaries and historical changes follow below. Validation, the limits
of local acceptance and final release evidence are recorded in
[the release workflow](docs/RELEASING.md#430-release-verification--2026-11-15).

## Boundary

Codex94 launches the user's existing Codex executable with the fixed command
`codex -s read-only -a never app-server --stdio`, then requests quota data through
`account/rateLimits/read` over local stdio JSON-RPC. Version `0.3.0 (14)`
also requests service-reported aggregate Token usage through the official
`account/usage/read` method on first entry to the statistics page or an explicit
statistics refresh. This request is independent of quota polling. The sandbox
remains read-only and the noninteractive child cannot request an approval.
Codex itself owns authentication. Codex94 does not implement OAuth or a direct
HTTP client for quota or Token usage and does not directly inspect authentication
stores, browser state, session logs, or local usage databases.

Version 4.0.1 adds optional Claude subscription monitoring through an explicitly
installed local statusline bridge by default, with a separate optional official
Claude Code `/usage` reader. Authentication remains inside Claude Code. There is no
direct Claude quota HTTP/OAuth implementation or credential-store access.
The CLI reader has a separate, default-off opt-in with a quota-consumption
warning. Enabling Claude monitoring does not opt into CLI sessions. While the
CLI reader is off, automatic and ordinary manual refreshes read only local files
(the explicit one-time CLI action is separate): in
4.0.1 the statusline cache alone, and from 4.1.0 also Claude
Code's own usage cache in `.claude.json` (read-only, `cachedUsageUtilization`
key only). Disabling the CLI reader cancels and retires an active reader.
In 4.0.1, source modes are isolated: a CLI failure does not adopt an
account-unverified statusline report (4.1.0 replaces this
isolation with tiered selection). Passive monitoring pins its selected report
stream and asks for explicit adoption when a different session reports; a
session fingerprint never proves account identity. No OAuth token access or
refresh is implemented.
The CLI probe has an owned working directory, disabled tools/hooks/MCP and
remote-control startup, bounded output and a deadline. Only a recognized
built-in usage action is submitted; unexpected login/onboarding screens are
reported rather than interpreted as a prompt.
The child requests disabled automatic updates and prompt/session-history
writes through documented process-local flags. Older Claude Code releases may
not implement the history flag. Version-output validation establishes expected
CLI compatibility, not publisher identity; installed executables remain part
of the user's trust boundary.

Statusline JSON is untrusted input. The bridge bounds parsing and stores a
small allowlist of quota windows, source/timestamps and opaque producer hashes.
It preserves an existing user-supplied statusline command and its stdout;
that command retains its original local execution authority. Installation
previews the change, preserves unrelated settings, backs up only the previous
statusline key and checks for conflicting changes before restoration. The
manifest and cache use private local files; neither is included in releases.
See [PRIVACY.md](PRIVACY.md) for the new configuration and cache inventory.

Version `4.1.0 (24)` adds one read-only file source and no
new network path. `ClaudeLocalUsageCacheReader` opens Claude Code's global
state file `.claude.json`, in the home directory or in `CLAUDE_CONFIG_DIR` when
Codex94's own environment sets it, read-only with `O_NOFOLLOW`. It refuses
symlinks, hard-linked files, foreign owners, non-regular files and files over
16 MiB, parses the bounded JSON, interprets only the `cachedUsageUtilization`
key and discards every other key, including account email, organization,
project paths and MCP settings. It never writes, and normally re-parses when the
file's size/mtime/inode stamp changes. Version 4.1.1 additionally retries
transient reads and revalidates future timestamps. The cache is untrusted input:
percentages must be finite values from 0 to 100, timestamps must be strict
ISO-8601 with a zone, model-limit rows are capped at sixteen and malformed rows
are skipped, and a malformed or partially written cache keeps the previous
report. The `accountUuid` value is compared in memory only to detect a
different login; it is never persisted or logged.

Sources are tiered, not merged: the local usage cache is primary, the
status-line connection (statusline bridge) is the backup when its report is
strictly newer or the cache is absent or unreadable, and the optional CLI
`/usage` read is the last option. The CLI reader stays default-off with its
quota-consumption warning; it is no longer mutually exclusive with the passive
sources, and a **Read once with the CLI** button runs the official CLI exactly
once under the same warning. Exactly one report is shown at a time; tiers of
the same account share one notification baseline, which only a different login,
a different status-line producer or a rejected CLI login resets.
`script/security_check.sh` additionally forbids `.credentials.json`, the
Keychain item name `Claude Code-credentials`, `SecItemAdd`, `SecItemUpdate`,
`SecItemDelete`, `SecKeychain` and the `api/oauth/usage` endpoint string in
production sources, and requires that the literal `claude.json` appears only in
`Services/ClaudeLocalUsageCacheReader.swift`. `AppUpdateClient.swift` remains
the only network client. No HTTP/OAuth client, Keychain, cookie or token
reading was added: Anthropic's credential-use rules reserve OAuth tokens for
Claude Code and native Anthropic apps, so Codex94 reads only files that the
official client leaves on the Mac. The paused OAuth work is draft PR #44 and is
not part of 4.1.0.

The app is intentionally not App Sandboxed because the child Codex process must
access its own existing login state. Hardened Runtime is enabled for installed
artifacts. The Codex child receives only `HOME`, an absolute-entry-only `PATH`,
`TMPDIR`, and locale values. RPC responses and version output are bounded, all
requests have deadlines, and child processes are terminated after use.
The Claude child also receives the current OS username for its own login lookup,
a fixed terminal/locale, and the process-local update/history controls above.
The app does not forward arbitrary authentication variables from its environment.

Codex94 validates that an executable produces a bounded, single-line
`codex-cli` version response. This checks compatibility; it is not a code-signing
or publisher-identity guarantee. Users must trust the installed or manually
selected Codex executable. Codex may make network requests using its existing
login, but Codex94 never receives that credential.

Version `0.3.0` adds one separate direct network client for the About
page's user-initiated **Check for updates** action. It requests only
`https://api.github.com/repos/DEFY-AN94/codex94/releases/latest`, using a bounded,
timed HTTPS request and an ephemeral session with cookie, credential, and cache
storage disabled. Redirects and HTTP authentication challenges are rejected;
normal system TLS certificate validation remains enabled. No Codex credentials,
quota, Token usage, prompts, or system profile are sent. GitHub can receive
ordinary connection metadata such as the IP address and request headers.

Release metadata is untrusted input: the checker validates stable-release
status, the version, and this repository's HTTPS Release-page URL. Notes are
plain text. The system browser owns subsequent navigation and downloads after
the user opens that page. The check does not verify an installation package,
download or install an App, relaunch it, or run in the background. See
[docs/updating.md](docs/updating.md) for the user flow and maintenance boundary.

## 4.2.0: source-health actions and replay boundaries

The Claude source-health presentation projects existing accepted report and
source state; it is not another reader or authentication check. Its local-report
reread action is passive-only even with automatic CLI reading enabled. It cannot
silently start a CLI read, approve a pending stream, repair/remove an installation
or bypass a configuration conflict. The warned one-time CLI action and existing
statusline confirmation/recovery flows retain those responsibilities.

Completed CLI diagnostics use fixed categories and bounded numeric/Boolean
fields. Read/context guards reject late diagnostics from retired operations;
terminal text, raw errors, paths, account identifiers and payloads do not enter
the new presentation or diagnostic copy. These changes add no source, endpoint,
credential reader, entitlement or persistent diagnostic record.

Compatibility fixtures are explicitly synthetic, bounded test data. Drivers
exercise production parsing/client paths with predefined test actions; fixture
text must not become shell code or an arbitrary command. Test resources belong
only to the test bundle, and Recovery's disposable source copy still uses an
explicit per-file build-input allowlist. Public UI artifacts remain limited to
reviewed synthetic window captures and curated summaries, never raw replay
transcripts or RPC. A passing replay establishes only the recorded sample's
behavior, not real-account or whole-version compatibility.

## Inherited unpublished 4.1.8 changes: configuration and installation boundaries

These changes were developed for the 4.1.8 candidate, never published
separately, and are included in 4.2.0.

One validated configuration-directory resolver is shared by the Claude local
usage reader, optional CLI environment and statusline installer. Only a valid
`CLAUDE_CONFIG_DIR` override is added to the Claude child environment; the Codex
environment allowlist and credential boundary remain unchanged. The resolver
does not read files. The existing local usage reader remains the sole reader of
Claude's global state and retains its file restrictions.

New statusline installations bind an opaque random installation identifier to
the generated wrapper command, installation manifest and report-cache metadata.
The bridge checks the invocation and configuration against the current
installation before forwarding/capturing. A retired invocation cannot borrow a
new installation's original command or label old quota with its identifier.
Report fingerprints and observation watermarks are scoped to an installation;
the identifier proves neither an account identity nor publisher trust.

A manifest for another configuration does not authorize writes to its recorded
path or automatic adoption of its reports. The user must return to that
configuration to remove its connection before installing another. Legacy and
unbound report handling retains explicit source-confirmation boundaries; known
configuration/installation mismatches cannot be approved around those checks.
All regressions use synthetic settings, subprocesses and notifications.

## Distribution trust boundary

Since version `0.2.0`, Codex94 offers a Universal 2 DMG for technical users alongside the
existing source-install path. The outer DMG is completely unsigned, has no
Apple Developer ID signature, and is not notarized or stapled. The App inside
is ad-hoc signed with Hardened Runtime only; its two architecture slices are
checked for integrity, runtime, no Team ID, and no entitlement keys. This does
not establish publisher identity or Apple trust, and macOS may block the first
launch.

Verify `Codex94-4.3.3-SHA256SUMS.txt` before opening the DMG. The optional
GitHub command can verify repository/workflow/commit provenance for the exact DMG:

```bash
gh attestation verify Codex94-4.3.3-macos-universal-unnotarized.dmg \
  -R DEFY-AN94/codex94 \
  --signer-workflow DEFY-AN94/codex94/.github/workflows/ci.yml \
  --source-ref refs/heads/main \
  --source-digest e3377ace0c60aade0303dd2d4ca5f274383733b0 \
  --deny-self-hosted-runners
```

A matching
checksum or attestation is not notarization, malware review, a security audit,
or Gatekeeper approval. If the exact release is trusted, use only Apple's
[Privacy & Security → Open Anyway](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/26/mac/26)
flow. Do not disable Gatekeeper or remove quarantine attributes.

Codex94 has no automatic updater. Published DMG/checksum assets follow a manual
non-replacement policy. SHA-256, GitHub Release API digests, and attestation can
detect drift, but GitHub Immutable Releases is not enabled and the platform
does not prevent an authorized maintainer from replacing an asset.

## Stored data

Cache v2 contains only quota-bucket identifiers and optional names, plan type,
window type and duration, used percentage, reset timestamp, and fetch timestamp.
It is stored under `~/Library/Application Support/Codex94` with owner-only
permissions. It excludes account identifiers, email, credentials, executable
paths, and raw RPC data; legacy snapshots are migrated into the same minimized
schema. Account email and the popover's currently browsed model are memory-only.
`UserDefaults` stores UI choices, including the preferred menu-bar quota
selection, refresh frequency, account-information mode, and an optional
manually selected Codex path. See [PRIVACY.md](PRIVACY.md) for the complete
inventory.

Version `0.1.8` introduced only local UI preferences for menu-bar layout
(`menuBarLayout.v1`) and four independent opaque sRGB color overrides
(`statusAccentOverrides.v1`, normalized uppercase `RRGGBB`). Version `0.1.9`
reuses those keys and cache schema v2 unchanged. It applies layout changes to
the existing status item immediately, and its default Overview reads the same
snapshot without exposing email, executable paths, or raw bucket identifiers.

The `0.1.9` post-reset task exists only in memory and reuses the existing
Codex-subprocess request and single-flight coordinator. It chooses the earliest
future displayable-window target at `resetsAt + 5` seconds or later, consumes a
target after at most one attempt, and persists no ledger. Logs do not include
Reset timestamps, bucket identifiers, account data, or paths. About version
copying is user-triggered and shares the same bounded clipboard component as
redacted Diagnostics. These changes add no credential access, identity field,
cache field, preference key, direct network interface, background helper,
telemetry, entitlement, or system permission.

Version `0.2.0` does not change that runtime boundary, cache schema, preference
inventory, authentication access, direct-network behavior, entitlement set, or
system permissions. DMG staging and CI upload allowlists contain the packaged
App and release metadata only; they exclude credentials, identity, real quota,
preferences, cache, logs, screenshots, and private filesystem paths.

Version `0.2.1` keeps these boundaries. Extreme numeric inputs are
clamped before remaining-quota arithmetic, and a session-only watermark avoids
repeating consumed Resets after clock rollback. A fresh successful snapshot
may change an unavailable pinned quota selection to Auto using the existing
preference; cached data and failed requests cannot trigger that change.
Launch at Login tests use a fake service, not real registration. The source
installer requires running copies to be quit, verifies a unique staged App,
and retains recovery files when rollback cannot safely restore the old App.

Version `0.3.0` keeps Token usage summaries and daily date/token pairs in
memory. It ignores thread-level response fields and does not add statistics to
cache v2. Each successful read replaces the previous snapshot rather than
accumulating usage. Missing values and dates remain unknown, not zero. A
user-requested CSV export writes only the reported daily dates and exact token
counts in the selected range to the chosen destination. That exported file
persists independently of the app's memory-only statistics.

`tokenUsageChartStyle.v1` stores only the selected `bar` or `line` presentation
in `UserDefaults`. Chart style and date-range changes are local presentation
operations, not additional usage requests. Manual update-check results and
release notes also stay in memory; the checker adds no stored authentication,
update feed, signing key, automatic installation, or third-party runtime
dependency. These additions do not change the distribution signing policy.

### 3.1.0 additions

The floating panel projects the existing quota snapshot and uses the existing
manual refresh action. Its only new persisted fields are pin state and screen
position (`floatingWindowPinned.v1`, `floatingWindowPosition.v1`); visibility
and expansion are not persisted. It adds no polling, credit consume request,
authentication access, permission, or entitlement.

Custom Token dates and comparison metrics are local projections of the loaded
snapshot. Missing days and zero baselines do not produce invented growth
percentages. PNG export and chart-image copying are explicit user actions;
images contain only the chart/range, fetch time, coverage, and stale-data
notice, without identity or raw RPC. PNG files and the system clipboard are
user-directed outputs, not a statistics cache or history store. Tests use
synthetic data and isolated named pasteboards, never the general pasteboard.
The existing subprocess, fixed GitHub endpoint, and distribution-signing
boundaries remain unchanged.

## Supported versions

Version `4.1.6 (30)` adds the local `UserDefaults` Boolean
`claude.popoverShowsFable.v1`, default false. Claude popovers show shared
five-hour/weekly rows by default; opting in adds only the reported Fable model
row for current, cached and historical reports. Dashboard retains all reported
model limits. This presentation preference does not change native quota
selection or add a data source, credential access, endpoint, request, quota-cache
field, entitlement or persistent usage history.

Version `4.1.5 (29)` changes Claude quota presentation and bounded popover
layout without adding an App data source, endpoint, credential reader,
preference key or cache schema. Its Codex session preparation and shallow-history
scan guard operate in development/source-install workflows, not inside the App.
Contributor and release checks require complete Git history; only the source
installer may explicitly use the documented limited-history scan.

Version `4.1.0 (24)` adds the read-only Claude Code usage-cache
source, source tiering, the one-time CLI read and per-model weekly buckets
described above. It adds no quota API, credential access, preference key,
cache file, entitlement or installer step. The App target and the UI test bundle build locally on Xcode 27.0, and the
hosted unit suite passed there: 544 tests executed, 1 existing hosted-focus
skip, 0 failures. The metadata, installer and security-scanner script
self-tests also passed locally, and `script/release_check.sh` passed
locally on Xcode 27.0 for `4.1.0 (24)`: it verified the Universal App and an
unsigned DMG candidate (SHA-256
`9be68277c0f6db6d820da06e3da0b9f8bb29dba7bb99a999d0eeefe9facb9fd0`; a local
artifact, not the release asset). On CI (Xcode 16.4) the `test` job and the
display, floating, recovery and usage UI smokes passed for the first PR head;
the providers smoke failed four times on test-side causes that were
corrected afterwards (an exact-text assertion predating the cached-data
prefix, a fixture whose scoped Fable limit was the tightest window and
relabelled the native item, a new screenshot name missing from the artifact
allowlist, then a fixture-policy check that still required the CLI opt-in
to stay on while the smoke itself toggles it); the release commit passed
every check on final main, and the published release is recorded in
[docs/RELEASING.md](docs/RELEASING.md).

The unpublished `4.0.2 (23)` candidate, carried into 4.1.0, repairs a
notification callback actor boundary and changes presentation. It adds no
quota API, credential access or automatic installer. The fixed official Claude
Usage link is opened only by an
explicit user action in the system browser; Codex94 does not read the resulting
page or browser session. Claude Code `/usage` remains independently default-off.

Version `4.0.1 (22)` uses passive Claude reports by default with explicit
report-stream adoption and a separate default-off CLI reader. The retained
`v4.0.0` tag identifies an unpublished candidate, not a supported stable release.

The supported published stable version is [`v4.3.3 (37)`](https://github.com/DEFY-AN94/codex94/releases/tag/v4.3.3),
released on 2026-12-31 (Australia/Melbourne).
Feature branches and `main` may contain development work that has not passed
release acceptance. Current stable-version links identify the published release.
Version `3.1.4` adjusts bounded quota deadlines and permits three extra
read-only attempts after transient failures. Failure-stage logs contain fixed
categories and timings, not raw payloads. The next-attempt display uses existing
in-memory schedules and adds no permission, endpoint or persistent account data.

Version `3.1.3` prioritizes quota over optional identity, adds a bounded
transient-error retry budget, and renders menu-bar status through native
non-template images. Authentication failures remain errors, and unavailable
identity never inherits another account's details or Token snapshot. Rendering
and freshness tooltips add no account output, network endpoint or permission.
The authentication, stored-data and distribution trust boundaries above remain.
The bundled-CLI discovery compatibility introduced in `3.1.2` is retained.

Version `0.1.8 (9)` passed the full GitHub test/release job, synthetic Display
and click-functional Recovery UI jobs, Actions/Swift CodeQL, and separate
synthetic A/B GUI smokes. For `0.1.9 (10)`, PR #11 remains the historical record
for exact-head test, Display/Recovery UI, Actions/Python/Swift CodeQL, and final
App acceptance. The synthetic Overview image embedded in the README has been
visually and privacy reviewed. Contributor validation guidance is documented in
[CONTRIBUTING.md](CONTRIBUTING.md); static source checks alone are not runtime
security or release evidence. Every release candidate needs its own checks,
candidate App acceptance (before Ready unless the maintainer explicitly
authorizes another order), and final CI artifact/tag/Release verification and
maintainer acceptance before publication. The [4.3.3 release record](docs/RELEASING.md#433-release-verification--2026-12-31)
documents the final package checks and the limits of local acceptance.
The installed App matched all eight files from the verified final DMG.
First-launch Gatekeeper behavior remains unverified.

## Reporting

Use GitHub's **Report a vulnerability** link when it is available in the
repository Security tab. If private vulnerability reporting is temporarily
unavailable, do not open a public Issue or publish sensitive details; contact
the maintainer only through an existing private channel.

Include only the redacted diagnostics generated by the app, and review them
before sharing. Never include tokens, cookies, account identifiers, raw RPC
payloads, private paths, or other sensitive information. See
[GitHub's private reporting documentation](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/report-privately).
