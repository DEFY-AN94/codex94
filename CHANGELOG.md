# Changelog

For Windows tray 0.2.0-preview.2 and its recovery changes, see the
[Windows changelog](windows/CHANGELOG.md).

For current features and installation, see [README.md](README.md) or
[README.zh-CN.md](README.zh-CN.md). Exact candidate, CI, artifact and installation
evidence lives in [docs/RELEASING.md](docs/RELEASING.md). Historical validation
below applies only to its recorded version and does not validate later releases.

## 4.4.0 - 2027-01-01

[4.4.0 (38)](https://github.com/DEFY-AN94/codex94/releases/tag/v4.4.0)
was published on the date above (Australia/Melbourne), following 4.3.3 (37).
See the [theme and installation checks](docs/4.4.0-ACCEPTANCE.md) and
[release record](docs/RELEASING.md#440-release-verification--2027-01-01).

### Added

- Add five optional native Dashboard and menu panel designs. Grove uses
  individual rings, Nightfall focuses an observed trend, Ledger aligns
  reset times, Glacier groups service meters and Orbit pairs quota rings.
  Classic remains the default. Keep the existing appearance preference
  and offer an independent panel override.
- Preview layouts in Display using fixed examples. Crossfade the background
  and selection when the theme changes, respecting Reduce Motion.
- Identify the most constrained low model by name and window when model
  details are collapsed. Keep Claude's source and report age visible in
  the new panels and keep history out of current readings.
- Keep the panel controls in a fixed footer. Expand more actions in place
  for Display, Quit and the separate Claude CLI read with its quota warning.

### Changed

- Rename the existing Theme control to Appearance. Retain system, dark and
  light values. The new layouts put the selected Token chart before lifetime
  statistics and use the chosen chart colors for PNG export and clipboard.
  The floating strip adopts the interface background while preserving sizing.
- Keep provider permissions, model selection, freshness, forecast eligibility,
  alert thresholds, CLI policy and the quota cache unchanged.

### Fixed

- Reset More actions, disclosures and scroll position when a themed panel
  closes. Honor a second click during the native close animation in every layout.
- Give expired Claude records a distinct history treatment in each new theme.
  Keep their source and age above More actions. Use readable warning text
  alongside the orange CLI warning icon.
- Keep Nightfall's details control visible alongside the trend and historical
  readings. Space short time ranges at minute precision and keep the last
  percentage inside the plot. Remove the duplicate Ledger divider.

## 4.3.3 - 2026-12-31

[4.3.3 (37)](https://github.com/DEFY-AN94/codex94/releases/tag/v4.3.3)
was published on the date above (Australia/Melbourne), following 4.3.2 (36).
See the [candidate checks](docs/4.3.3-ACCEPTANCE.md) and
[release record](docs/RELEASING.md#433-release-verification--2026-12-31).

### Added

- Explain when a forecast needs more readings, additional decreases, a new
  report, a reset time or a verified account. Show one shared sampling hint
  in compact views when both windows are waiting for the same observations.
- Separate the last check, original report and last observed change in the
  default quota. Explain the effect of longer refresh intervals without
  altering the current cadence or making additional requests.
- Add a confirmed account-change action for each service. Discard old
  observations, queued work and alert baselines. Codex also discards its
  saved quota and in-memory Token statistics before one new read. Claude
  waits for newer reports and requires confirmation of a new bridge report.
- Distinguish unsupported positive Codex window durations from missing data.
  Keep known windows eligible without treating unknown ones as current quota.

### Fixed

- Keep the Fable switch in the Claude popover header. Showing a model row
  with forecast hints visible no longer pushes the switch below the viewport.

### Engineering

- Add an isolated [Windows command-line probe](windows/README.md) and a
  hosted Windows job with a synthetic app-server. Windows builds are separate
  from the macOS App, release gate and distribution assets.
- Allow one explicit Windows read using the terminal's existing `CODEX_HOME`
  with `--use-current-codex-home`. A nonempty override still blocks the default
  command. An invalid selection stops before the CLI starts.
- Allow slower startup for newly created synthetic app-server executables.
  Explicit timeout checks and all production budgets remain unchanged.

## 4.3.2 - 2026-12-29

[4.3.2 (36)](https://github.com/DEFY-AN94/codex94/releases/tag/v4.3.2)
was published on the date above (Australia/Melbourne), following 4.3.1 (35).
See the [candidate checks](docs/4.3.2-ACCEPTANCE.md) and
[release record](docs/RELEASING.md#432-release-verification--2026-12-29).

### Fixed

- The Claude statusline install preview now uses the App language even if
  macOS uses another language ([#79](https://github.com/DEFY-AN94/codex94/issues/79)).
  Commands and paths are still shown verbatim. Previewing and cancelling
  leave Claude settings untouched.
- Services no longer warns that connection diagnostics are unavailable
  when the optional Claude statusline connection is not installed.
  An installed connection without activity diagnostics still says so.
- Fit all segments of the empty popover meter when quota is unavailable.
  Missing values still display dashes.
- Read and decode Claude Code's local usage file off the main actor. A burst
  of requests shares one pending reread. Results from a stopped service are
  discarded, and the store reconciles local account changes before accepting
  CLI results. After a cache disappears, observing the next account
  invalidates earlier statusline reports and pending CLI reads even if
  a queued reread catches an incomplete file rewrite.
  Wake and clock changes expire visible windows while the file is being read.
  Changing automatic CLI preferences preserves forced time checks and cancels
  queued one-time actions.
- Connection now offers both Codex choices on first use. Overview and Token
  usage guide users there until a choice is made, including after Claude setup.
- Start a new trend when the reported plan changes. Count an exact one-point
  drop even when fractional usage rounds just below that threshold.
- Keep quota trends and forecasts when the reset time differs from the
  first reported reset by up to one second. Forecasts and expiry use
  the latest reported reset. Reset scheduling and notifications are unchanged.

### Added

- Overview can show remaining-quota trends for Codex buckets and shared
  Claude windows. After several recent observations the Dashboard and popover
  show consumption in percentage points per hour and an estimate of whether
  quota will last until reset. The estimate assumes a steady pace. No
  additional reads, notifications or saved history are involved.
- The initial quota choice links directly to Services for Claude setup.
  Unexpected Codex responses and invalid Claude CLI output have localized
  compatibility guidance. See the [evidence matrix](docs/CLI_COMPATIBILITY.md).

### Maintenance

- Separate reset scheduling, quota selection and popover sizing from the
  store and main view. Keep the CLI defaults and existing trust boundaries.
- Pin artifact upload 7.0.2 and download 8.0.2 to reviewed commits. Put
  stable downloads, setup, [new synthetic screenshots](docs/images/readme/PROVENANCE.md)
  and troubleshooting ahead of reference material in both READMEs.

## 4.3.1 - 2026-11-18

Version `4.3.1 (35)` was published on the date above, following the published
`4.3.0 (34)` release. It carries hardening changes and one defect fix. Release
dates use Australia/Melbourne. Exact source, CI, package and acceptance
evidence is recorded in
[docs/RELEASING.md](docs/RELEASING.md#431-release-verification--2026-11-18).

### Fixed

- Stop the statusline install preview from opening as an empty sheet that
  could not be closed. The sheet read its content from view state, and a press
  could present the sheet before the view had refreshed. An empty sheet has no
  Cancel action and also blocked quitting the App, so a new connection could
  not be installed. The sheet is now presented from the preview value itself.
  The pattern dates from 4.0.0. Judging from the source, it stayed hidden
  until 4.1.8, first released in 4.2.0, stopped the store from publishing on
  every preview press. The maintainer observed the empty sheet on the
  published `4.3.0 (34)` and on a `4.3.1 (35)` candidate, both on macOS 27.2;
  other versions were not retested. Removing an existing connection was not
  affected.
- Stop the Claude CLI screen replay from crashing when terminal output carries
  an extreme cursor-movement parameter. Every control-sequence parameter is
  capped at an upper bound when it is parsed, so cursor arithmetic can no longer
  overflow; a parameter too long to parse still counts as omitted, as before.
  Input that did not crash produces the same screen as before.
- Write Claude Code's settings file without escaped slashes (`\/`) when
  installing or removing the statusline connection. Keys are still sorted and
  the file is still rewritten as a whole. The canonical form kept in the
  installation manifest and backup is unchanged, so connections created by
  earlier versions stay recognized and removable; a settings file written by
  an earlier version keeps its escapes until the next install or removal.
- Stop reading a JSON Boolean, a non-finite value, or a number a native
  integer cannot represent (including a floating-point 2^63), as a valid Codex
  app-server response id, error code, percentage, window duration or reset
  time. A quota window whose duration or percentage is rejected is skipped, and
  a reset time that is rejected or outside the supported date range is treated
  as absent while its window is kept. Ordinary integers, fractions (truncated
  toward zero) and integer strings parse as before, including integer
  percentages outside 0–100, which are still preserved and clamped on display.

### Changed

- Require a stable install for new statusline connections: exactly
  `/Applications/Codex94.app` or `~/Applications/Codex94.app`, the rule Launch
  at Login already uses, because the connection saves the App's location in
  Claude Code settings. From a disk image, translocated or build location,
  Services disables the install preview and explains the requirement; a refused
  installation writes no manifest, backup or settings change. Showing and
  removing an existing connection stay available from any location. Removing
  an old record after a conflict still requires the App to run from the same
  path that created the connection; that requirement is unchanged.
- Read the Codex quota cache through the bounded local-file reader already used
  for Claude files: an absolute path without dot segments, at most 1 MiB, one
  singly linked regular file owned by the current user, never a symbolic link
  itself, and opened without waiting on a FIFO. Symbolic links in its parent
  folders stay allowed for this App-owned cache, so a relocated home or Library
  folder keeps working. A cache that fails the check is treated as unreadable
  and the read leaves it untouched; quota appears after the next successful
  quota refresh. Writing the cache is unchanged.

### Validation and acceptance

`script/release_check.sh` passed locally with Xcode 27.2 on commit
`70a878ac45e965d2d6913b3ceaddc2958c2e5061`, which then carried every App
source, resource and project change, with a clean working tree: its hosted
unit suite executed 739 tests with 1 existing skip and 0 failures, and it
verified the Universal App and an unsigned DMG for `4.3.1 (35)` (SHA-256
`f6e60a9d30afa044856f7b2109f581781ce0af363b9d21f3cba674de0fe00295`; a local
artifact, not a release asset).

[CI run 43701836254](https://github.com/DEFY-AN94/codex94/actions/runs/43701836254)
then tested merge `bb9b661a69315f88ab963593fdf1147a2fa078bd` of PR head
`615d89e74bd3375bd4a72f851c97fc76a28b572e` with Xcode 16.4: the release gate
executed 739 tests with the same skip and 0 failures, and all five synthetic
UI smokes passed.
[CodeQL run 43701833517](https://github.com/DEFY-AN94/codex94/actions/runs/43701833517)
passed Actions, Python and Swift analysis. Main-only DMG attestation was
skipped, which is not a successful attestation. An AI assistant reviewed the
run's 53 synthetic images and 45 reports and found no privacy problem and no
layout regression, but the disabled install preview and its requirement
appeared only as fragments behind a popover, never in Simplified Chinese.

Commit `9897b746ea3134a7664d5b09e97d3f903242022e` therefore extends the
Providers UI smoke, and nothing else, to require the disabled preview and the
exact English and Simplified Chinese requirement text and to capture both.
[CI run 43716225216](https://github.com/DEFY-AN94/codex94/actions/runs/43716225216)
tested merge `d0d0b5c52ab6f56c4cfc4d28c8bb9df10d6f5852` of PR head
`008695abf1e90cfc748fcc980426d42b2392da3c`: 739 tests with the same skip and 0
failures, and all five UI smokes passed, including the new Providers
assertions.
[CodeQL run 43716224407](https://github.com/DEFY-AN94/codex94/actions/runs/43716224407)
passed, and attestation was skipped again. An AI assistant reviewed that run's
55 synthetic images and 45 reports: no privacy problem, no layout regression,
and the two new images show the disabled preview and the complete requirement
in both languages.

Acceptance of that run's candidate on 2026-11-16 did not pass. From a
read-only disk image the candidate recognized an existing connection, removed
it without writing escaped slashes and showed the requirement in both
languages. From a temporary copy in a stable location its first press on the
install preview presented the empty sheet described under Fixed, and
installing was never reached. Commit
`a9af9303e36f0a7fec322cd39b34f37d74c1f6ee` fixes it and adds a hosted test
that drives the real view in a real window; the test fails on the previous
sources and passes with the fix. `script/release_check.sh` passed on that
commit with Xcode 27.2 and a clean working tree (740 tests, 1 existing skip, 0
failures; local DMG SHA-256
`ceac1186378b9aa17773f9d64aa1f598adfc77647b2688034d35b929cf21209d`, not a
release asset).

That commit changes App source, so the earlier candidates no longer stand, and
neither does anything observed during that acceptance.
[CI run 43867728225](https://github.com/DEFY-AN94/codex94/actions/runs/43867728225)
tested merge `528c553e78c8900699ae6752ae5e9eee75320e6c` of PR head
`941260b01ce27e1e391054399d3e594d90787e0e`: 740 tests with the same skip and 0
failures, among them the new test, and all five UI smokes passed.
[CodeQL run 43867725050](https://github.com/DEFY-AN94/codex94/actions/runs/43867725050)
passed, and attestation was skipped again. An AI assistant reviewed that run's
55 synthetic images and 45 reports and found no privacy problem and no
blocking layout problem. No image shows the preview sheet, because no UI
scenario opens it.

The maintainer accepted that run's candidate on 2026-11-17. From a read-only
disk image the candidate left the settings file and the manifest of the
existing connection unchanged until the maintainer removed it, and the
removal wrote no escaped slashes. From a temporary copy in a stable location
the install preview presented the filled sheet and never the empty one, a
discarded preview wrote nothing, and Install wrote a settings file without
escaped slashes and a manifest with the matching installation ID. The
acceptance found the known issue below. It did not exercise removing a
connection from a stable location, the English App language, a real CLI read
or any Gatekeeper flow.

The commit that recorded that acceptance changed documentation only.
[CI run 43923606098](https://github.com/DEFY-AN94/codex94/actions/runs/43923606098)
tested merge `35d869cb9c7527d126dceea52155875711a785e9` of PR head
`6f7f6135fbbe95247b063ca4d0ad0159404aab54`: 740 tests with the same skip and 0
failures. Its Display and Recovery UI smokes were canceled unstarted in
attempt 1, because no hosted runner picked them up, and passed in attempt 2;
the other three passed in attempt 1.
[CodeQL run 43923598099](https://github.com/DEFY-AN94/codex94/actions/runs/43923598099)
passed. That run's App is identical file for file to the accepted
candidate's, and an AI assistant's review of its 55 synthetic images and 45
reports found no privacy problem and no blocking layout problem. The
candidate was then merged as `8e1ffefb9cef10f335f8968ee6709da7b18e92a6`.

Final-main CI, provenance, final DMG installation and publication are recorded
in
[the release verification record](docs/RELEASING.md#431-release-verification--2026-11-18).
First-launch Gatekeeper acceptance is not established. Stable download links
identify 4.3.1; later documentation commits do not move its tag or replace its
published assets. Earlier results, including those recorded for 4.3.0 below,
do not validate this version.

### Known issue

- The statusline install preview sheet does not follow the language chosen in
  Codex94. During acceptance it appeared in English, the first macOS
  language, while the rest of the App was in Simplified Chinese; it appears
  to use the macOS language, and no other combination was tried. Its buttons
  work and what it writes is correct. Whether earlier versions behave the
  same was not checked. Tracked as
  [#79](https://github.com/DEFY-AN94/codex94/issues/79) and not fixed in
  4.3.1.

## 4.3.0 - 2026-11-15

Version `4.3.0 (34)` was published on the date above, following the published
`4.2.0 (33)` release. Release dates use Australia/Melbourne. Exact source,
CI, package and acceptance evidence is recorded in [docs/RELEASING.md](docs/RELEASING.md#430-release-verification--2026-11-15).

### Fixed

- Route the application Settings command and Command-comma through the existing
  Dashboard controller, including when the popover is closed. Restore minimized
  windows and preserve the existing section and size instead of opening an empty
  Settings window ([#73](https://github.com/DEFY-AN94/codex94/issues/73)).

### Added

- Record bounded installation-scoped statusline activity separately from quota:
  captured/unchanged data, absent quota fields, expired windows and observable
  capture failures. A small private health file is rate-limited across bridge
  processes and does not store quota, account identity or payloads. Activity is
  not evidence of a new server sample; unavailable diagnostics stay unknown.

### Changed

- Use a strict ten-minute recent-report boundary for every Claude source,
  separating retained display, notification eligibility and automatic-read
  deferral. Preserve original observation times, confirmation boundaries,
  weekly-only reports and cached/history presentation.
- Make optional automatic CLI checks conditional on the accepted report.
  Preserve the configured check cadence, enforce a sixty-second automatic-start
  minimum and shared transient-failure cooldowns of one, two, five, ten and
  fifteen minutes. Keep explicit one-time reads independent of the automatic
  switch, merge competing triggers and reject retired results.
- Keep local rereads passive-only and prevent duplicate/heartbeat data from
  renewing quota freshness, notification eligibility or reset coverage.

### Validation and acceptance

The candidate's cloud gates passed on PR #75 head
`7ee63a8df97d6211e69aa3330615c9c2d1390bc8`: the macOS release gate, all five UI
scenarios with reviewed synthetic captures, and CodeQL. Maintainer-local
acceptance was reported complete on 2026-11-14 with documented limits. Every
executed scenario passed; the items that were partial or not executed are listed
in the [acceptance checklist](docs/4.3.0-ACCEPTANCE.md) and are not claimed as
passes. The candidate was then merged as
`ccdbeb2bd0634736a40405cb408e387a313aedba`.

Final-main CI, provenance, final DMG installation and publication are recorded
in [the release verification record](docs/RELEASING.md#430-release-verification--2026-11-15). First-launch Gatekeeper acceptance
is not established. Stable download links identified 4.3.0 until 4.3.1 was
published; later documentation commits do not move its tag or replace its
published assets.
OAuth/HTTP research is separate and absent from the production scope.

## 4.2.0 - 2026-11-14

Version `4.2.0 (33)` was published on the date above, following the published
`4.1.7 (31)` release. Release dates use Australia/Melbourne. Exact source,
CI, package and acceptance evidence is recorded in [docs/RELEASING.md](docs/RELEASING.md#420-release-verification--2026-11-14).

### Added

- Explain Claude's accepted report, source freshness and recovery actions in a
  source-health card in Dashboard Services, without an additional quota read
  merely from rendering the card.
- Add an explicit local-report reread action that does not launch Claude CLI,
  including when automatic CLI reading is enabled. Preserve source timestamps,
  confirmation requirements and the separate warned one-time CLI action.
- Show the latest completed CLI read's bounded diagnostic through the existing
  Diagnostics flow. Keep it in memory, bind it to the originating read/context,
  and include it only in user-triggered redacted diagnostic copies.
- Add synthetic CLI compatibility fixtures, production-path replay
  tests and source/lifecycle sequence regressions. Keep fixture validation and
  test resources separate from the production App and live compatibility claims.
- Extract the existing CLI evaluation, action-settling and report-stability
  timing into a production helper with deterministic boundary tests. Keep the
  usage-session deadline separate from version-probe and process-cleanup budgets.

This release includes the changes from merged 4.1.8 PR #71 below. Version
4.1.8 was not published separately. Its original preparation and candidate
acceptance remain distinct from the 4.2.0 release evidence in
[the release workflow](docs/RELEASING.md).

### Inherited 4.1.8 changes (unpublished)

The `4.1.8 (32)` candidate was merged but never published as its own release.
Its fixes are included in 4.2.0. The original 2026-11-08 release-preparation date
and earlier candidate acceptance remain in [docs/RELEASING.md](docs/RELEASING.md).

#### Fixed

- Use the same validated `CLAUDE_CONFIG_DIR` for the local usage reader,
  optional Claude CLI and new statusline installations, while preserving the
  different default locations of Claude's global state and settings files.
- Isolate statusline reports belonging to another configuration or retired
  installation. Bind new wrapper calls and cached reports to their installation,
  and keep duplicate-report timestamps within that installation. Existing
  connections in another directory require removal from their original
  configuration before installing a replacement; they are never moved silently.
- Preserve same-account notification thresholds and observation watermarks when
  toggling automatic Claude CLI reads or replacing a statusline connection,
  avoiding duplicate low-quota alerts after falling back to an older report.
  Successful statusline removal no longer appears as a configuration conflict.
- Cancel the complete Codex executable-discovery transaction, including queued
  work and remaining version candidates, while allowing a later fresh lookup.
- Respect an explicit `DEVELOPER_DIR` or the system-selected Xcode in the
  development build/run script instead of forcing `/Applications/Xcode.app`.
- Keep the previous Token statistics failure/stale marker visible while retrying
  with an existing snapshot, clearing it only after a successful response.

#### Changed

- Remove the duplicate custom-date-range change handler in the Token chart.
- Add synthetic regression coverage for configuration/installation boundaries,
  notification continuity, cancellation, retry presentation and Xcode selection.

### Known issue

- When Codex94 receives `Command-comma` with the popover closed, its default
  Settings scene can open an empty window instead of Dashboard. This existing
  behavior is tracked in [#73](https://github.com/DEFY-AN94/codex94/issues/73)
  and is not fixed by this release. Use the menu-bar Dashboard action or the
  floating window's Dashboard button.

Stable download links identified 4.2.0 until 4.3.0 was published. Later
documentation commits do not move its tag or replace its published assets.

## 4.1.7 - 2026-10-18

Version `4.1.7 (31)` was published on the date above, following `4.1.6 (30)`.
Release dates use Australia/Melbourne. Exact source, CI, package and acceptance
evidence is recorded in [docs/RELEASING.md](docs/RELEASING.md).

### Fixed

- Continue evaluating Claude CLI usage output during continuous terminal
  redraws, so incoming bytes do not indefinitely postpone parsing.
- Retain the probe's 20-second default deadline, 1 MiB output cap and one-second
  report stability requirement. Do not accept cached values while the usage
  panel shows `refreshing`.

### Changed

- Add local probe diagnostics containing only fixed-enum `phase`, `result`
  and `issue` values, `usage_sent` and `terminal_received` booleans, and
  `duration_ms`. Do not record terminal text, paths, account details or quota
  values.

## 4.1.6 - 2026-10-18

Version `4.1.6 (30)` was published on the date above, following `4.1.5 (29)`.
Release dates use Australia/Melbourne. Exact source, CI and package evidence
is recorded in [docs/RELEASING.md](docs/RELEASING.md).

### Changed

- Keep all reported Claude model limits, including Fable, visible in Dashboard.
  Default Claude popover quota rows to the shared five-hour and Weekly windows.
- Add a Fable switch inside the popover, off by default for new and existing
  installations. Turning it on adds the reported Fable row for current, cached
  and historical reports; other model limits remain in Dashboard. Save this
  choice across restarts as `claude.popoverShowsFable.v1`.
- Apply visibility changes to the existing popover without a new quota read.
  Preserve native menu-bar Auto/manual quota selection, report timestamps,
  freshness/history labels, notifications and refresh behavior.

No new quota source, credential reader, network endpoint, cache field,
entitlement or automatic CLI read is introduced. Validation for this version is
recorded separately in [docs/RELEASING.md](docs/RELEASING.md).

## 4.1.5 - 2026-10-18

Version `4.1.5 (29)` was published on the date above, following `4.1.4 (28)`.
Release dates use Australia/Melbourne. Exact source, CI, package and installation
evidence is recorded in [docs/RELEASING.md](docs/RELEASING.md).

### Fixed

- Let the multi-provider popover shrink when quota content becomes shorter,
  keeping its commands next to the visible content instead of leaving a blank
  viewport after a quota window disappears. Longer content remains scrollable.
- Apply the same bounded scrolling to Claude-only popovers, including reports
  containing up to sixteen model limits, while keeping command buttons outside
  the scrolling content.
- Give active and cached Claude model limits, including Fable, the same quota
  progress meters as shared windows in both the popover and Dashboard. Preserve
  precise percentages, reset information and source freshness labels.

### Changed

- Show Claude historical Dashboard quotas with the same large percentages and
  horizontal progress meters as current quota cards. Place shared five-hour and
  weekly windows side by side, with model limits below. Keep last-remaining and
  previously-used labels, the current-quota-unknown notice and original source
  time. Historical values remain separate from current snapshots, selection,
  notifications and refresh work.

- Add Codex-only session preparation: a project SessionStart hook for supported
  local sessions, a repository Start skill for Codex Cloud, and a shared bounded
  Git-history helper. Complete checkouts remain unchanged; shallow checkouts
  fetch from the configured origin and verify the result. Strict cloud/manual
  preparation fails on errors; the local hook warns while the security gate
  continues to reject incomplete history. Keep Claude's hook unchanged and
  document cloud environment setup/publication separately from repository files.
  Add focused synthetic tests to the release gate.

- Reorganize the English and Simplified Chinese READMEs around current product
  capabilities, setup and installation. Describe provider service modes,
  Claude source/history behavior and Codex statistics together; keep older
  screenshots explicitly historical. Consolidate version-specific changes and
  validation summaries here instead of stacking them above the product guide.

- Make `script/security_check.sh` refuse a shallow Git clone, where its history
  scans would otherwise pass without the older commits, and ask for
  `git fetch --unshallow`. `install.sh` passes `--allow-shallow-history`
  because the README installs a published tag from a shallow clone; the scanner
  then notes that it covered only the fetched commits. Unknown scanner arguments
  are rejected.

## 4.1.4 - 2026-10-07

Version `4.1.4 (28)` was published on the date above, following `4.1.3 (27)`.

### Changed

- Let native compact provider rings and single-window quota layouts show accepted
  Claude history with a clock and qualified tooltip. Historical Auto prefers the
  shared weekly record, then five-hour; manual zero is preserved and a missing
  historical selection stays unknown. Current quota selection is unchanged.
- Keep historical rendering independent of current snapshots, notifications,
  reset scheduling and floating-window metrics. The legacy dual-window layout
  still uses only current quota and explains its historical-display limitation.
- Consolidate Codex and Claude menu-bar quota pickers in Dashboard → Display,
  including clearly labelled historical options. Preserve saved preferences;
  remove quota pickers from the popover, Overview and Services duplicates.
- Put an explicit Claude single-CLI-read action in the popover with a visible
  quota-consumption warning, progress, cleanup state and result. The same action
  component serves Services. It never enables automatic CLI reading.
- Show Claude's original report time and relative age on separate popover lines.
  Hide only the Claude five-hour row's reset countdown, retaining its absolute
  reset time and data. Dashboard and Codex reset presentation remain unchanged.

### Fixed

- Hold new CLI reads until both the retiring client's shutdown and the previous
  fetch task have completed. Coalesce automatic-mode intent while cleanup is
  pending; repeated one-time clicks are not queued, and disabling monitoring or
  CLI mode clears pending automatic work. No automatic one-shot retry is added.

OAuth remains paused. No new network endpoint, credential reader, preference
key or cache schema is added. Real CLI acceptance is limited to at most two
explicit attempts, with failures counting toward that cap.

### Validation record

The local release gate executed 594 tests, with 1 existing hosted-focus skip
and 0 failures. Final-main CI, all five UI scenarios and CodeQL passed.
Exact package/installation results and the limits of real-CLI acceptance are
recorded in [docs/RELEASING.md](docs/RELEASING.md).

## 4.1.3 - 2026-10-07

Version `4.1.3 (27)` was published on the date above, following `4.1.2 (26)`.

### Changed

- Show accepted Claude history in the menu popover with the same segmented bars,
  quota colors and precise percentage alignment as Codex. Shared windows and
  per-model weekly limits retain the history heading and original source time.
- Reuse a stateless meter-row layout for current and historical quota displays,
  keeping column widths and typography consistent. Long historical model names
  truncate cleanly, with full names and used/remaining values in help and
  accessibility text. Dashboard history keeps its text layout.
- Historical values remain separate from current snapshots, native rings,
  Auto selection, notifications and reset scheduling. No new data read,
  preference or persistent history is added; CLI usage remains default-off
  and OAuth work remains paused.

### Validation record

The local release gate executed 582 tests, with 1 existing hosted-focus skip
and 0 failures. Final-main CI, all five UI scenarios and CodeQL passed.
Package and acceptance evidence is in [docs/RELEASING.md](docs/RELEASING.md).

## 4.1.2 - 2026-10-05

Version `4.1.2 (26)` was published on the date above, following `4.1.1 (25)`.

### Changed

- When all shared Claude quota windows have ended, show the last accepted
  report's remaining/used percentages and original source time in the menu
  popover and Dashboard. Historical values use a muted appearance and a clear
  current-quota-unknown label instead of only the expired-window message.
- Keep history separate from current quota: menu-bar rings and floating main
  values remain unknown, while their tooltip/accessibility text and floating
  expanded row can describe the previous record. Auto selection, notifications,
  reset scheduling and valid-window presentation do not use historical values.
- Reuse source-time, relative-age and percentage formatting across these surfaces.
  Rereading a file never freshens the report time. Missing records, unconfirmed
  sources and invalidated account contexts do not produce invented history.

There is no new request, history database, preference, cache schema, OAuth
integration or automatic CLI usage query. Existing CLI opt-in and its quota
warning remain unchanged; this release does not obtain new cloud usage by itself.

### Validation record

The local release gate executed 582 tests, with 1 existing hosted-focus skip
and 0 failures. Final-main CI, all five UI scenarios and CodeQL passed.
Package, installation and observation evidence, with its limits, is in
[docs/RELEASING.md](docs/RELEASING.md).

## 4.1.1 - 2026-10-05

Version `4.1.1 (25)` was published on the date above, following `4.1.0 (24)`.

### Fixed

- Retire old Claude CLI work and clear backup reports when an observed local
  account changes or its cache context is lost. A newly accepted report starts
  a notification baseline; an older fallback cannot produce recovery alerts.
  Bind passive-report confirmation to the exact pending report, so an open
  confirmation cannot adopt a replacement after the account context changes.
- Exclude reports with no usable shared quota window before selecting a source.
  Keep one complete report and its original observation time; never combine sources.
- Open local quota files nonblocking before checking their type, so an unexpected
  FIFO cannot stall the main thread. Detect writes during reading and retry on
  the existing poll while retaining the last good report.
- Revalidate a rejected future cache timestamp when it becomes eligible, even
  when the file has not changed.

### Changed

- Share safe file reading and strict percentage validation, decode statusline
  input once, and avoid publishing identical display state on every poll while
  still checking freshness and expiry.
- Clarify local re-reading versus Claude Code's fetch time, separate the optional
  scheduled CLI setting from its one-time action, and show the quota resolved
  by Auto. CLI quota-consumption warnings and the default-off setting remain.
- Correct stale current-version and cache-reading descriptions in documentation.
  No OAuth, new data source, preference or cache schema is introduced.

### Validation record

Local and final-main gates passed: 565 tests, 1 existing hosted-focus skip,
0 failures, all five UI scenarios and CodeQL. A 610-second local observation
recorded two successful background refreshes with CLI reading off. Package
provenance and acceptance limits are in [docs/RELEASING.md](docs/RELEASING.md).

## 4.1.0 - 2026-10-05

Version `4.1.0 (24)` was published on the date above. Release dates use
Australia/Melbourne. It carries forward the unpublished `4.0.2 (23)` candidate
below; `4.0.1 (22)` is the previous release.

Claude monitoring now reads Claude Code's own local usage cache first. Codex
behavior is unchanged.

### Added

- Read Claude Code's own plan-usage cache, the `cachedUsageUtilization` key in
  its global state file, as the primary Claude source through a read-only
  `ClaudeLocalUsageCacheReader`. Keep the fetch time, 5-hour/weekly utilization,
  reset times and model-scoped weekly limits; discard everything else in the
  file immediately. Honor `CLAUDE_CONFIG_DIR` the way Claude Code does.
- Show per-model weekly limits as extra Claude quota buckets: listed under
  **Per-model weekly limits** on the Claude card, selectable in the menu-bar
  quota picker, and eligible for automatic most-constrained selection.
- Add **Read once with the CLI** in Dashboard → Services. It runs the official
  `/usage` exactly once regardless of the CLI option, with the same
  quota-consumption warning; Claude Code then refreshes its own cache.
- Show the Claude source name and the **Claude Code fetched** time, and add
  empty states for no cache yet, an unreadable cache, and expired windows. Add
  a read-only **Claude data sources** section to Dashboard → Services that
  describes the three tiers and shows the current source and local-cache state.
- Add a `claudeLocalCache` line (`absent`, `valid`, `unreadable` or `invalid`;
  `none` while Claude monitoring is off) to the redacted diagnostics export,
  without a path or account identifier.

### Changed

- Tier the Claude sources: the local usage cache first, the status-line
  connection (statusline bridge) as backup, the optional CLI `/usage` read as
  the last option. Show exactly one report at a time; a backup replaces the
  cache only when its observation time is strictly newer. Never average or
  merge percentages from different sources. Tiers of the same account share
  one notification baseline; only a different login, a different status-line
  producer or a rejected CLI login resets it.
- Treat a cache report as current for 60 minutes after Claude Code fetched it,
  matching Claude Code's own last-known rule, then show the amber cached marker
  and the data time while keeping the numbers. Statusline reports keep the
  10-minute rule; CLI reports keep max(10 min, refresh interval + 60 s).
  Windows whose reset time passed disappear and are never shown as 100%.
- Let the optional CLI reader run alongside the passive sources instead of
  replacing them. Disabling it discards only CLI data.
  `claude.cliUsageEnabled.v1` keeps its meaning and its default-off state.
  While the option is on and the shown passive report is out of date, the
  card names the CLI failure (for example a required sign-in) as the reason;
  a one-time read reports its failure beside its button only. A cache file
  that stops decoding mid-rewrite keeps the last good report as a candidate
  while the local-cache state reads `invalid`; a decoded file without usage
  data (for example after `/logout`) drops it.

### Security

- Open the Claude Code state file read-only with `O_NOFOLLOW`; refuse symlinks,
  hard-linked files, foreign owners, non-regular files and files over 16 MiB;
  never write it.
  Compare the account identifier in memory only, to detect a different login;
  never persist, log or export it. Re-parse only when the file's
  size/mtime/inode stamp changes.
- Extend `security_check.sh` to forbid `.credentials.json`, the
  `Claude Code-credentials` Keychain item, `SecItemAdd`/`SecItemUpdate`/
  `SecItemDelete`, `SecKeychain` and the `api/oauth/usage` endpoint string in
  production sources, and to require that `claude.json` appears only in
  `Services/ClaudeLocalUsageCacheReader.swift`.
- Keep `AppUpdateClient.swift` as the only network client. Add no HTTP/OAuth
  client, Keychain, cookie or token reading, preference key, cache file,
  entitlement, network endpoint or installer step. Codex94 reads only files the
  official Claude Code client leaves on this Mac; the paused OAuth work in
  draft PR #44 is not part of this release.

The App target and the UI test bundle build locally on Xcode 27.0, and the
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
to stay on while the smoke itself toggles it); the final PR head `f7b197f`
passed every check in [CI 37192101006](https://github.com/DEFY-AN94/codex94/actions/runs/37192101006)
and [PR #46](https://github.com/DEFY-AN94/codex94/pull/46) was squash-merged as
`d0ff9bd`. The release commit `5931618` passed the final-main CI run
37213593738 (test, five UI smokes and DMG attestation; the display smoke on its
second attempt after a job-timeout cancellation) and CodeQL run 37213593623.
The annotated `v4.1.0` tag, the two-asset Release (DMG SHA-256
`658e00bf5fc24239cbe4fe2a8e71a08614ff8ceac29a9e15f8eae7f0e2a669fc`) and its
publication as Latest on 2026-10-05 are recorded in
[docs/RELEASING.md](docs/RELEASING.md).

### 4.0.2 (23) - unpublished candidate carried into 4.1.0

Version `4.0.2 (23)` was prepared as a release candidate but was never tagged
or published; no date is assigned. Its changes below were shipped in
`4.1.0 (24)` above.

#### Fixed

- Keep UserNotifications completion handlers safe when the system calls them
  from a background queue, preventing the inherited MainActor isolation crash.

#### Changed

- Use separate large service cards in Dashboard, compact terminal-style service
  rows in the popover, and a smaller read-only manual-reset count.
- Fit the shared popover to its actual content, removing unused space for short
  reports while keeping longer content in a bounded scroll area.
- Hide redundant provider names in single-service menu-bar items.
- Add the `compactBoth` service-display choice: two independent quota rings in
  one native menu-bar item. Preserve `single` and the legacy `both` mode with
  two separate status items, including existing saved selections.
- Explain that passive quota reports require Claude Code statusline data;
  ordinary Claude App/web chats do not produce those reports. Add an explicit
  system-browser link to the official Usage page.

No new Claude quota API is added. The optional `/usage` reader remains default-off;
this release does not claim automatic App/web quota collection has been restored.

## 4.0.1 - 2026-10-03

Version `4.0.1 (22)`. Release dates use Australia/Melbourne.

Claude monitoring uses passive local reports by default. Direct OAuth remains
deferred pending an officially permitted integration; live `/usage` probing
remains suspended.

### Changed

- Use local statusline reports as the default Claude source. Clearly identify
  unverified account identity, preserve report age, and require explicit adoption
  when the reporting session changes instead of silently replacing quota.
- Isolate passive and optional CLI modes; CLI failures cannot automatically
  replace their result with an account-unverified statusline report.
- Make Claude Code `/usage` a separate, default-off optional reader with a
  subscription-quota consumption warning. Enabling Claude monitoring alone
  reads only existing local statusline reports; disabling the CLI option cancels
  active CLI work.

### Fixed

- Read the installed statusline helper's monitoring preference from the App's
  standard defaults, so an enabled passive connection actually captures reports.
  A packaged-entry-point regression covers enabled, disabled and malformed values.
- Recognize the complete Claude input screen when right-aligned effort or quota
  hints appear beside the mode footer. This allows `/usage` to be sent promptly
  instead of waiting until the read times out.
- Carry forward the dual-provider features below from the unpublished 4.0.0
  candidate. The `v4.0.0` tag is retained unchanged; its Draft Release was removed.

### Validation record

At this release's passive-mode acceptance, the local connection was configured
but no naturally produced report had been observed. Real passive quota was
therefore unverified; synthetic tests do not establish real-account accuracy.
Final release acceptance is recorded in [docs/RELEASING.md](docs/RELEASING.md).

## 4.0.0 - 2026-10-03 (unpublished candidate; tag retained)

Version `4.0.0 (21)` was not published as a stable Release. Its tag remains for
history. Release dates use Australia/Melbourne.

### Added

- Opt-in Claude Code Pro/Max subscription quota monitoring alongside Codex.
  Codex remains enabled by default; each provider owns its connection, refresh
  tasks, notifications and quota selection independently.
- Choose one or two native menu-bar entries. The shared popover presents all
  enabled providers in separate sections, and the floating strip can switch
  providers without changing which monitors are running.
- Read-only Claude quota reporting with fractional percentages, optional
  windows, explicit source/freshness and a reversible statusline integration
  that preserves an existing command and its output.

### Reliability

- Recognize current Claude Code terminal prompts as well as the older shortcut
  hint, while keeping login and folder-trust dialogs separate from command input.
- Wait for the official usage screen to finish refreshing before accepting its
  displayed quotas; cached values do not become fresh while `Refreshing` remains.
- Refresh Claude quota after reported reset deadlines through the existing poll,
  with independent cancellation, source freshness and request coverage.

### Preserved

- Existing Codex Token statistics, chart styles, CSV/PNG exports, quota groups,
  reset-count display, four menu-bar layouts, shortcut and bounded recovery.
- Existing Codex preferences and quota-cache compatibility. Claude Token/cost
  analytics and multi-account aggregation are outside this release.

### Validation record

Candidate `c9e7c01` executed 486 tests, with 1 existing hosted-focus skip and
0 failures, and passed Universal packaging, all five synthetic UI scenarios
and Actions/Python/Swift CodeQL. The maintainer accepted the real dual-provider
popover, menu items and Claude floating strip for that candidate. Its reader
fetched real quotas using native Claude Code 2.1.286 with a default Max profile.
A 626-second observation recorded two Codex and one Claude background refreshes,
plus one popover-triggered read per service, all successful. It included
interaction and does not establish long-term unattended stability. These are
historical candidate results, not validation of 4.0.1 or later release artifacts.

## 3.1.4 - 2026-09-28

Version `3.1.4 (20)`. Release dates use Australia/Melbourne.

### Fixed

- Give quota reads their own 10-second request and 20-second transaction
  budgets while preserving Token usage and optional-account deadlines.
- Spread up to three automatic retries across 5, 20 and 60 seconds after
  transient failures, retaining single-flight reads and cancellation guards.
- Show the next scheduled automatic attempt alongside cached-data recovery
  information, and retain fixed failure-stage timing in diagnostic logs.

### Validation record

The suite executed 396 tests, with 1 existing hosted-focus skip and 0 failures.
Final-main checks, public-asset verification and local background-refresh
observation are recorded in [docs/RELEASING.md](docs/RELEASING.md).
The original fix is [PR #37](https://github.com/DEFY-AN94/codex94/pull/37) for
[issue #36](https://github.com/DEFY-AN94/codex94/issues/36).

## 3.1.3 - 2026-09-28

Version `3.1.3 (19)`. Release dates use Australia/Melbourne.

### Fixed

- Read quota before optional account details, so slow identity requests do not
  discard a valid quota update. Unavailable identity is shown separately and
  does not reuse a previous account's identity or Token snapshot.
- Recover transient quota failures with a bounded retry policy and avoid a
  redundant request when a recently refreshed popover is opened again.
- Distinguish cached/Stale status from an active refresh and use the native
  status-button image path for colored menu-bar content. The maintainer
  verified that the reported Spaces-transition color flash is resolved on the
  tested Mac; this acceptance is separate from automated rendering tests.

### Validation record

The suite executed 381 tests, including 11 menu-bar renderer tests, with
1 hosted-focus skip and 0 failures. [Release CI](https://github.com/DEFY-AN94/codex94/actions/runs/36345607838)
passed four synthetic UI scenarios; [CodeQL](https://github.com/DEFY-AN94/codex94/actions/runs/36345607726)
passed Actions, Python and Swift. The Spaces-color acceptance above applies only
to the tested Mac and exact reviewed CI candidate, not every macOS version,
fullscreen configuration or keyboard path. Final-main assets and installation
are separate records in [docs/RELEASING.md](docs/RELEASING.md). The original fix is
[PR #34](https://github.com/DEFY-AN94/codex94/pull/34) for
[issue #33](https://github.com/DEFY-AN94/codex94/issues/33).

## 3.1.2 - 2026-09-27

Version `3.1.2 (18)`. Release dates use Australia/Melbourne.

### Fixed

- Restore automatic Codex CLI discovery for the newer nested executable in
  the known `ChatGPT.app` and `Codex.app` bundles at
  `Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex`, instead of
  leaving quota views on the last successful cached snapshot after discovery
  fails.
- Retain the legacy bundled executable as a fallback and preserve explicit
  manual-path precedence and the existing Homebrew and standard CLI fallbacks.

### Validation record

Local validation executed 353 tests, with 1 hosted-focus skip and 0 failures.
Final-main checks, published assets and installed-App acceptance are recorded
separately in [docs/RELEASING.md](docs/RELEASING.md). The compatibility fix is
[PR #31](https://github.com/DEFY-AN94/codex94/pull/31) for
[issue #30](https://github.com/DEFY-AN94/codex94/issues/30).

## 3.1.1 - 2026-09-23

Version `3.1.1 (17)`. Release dates use Australia/Melbourne.

### Fixed

- Hide the floating strip's 5-hour column when the selected quota bucket does
  not provide that window. Weekly-only accounts use a 480-point strip; buckets
  with both windows keep the 680-point layout. Screen fitting still applies.
- Resize the same floating panel when its quota windows change, preserving its
  top-left position where screen space allows, normal typography, pin/expanded
  state, and manual-refresh behavior. Layout changes reuse the existing
  snapshot and make no request.
- Allow local security checks in linked Git worktrees by excluding only the
  Git administration entry; source and history scanning remain enabled.

### Validation record

Local validation executed 345 tests, with 1 hosted-focus skip and 0 failures;
the skip is not a pass. External UI, security, final-main packaging and
installed-artifact results are recorded separately for this version in
[docs/RELEASING.md](docs/RELEASING.md); the preceding release's results are not
substitutes.

## 3.1.0 - 2026-09-23

Version `3.1.0 (16)`. Release dates use Australia/Melbourne.

### Added

- Add a compact floating quota strip, targeting 680 × 90 logical points, with
  pin, drag, hide, and expand controls. It reads the existing quota snapshot;
  the refresh action appears on freshness hover or keyboard focus and uses
  the existing manual refresh path. The popover shortcut remains unchanged.
- Add custom inclusive source-date ranges alongside 7-day, 30-day, and
  all-returned views. Show reported daily average, selected-interval peak,
  coverage, and the preceding equal-length interval's reported total/coverage.
  Show percentage change only when both intervals are complete and the prior
  total is nonzero; missing days remain unreported.
- Export the selected chart as PNG or copy its image after a user action.
  Images follow the selected range, bar/line style, language, and appearance,
  with fetch time, coverage, and any stale-data notice. CSV export remains.

### Privacy and validation

- Store only floating pin state and position in two new preferences;
  visibility, expansion, custom dates, and Token snapshots remain memory-only.
  Add no polling cadence, reset-credit consumption, history database, network
  endpoint, system permission, or signing-policy change.
- Add synthetic Floating UI coverage alongside Display, Recovery, and Token
  usage; extend usage checks for custom ranges and image-export controls.
  Validate PNG rendering and copying with synthetic data and named test
  pasteboards. Native
  NSPanel behavior across Spaces and fullscreen apps needs separate validation.

### Validation record

The local suite executed 340 tests, with 1 skipped and 0 failures. The hosted
keyboard-focus check could not establish a key window and is not a pass.
PNG checks included actual-image stale/fresh text recognition and isolated
pasteboard verification. The release record separately identifies the four
external UI scenarios, Actions/Python/Swift CodeQL and final source/artifact
acceptance. Native keyboard focus, Spaces and fullscreen behavior remain
separate from rendering and panel-flag checks; earlier screenshots and
interaction records retain their original provenance.

## 3.0.1 - 2026-09-21

Version `3.0.1 (15)`. Release dates use Australia/Melbourne. This maintenance
release prepares shared parsing and presentation boundaries for later features.

### Fixed and optimized

- Prevent quota responses from an obsolete executable or identity context from
  changing current state, cache, pinned selection, notifications, or Token
  statistics. Preserve the existing single-flight queue and refresh priority.
- Share strict source-date and nonnegative-count validation where field rules
  match, keeping unknown values distinct from zero and preserving quota's
  separate percentage handling.
- Reuse prepared chart data and date-formatting context instead of rebuilding
  them during chart interaction, without changing source-date gaps, range
  semantics, bar/line selection, or CSV contents.
- Move retired Token usage client cleanup off the main actor during reset;
  retain synchronous shutdown draining and the existing bounded process-group
  termination algorithm.
- Reject invalid development-script modes before stopping any Codex94 process
  or starting a build, and document component ownership and reuse rules.

No new feature, broad timer/store rewrite, cache migration, signing-policy
change, or automatic installation is part of this maintenance scope.

### Validation record

This release's evidence includes 315 hosted tests, Display/Recovery/Token usage
CI scenarios, Actions/Python/Swift CodeQL and verification of its final-main
Universal App and DMG. Unchanged 0.3.0 screenshots and maintainer interaction
records retain their original provenance; they are not new 3.0.1 manual
acceptance. Final CI-package acceptance is recorded separately in
[docs/RELEASING.md](docs/RELEASING.md).

## 0.3.0 - 2026-09-21

Version `0.3.0 (14)`. Release dates use the maintainer's Australia/Melbourne
calendar; GitHub publication timestamps are recorded in UTC.

### Added

- Add an on-demand **Token usage** Dashboard page using the official
  `account/usage/read` endpoint: service-reported lifetime and peak daily tokens,
  streaks, longest turn duration, a daily chart and an exportable daily table.
- Keep statistics in memory, independently of quota polling and connection
  status. Missing values and missing dates remain unknown; repeated reads replace
  the snapshot instead of adding usage again. Unsupported Codex versions display
  a dedicated message without breaking the menu bar.
- Add 7-day, 30-day, and all-returned daily views ending at the latest source
  date, exact values on chart hover/selection, and CSV export of the displayed
  daily records. Preserve source-date gaps and distinguish unknown data from
  explicit zero; do not infer an account reporting timezone or complete coverage.
- Add a remembered bar/line chart choice, with selected-date guides centered
  on each bar or data point. Line segments stop at missing source dates.
- Add **Check for updates** in About. A manual click reads this repository's
  latest public stable GitHub Release, displays its version and plain-text
  notes, and offers a validated Release-page link in the system browser.
  Downloading and installing remain user-managed.

### Security and privacy

- Keep Token usage snapshots in memory except for a user-requested CSV export.
  Ignore thread details and retain the existing Codex authentication boundary,
  independent quota status, and cache schema v2.
- Disclose the new direct GitHub metadata request. It sends no Codex account or
  usage data, uses no cookies or credential-store access, and persists no update
  results. Add no background update polling, automatic app download/install,
  system profiling, signing-key storage, or third-party runtime dependency.

### Documentation evidence

The retained bar/line screenshots were captured with synthetic May 2033 daily
records during candidate testing in [CI run 35521556558](https://github.com/DEFY-AN94/codex94/actions/runs/35521556558).
Their exact provenance remains in [PROVENANCE.md](docs/images/readme/PROVENANCE.md).
The published tag and distribution assets remain bound to this release; later
documentation does not replace its evidence or validate later versions.

## 0.2.2 - 2026-09-20

Version `0.2.2 (13)`.

### Added

- Add a fourth dual-window menu-bar layout that displays one selected bucket's
  5-hour and Weekly values together. Save its bucket choice independently;
  preserve the original three layouts and their existing quota-selection rules.
- Let mouse left-click and right-click on the menu-bar item toggle the same
  popover, keeping the existing refresh-on-open behavior.
- Add a configurable global shortcut for the same popover action, unset by
  default and requiring Control or Option, with optional Command and Shift.
  Opening the popover keeps normal refresh behavior.
- Add opt-in local quota notifications, disabled by default. Explicit enabling
  requests macOS notification permission. Start with 20% and 10% remaining
  thresholds that can each be adjusted or disabled, the default bucket, optional
  extra buckets, and optional recovery alerts. Keep observation baselines and per-window-cycle
  deduplication in memory.
- Add a prominent, read-only **Manual quota resets** (**手动额度重置**) card to
  Popover and Overview. The card displays the available count without a reset
  button, using the existing response's authoritative
  `rateLimitResetCredits.availableCount`. Preserve
  zero, show missing/null data as unavailable, distinguish a cold unfetched
  state, and label retained values after failed refreshes as cached.

### Compatibility

- Keep notification authorization checks compatible with the Xcode 16.4
  toolchain without transferring system notification objects across actors.

### Security and privacy

- Keep cache schema v2 and exclude the reset-credit count and individual credit
  details from disk. Add no reset-redemption control or consume RPC.
- Store only new preferences under `dualWindowBucketSelection.v1`,
  `globalHotKey.v1`, and `notifications.v1`. Notification messages contain the
  bucket name, window, and percentage without email; macOS Notification Center
  can retain delivered messages. This optional local system service is not
  remote telemetry.
- Retain the existing Codex subprocess/authentication boundary. Add no session
  or auth-file readers, history collection, multi-account management, or updater.

## 0.2.1 - 2026-09-12

### Fixed

- Keep Launch at Login status observable when returning to the app and show a
  localized failure without exposing system error details. Tests use a fake
  service and do not register real Login Items.
- Clamp extreme quota percentages before subtraction so malformed snapshots
  cannot overflow while computing the remaining percentage.
- Keep a session-only consumed Reset watermark across clock rollback and later
  snapshots; reuse the existing single-flight refresh and no-retry behavior.
- Change a saved bucket/window selection to Auto when a fresh successful
  snapshot confirms it is absent. Cache loading and refresh failures preserve
  the preference; an option returning later does not undo Auto.
- Let the popover fall back to the first displayable bucket when the default
  bucket has no windows. Keep weekly-only data valid without plan-type rules,
  hard-coded model availability, or retirement dates.
- Preserve requested window presets when fitting a smaller screen, distinguish
  long quota-bucket names in menus, and localize the executable picker using
  the selected app language.
- Make source installation require running copies to be quit, use a unique
  locked staging transaction, verify the App, and restore the old copy when a
  replacement fails. Preserve recovery files if rollback cannot finish.

### Maintenance

- Share strict App-target version/build parsing between the release gate, CI,
  and UI fixtures. CI uses committed metadata; local checks support worktree
  changes. Keep the isolated fixture loader and tracked-input checks.
- Keep complete App verification in the DMG packager and retain a single
  Universal Release build, both architecture checks, and two explicit assets.
- Correct published stable-version instructions and retain historical
  changelog entries and synthetic screenshot provenance.

### Security and privacy

- Retain cache v2, existing preference keys, fixed Codex subprocess requests,
  and current authentication, network, permission, and entitlement boundaries.
- Continue unsigned, unnotarized Universal DMG and source distribution from
  the published `v0.2.1` tag.

## 0.2.0 - 2026-09-03

### Added

- Add a first-party, Universal 2 (`arm64` + `x86_64`) DMG path for technical
  users on macOS 14+, while retaining source installation from the annotated
  `v0.2.0` tag through `script/install.sh`.
- Add a native `package_dmg.sh` create/verify workflow for the unsigned,
  unnotarized `Codex94-0.2.0-macos-universal-unnotarized.dmg` and its one-line
  SHA-256 checksum file. The mounted image contains only `Codex94.app` and an
  `Applications -> /Applications` shortcut.
- Upload short-lived CI candidates and generate main-only GitHub artifact
  attestation for the DMG. Attestation records repository/workflow/commit
  provenance; it is not Apple signing, notarization, or a security verdict.

### Changed

- Accept both `/Applications/Codex94.app` and
  `~/Applications/Codex94.app` as stable Launch at Login locations while
  rejecting mounted images, translocation, downloads, temporary locations,
  approximate paths, and symlinked App leaves.
- Build the Release App once as exact Universal 2, verify both architecture
  slices as ad-hoc signed with Hardened Runtime, no Team ID, and no entitlement
  keys, then pass that same App into DMG packaging.
- Document the DMG and source-install tracks, checksum and attestation checks,
  Apple Privacy & Security → Open Anyway flow, two uninstall locations, and the
  requirement not to run both installed copies at once.

### Security and privacy

- Keep the outer DMG completely unsigned, without Developer ID, Apple
  notarization, stapling, or an automatic updater. Only the App inside has the
  existing ad-hoc Hardened Runtime signature; users must verify the exact
  checksum and make their own trust decision before using Apple's official
  Open Anyway flow.
- Keep runtime data access, cache/preferences, subprocess behavior, network
  boundary, entitlements, and permissions unchanged. DMG staging and CI upload
  allowlists exclude source, credentials, identity, real quota, preferences,
  cache, logs, screenshots, and private paths.
- Adopt a manual non-replacement policy for published assets. SHA-256, GitHub
  Release API digests, and attestation can detect drift, but Immutable Releases
  is not enabled and the platform does not prevent an authorized maintainer
  from replacing an asset.

## 0.1.9 - 2026-08-30

### Added

- Add a default Dashboard Overview that reuses the existing connection status,
  freshness presentation, menu-bar quota picker, bucket ordering, and quota rows
  to show every displayable bucket and only its returned 5-hour or Weekly
  windows. Empty data is explicit and never presented as `0%`.
- Schedule one in-memory post-reset refresh for the earliest future target among
  displayable windows, strictly at `resetsAt + 5` seconds or later. Equal targets
  are deduplicated; wake, system-clock, and adjacent refresh handling continue
  through the existing single-flight coordinator without a Reset-specific retry.
- Show the exact version and build in About with a user-triggered copy action,
  and add a project link to `https://github.com/DEFY-AN94/codex94` while retaining
  the existing creator link.

### Changed

- Apply all three saved menu-bar layouts immediately to the existing status item
  and its width instead of waiting for the next app launch.
- Derive UI-fixture version and build metadata from the exact committed app
  target at `GITHUB_SHA`, retain the explicit build-input allowlist, and use a
  fixture-schema temporary-path prefix rather than a release-version prefix.

### Security and privacy

- Reuse `menuBarLayout.v1`, cache schema v2, the existing RPC/parser/process
  boundary, and the existing permission set. No preference key, cache field,
  persistent Reset ledger, identity field, authentication access, direct network
  interface, background helper, telemetry, or system permission is added.
- Keep Overview rendering read-only with respect to quota requests, cache, and
  connection state, and omit email, executable paths, and raw bucket identifiers
  from the page and its accessibility identifiers.
- Share one user-triggered clipboard component between redacted Diagnostics and
  About version copying. Tests use an isolated named pasteboard rather than
  reading, clearing, or overwriting the user's general pasteboard.

### Validation

- Add deterministic coverage for Overview routing and rendering, exact About
  metadata and isolated copying, Reset target/single-flight/wake/clock behavior,
  live menu-bar layout changes, and committed-metadata UI fixture preparation.

- [PR #11](https://github.com/DEFY-AN94/codex94/pull/11) retains the exact-head
  test, Display/Recovery UI, Actions/Python/Swift CodeQL and final App acceptance
  record. The retained synthetic Overview capture was reviewed for layout and
  privacy. Keyboard activation, AXPress and hosted tooltip exposure were not
  claimed as passed.

## 0.1.8 - 2026-08-29

### Added

- Add Ring + Percentage, Percentage Only, and Ring Only menu-bar layouts.
  Layout choices are saved for the next app launch; the default keeps the
  existing 58 pt status item and 52x22 pt content.
- Add independent, opaque sRGB overrides for healthy, warning, critical, and
  hard-unavailable error colors. Colors update immediately; Restore Default
  Colors clears only those overrides, leaving other preferences unchanged.
- Show localized absolute Reset dates, minute-precision times, and the UTC
  offset at the reset instant alongside the existing countdown. Popover rows
  use a separate secondary line and measured natural height; Dashboard
  Connection shows the actual resolved menu-bar quota, including fallback.
- Add Open Connection or Open Diagnostics to issue banners. These actions only
  navigate within the existing Dashboard; ordinary opening preserves its
  current section. Connection includes sign-in guidance without executing login.
- Share the Reset description across visible content and accessibility labels,
  with English and Simplified Chinese strings and separate recovery buttons
  with dedicated labels.

### Changed

- Center status badges inside a visible ring; Percentage Only uses a fixed
  trailing badge slot. Refreshing/cached badges keep the connection accent;
  hard-unavailable badges, banners, and the Dashboard error dot use the separate
  error color, defaulting to the unmodified theme red.
- Preserve fixed quota thresholds of 50% and 20%. Display preferences, Reset
  rendering, and recovery navigation do not request quota or write quota cache;
  the existing launch, popover, scheduled, wake, and manual refresh paths remain.

### Security and privacy

- Store layout and color choices under `menuBarLayout.v1` and
  `statusAccentOverrides.v1`. Colors use normalized six-digit uppercase `RRGGBB` values;
  invalid stored entries fall back per role. No new identity fields, quota
  schema, credentials, network interface, or permissions are introduced.
- Document the local UI preferences, use synthetic test/screenshot fixtures,
  and report CI, GUI, and screenshot validation separately. Replace the four
  popover/Dashboard images with reviewed synthetic release captures; retain
  the unchanged default menu-bar example from the previous stable version.

### Validation record

This release passed the full GitHub test/release job, synthetic Display and
click-functional Recovery UI jobs, and Actions/Swift CodeQL. Screenshot sources
remain recorded in [PROVENANCE.md](docs/images/readme/PROVENANCE.md).

## 0.1.7 - 2026-08-28

### Added

- Show the last successful quota age in the popover header and in the menu-bar
  and popover accessibility descriptions, including distinct refreshing,
  cached, unavailable, and no-success states in English and Simplified Chinese.
- Refresh once after a system wake when no successful snapshot exists or the
  last success is at least 60 seconds old. Fresh snapshots are left unchanged,
  and wake requests reuse the existing single-flight refresh path.

### Fixed

- Cancel and reap in-flight Codex version probes and app-server process groups
  during app termination with bounded cleanup, preventing refresh children from
  remaining after Codex94 exits.

## 0.1.6 - 2026-08-24

### Fixed

- Keep quota severity independent from connection and data freshness. Cached
  snapshots retain their last known green, amber, or red quota color, while
  refreshing, cached, and unavailable states use distinct blue/cyan status
  badges.
- Show a gray `--` when no quota snapshot is available instead of presenting
  missing data as `0%`.

### Added

- Add a pure, tested `StatusPresentation` mapping shared by the menu bar and
  popover, with localized English and Simplified Chinese help and combined
  accessibility labels for quota and connection state.

## 0.1.5 - 2026-08-23

### Fixed

- Keep the popover at 500 pt wide while following the active quota content's
  natural height, preserving the header's top spacing without leaving unused
  space below shorter single-window or multi-window layouts.
- Restore compatibility with Codex CLI 0.149 by replacing the removed
  `-a untrusted` app-server argument with `-a never`, while retaining the
  read-only sandbox.

### Added

- Parse the default Codex quota bucket and additional named model buckets from
  `rateLimitsByLimitId` without merging independent quotas.
- Add independent model-bucket browsing in the popover and dynamic menu-bar
  selections. `Auto` now chooses the lowest remaining percentage across every
  displayable bucket and window.
- Add a versioned quota cache with backward migration for legacy snapshots and
  display-mode preferences.

### Security and privacy

- Keep authentication inside the Codex app-server boundary: Codex94 does not
  add OAuth handling, direct quota HTTP requests, or authentication-store
  access.
- Keep cache v2 limited to quota-bucket identifiers and names, plan and window
  metadata, percentages, reset times, and fetch time with owner-only
  permissions.

## 0.1.4 - 2026-08-14

### Security

- Normalize executable paths and strictly validate version strings before
  copying redacted diagnostics.
- Expand current-tree and Git-history checks for credentials, private machine
  paths, and email addresses while allowing only explicit test fixtures.

### Documentation and project maintenance

- Add matching English and Simplified Chinese project guides with language
  navigation.
- Add sanitized Terminal Dark menu bar, popover, and Connection screenshots.
- Document public source installation, security reporting, clipboard behavior,
  and the Codex-assisted vibe-coding workflow.
- Add Issue and pull request templates, SHA-pinned CI, and Dependabot coverage
  for GitHub Actions.

## 0.1.3 - 2026-08-13

### Fixed

- Refresh account information when switching from quota-only mode, including
  when another refresh is already running.
- Apply system, dark, and light appearances immediately across Dashboard,
  popover, and menu-bar content.
- Shorten Simplified Chinese theme labels to `深色` and `浅色`.

### Security and release readiness

- Ignore relative `PATH` entries and bound Codex version-probe output and time.
- Terminate complete Codex subprocess groups, including spawned descendants.
- Redact executable version diagnostics and expand static secret checks.
- Reject debugger attachment entitlements in Release builds.
- Check both working-tree and committed release content for whitespace errors.
- Add privacy, contribution, release, CI, and changelog documentation.

## 0.1.2 - 2026-08-13

- Made the menu-bar item more compact and added deterministic click-away closing.
- Moved refresh frequency to Connection settings.
- Added Dashboard size presets and the About page.

## 0.1.1 - 2026-08-13

- Fixed popover percentage titles, Weekly labels, Dashboard title layout, and the
  fixed sidebar toggle position.

## 0.1.0 - 2026-08-12

- Initial local development baseline.
