# Release workflow: source + technical-user DMG

The published stable version is [`v4.4.0 (38)`](https://github.com/DEFY-AN94/codex94/releases/tag/v4.4.0),
released on 2027-01-01 (Australia/Melbourne). Later docs-only commits do not
move its tag or regenerate its assets. Keep public download and source-clone
instructions on the published release until a later publication is confirmed.

Each release uses one verified source commit, one annotated tag, and exactly
two manual assets: a Universal 2 DMG and its one-line SHA-256 checksum. The outer
DMG is unsigned and unnotarized. The inner App is ad-hoc signed with Hardened
Runtime, no Team ID, and no entitlements. GitHub attestation proves provenance
of the DMG; it is not Apple signing, notarization, malware review, or Gatekeeper
approval. The checksum is the second asset, not a separately attested subject.

## 1. Authorization and acceptance

Each gate needs separate explicit maintainer authorization:

1. Commit, push the development branch, and create a Draft PR.
2. Mark that Draft Ready, after the maintainer accepts the candidate App.
3. Merge the reviewed PR.
4. Create and narrowly push the annotated tag at the verified release commit.
5. Create a Draft GitHub Release using that existing tag and upload two assets.
6. Install/replace the final CI App and perform maintainer-led Open Anyway
   acceptance where needed.
7. Publish that Draft as the public Latest Release, not a prerelease.

An earlier authorization does not authorize a later gate. Candidate App
acceptance before Ready and final CI DMG/install acceptance are separate.
Launching an explicitly approved candidate does not authorize replacing an
installed App or operating real Login Items/System Settings. Keep pending
acceptance visible in the PR. Never mark Ready merely because CI is green unless
the maintainer explicitly authorizes a different order, as recorded for the
4.2.0 candidate below.

## 4.4.0 candidate scope

[PR #88](https://github.com/DEFY-AN94/codex94/pull/88) added five optional
Dashboard and menu panel themes to 4.3.3 (37). The PR head
`1a8c36555e998572ede37c9b15f61e3cc3ed89e1`, its
[tested merge](https://github.com/DEFY-AN94/codex94/actions/runs/52997352475)
`fedad4d9bb556461b15671fccc939fd2e4d1ba24` and the squash commit
`ac045f905ff750f38a4d9750b8ffa4e6b19d76ad` share tree
`c74c02df2e074e0c0a7c0dabff680ddc26406ce2`.

The maintainer authorized local replacement and delegated the
[candidate checks](4.4.0-ACCEPTANCE.md). The installed local Release build
from `59dda19` matched the PR head's local rebuild across all eight files.
Its executable SHA-256 was
`710adbc9410fc5ffae2711a0b9fdfac66904acb85071d8b259c20bfed29328bf`.
The separate [hosted PR package](https://github.com/DEFY-AN94/codex94/actions/runs/52997352475/artifacts/18344975939)
had executable SHA-256
`808aab30d9fde30cd808250f7e0c896d447f2c1b19d3455b1cd8e7c433e0c804`
and DMG SHA-256
`d590d1ca2b0e04442415270ab4a73865941e16a54b5a9a9e3aa42c0b57273bd2`.
Both toolchains ran 809 XCTest cases, with one existing key-window skip
and zero failures. All five hosted UI scenarios and the Windows probe
passed. [CodeQL](https://github.com/DEFY-AN94/codex94/actions/runs/52997345211)
passed for Actions, Python and Swift.

The maintainer confirmed 2027-01-01 (Australia/Melbourne) and authorized
the date review, annotated tag, two-asset Draft, final installation checks,
publication as Latest and the subsequent documentation review. Final
package and installation checks are in the
[4.4.0 release record](#440-release-verification--2027-01-01).
For rollback, 4.3.3 ignores the new theme preferences and retains the
existing appearance and quota cache.

## 4.3.3 candidate scope

[PR #85](https://github.com/DEFY-AN94/codex94/pull/85) started from
`5ef2ea742542fe072832fdc410af448d4ddfc92e`. Its head
`c74860215dfe29b0fc725e79e834d5ac7e8c7410`, tested merge
`873b5e2db308ffe237cb8a4c5af3b9a9e16b6c85` and squash commit
`f9d727b275aaed6eed89b4692f00241952018e5f` share tree
`1876334932a4fd7ace90df65412f7d1e2914e992`. The maintainer authorized
the merge after [Mac and Windows acceptance](4.3.3-ACCEPTANCE.md).
See the [4.3.3 changes](../CHANGELOG.md#433---2026-12-31).

The [candidate CI](https://github.com/DEFY-AN94/codex94/actions/runs/52740444361)
passed on attempt 5 after retries for unassigned hosted Macs. The release
gate ran 794 XCTest cases with one existing key-window skip and zero failures.
All five synthetic UI scenarios passed. The review covered 55 images and
45 reports. [CodeQL](https://github.com/DEFY-AN94/codex94/actions/runs/52740439435)
reported no results for Actions, Python or Swift on the PR head. The Windows
job passed 203 synthetic assertions on x64 and built both x64 and ARM64.

The eight App files from artifact `18237059441` matched the installed
candidate accepted on `8590103`. The executable SHA-256 was
`ab08cb37ab4b38aa0cede468d9948f968da268759f9a8eb9992f6c590dc18bef`.
The separate Windows command-line probe passed a single live x64 read
using the explicitly selected current Codex home. It is available in
source and adds no file to the two-asset macOS distribution.

The maintainer authorized the date review, annotated tag, two-asset Draft,
publication as Latest and the follow-up documentation. Version 4.3.3 (37)
was published on 2026-12-31 (Australia/Melbourne). The maintainer accepted
retaining the existing installation after successful package verification,
provenance checks and file-for-file comparison. First-launch Gatekeeper
behavior remains unverified. See the [release record](#433-release-verification--2026-12-31).

For rollback use [4.3.2](https://github.com/DEFY-AN94/codex94/releases/tag/v4.3.2).
The quota cache and connection formats are unchanged.

<a id="432-candidate--unreleased"></a>

## 4.3.2 candidate scope

[PR #82](https://github.com/DEFY-AN94/codex94/pull/82) started from
`4924ad116700fd5b1f3c92bb9f1af942a108082c`. Head
`ffbd2a4c8d38ffe083342787cd9d19dcd1650782`, test merge
`3671d23f3e583f0b5ad9ea1ab17212e4adbae733` and squash commit
`7edf83c3ad327823509d7bcb5e30a3bb0f94049c` share tree
`e25ade65262aba6407d70947a00cbeb30f31ca33`. The maintainer approved
Ready before hands-on testing and subsequently authorized the merge.
See the [change list](../CHANGELOG.md#432---2026-12-29) and
[scope of local acceptance](4.3.2-ACCEPTANCE.md).

The [candidate CI](https://github.com/DEFY-AN94/codex94/actions/runs/52117769517)
passed the release gate and all five synthetic UI checks. The hosted suite
ran 780 tests, with one existing key-window skip and zero failures.
[CodeQL](https://github.com/DEFY-AN94/codex94/actions/runs/52117766597) passed
for Actions, Python and Swift. The installed candidate from artifact
`17980076315` matched its mounted App file for file. Its executable SHA-256 was
`017a5029a3aebb508d260dcf9ffafa806be7440ccadf370c55ff7a812e15bcc9`.
The live Codex weekly trend passed the scoped local check. The installed
preview with mismatched languages, live popover forecast and a fresh Claude
forecast remain outside that check. The previous connection was preserved.

The maintainer authorized an annotated tag and public Latest release of
`4.3.2 (36)`, with the date set to 2026-12-29 (Australia/Melbourne).
The date change affected documentation only. The maintainer accepted
retaining the installed App conditional on file-for-file equality with the
verified final package and valid build provenance. Those checks passed.
First-launch Gatekeeper behavior remains unverified. See the
[release verification](#432-release-verification--2026-12-29).

If a regression appears, quit every copy and return to a verified 4.3.1
at the same path. No settings or cache migration is required. Validate
the saved connection path before changing installation locations. A new
App source, resource or build change requires fresh candidate acceptance.

<a id="431-candidate-scope--unreleased"></a>

## 4.3.1 candidate acceptance and release scope — 2026-11-18

Development candidate `4.3.1 (35)` starts from main
`3c0df72d22bdad68c7879ed21eeb55bff30bf6b1`, after the published 4.3.0 source
`fd991dff95a9595e96d0d2d615847b4fd4f40487`. Its scope is five hardening changes
and one defect fix, and nothing else. The hardening changes are an upper bound
on control-sequence parameters in the Claude CLI screen replay; a
stable-install requirement for new statusline connections; writing the Claude
Code settings file without escaped slashes; validation of Codex app-server
numbers; and reading the Codex quota cache through the shared bounded
local-file reader. The defect fix, found during candidate acceptance, is for
the statusline install preview, which could open as an empty sheet that could
not be closed. All six are listed in
[CHANGELOG.md](../CHANGELOG.md#431---2026-11-18).

On 2026-11-15 (Australia/Melbourne) the maintainer decided to keep the five
hardening changes out of 4.3.0 and to carry them as 4.3.1, and later that day
explicitly authorized gate 1 in section 1: committing and pushing the
development branch and creating a Draft PR. This authorization does not extend
to marking the PR Ready, merge, tag, Draft Release assets,
installation/replacement of the maintainer's App, or public publication; gates
2 to 7 had not been requested or granted for 4.3.1 at that point. Later
authorizations are recorded after the evidence list below. After the first
CI run the maintainer instructed that a further UI capture be added and this
record be updated. On 2026-11-16, after candidate acceptance failed on the preview defect
described below, the maintainer instructed that its fix be carried in 4.3.1.
The commits that do these things go to the same Draft PR under gate 1; neither
instruction authorizes a later gate. On 2026-11-17 the maintainer instructed
that the acceptance of the third candidate be recorded as passed, as
described below, and that the language defect found in it be tracked as
[issue #79](https://github.com/DEFY-AN94/codex94/issues/79) instead of being
fixed in 4.3.1. That is not gate 2: marking the PR Ready was not requested.

Evidence so far, in the order it was obtained:

- **Local gate on the source commit.** `script/release_check.sh` passed with
  Xcode 27.2 (27B52) on commit `70a878ac45e965d2d6913b3ceaddc2958c2e5061`,
  which carried every App source, resource and project change of the
  candidate at that time, with a clean working tree. Its hosted unit suite
  executed 739 tests with 1 existing skip and 0 failures, and it verified the
  Universal App
  and an unsigned DMG for `4.3.1 (35)` (SHA-256
  `f6e60a9d30afa044856f7b2109f581781ce0af363b9d21f3cba674de0fe00295`; a local
  artifact, not a release asset).
- **First CI run.** [CI run 43701836254](https://github.com/DEFY-AN94/codex94/actions/runs/43701836254)
  tested merge `bb9b661a69315f88ab963593fdf1147a2fa078bd` of PR head
  `615d89e74bd3375bd4a72f851c97fc76a28b572e` (shared tree
  `598b6c95213f5bb67a44f7a5cd81622539374d11`) with Xcode 16.4. Its release
  gate executed 739 tests with the same skip and 0 failures, and all five
  synthetic UI smokes passed on their first attempt.
  [CodeQL run 43701833517](https://github.com/DEFY-AN94/codex94/actions/runs/43701833517)
  passed Actions, Python and Swift analysis. Main-only DMG attestation was
  skipped on the PR, which is not a successful attestation.
- **First PR candidate.** The two-file artifact of that run holds a DMG with
  SHA-256 `ff13db61c181bcffff47ec7bde4f9638b69447918672a97cab80cc0d4fbd1c09`
  and a checksum file that matches it; the App executable inside that DMG has
  SHA-256 `09c132501f626165f841e8993bde490da6316e83b270d5a0e8545315db0db1c2`.
  `script/package_dmg.sh verify` passed on the downloaded files. A later head
  supersedes this candidate.
- **Synthetic UI review of that run.** An AI assistant read all 53 PNGs and
  45 JSON reports in two independent passes per scenario; the maintainer has
  not reviewed them. It found no privacy problem and no layout regression
  attributable to 4.3.1, and noted one cosmetic truncation in a Recovery
  popover that predates this candidate. All 43 reports that carry a source
  revision name the tested merge. No image showed the new Services state in
  full: the disabled preview and its requirement appeared only as fragments
  behind a popover in two Providers images, and never in Simplified Chinese.
- **Test-only follow-up.** Commit `9897b746ea3134a7664d5b09e97d3f903242022e`
  changes only `Codex94UITests/Codex94UITests.swift`. The Providers smoke now
  requires the preview button to be disabled and the requirement to carry the
  exact English and Simplified Chinese text, writes a cropped image of both in
  each language, and requires a click on the disabled button to open nothing.
  It changes no App source, resource, script or project setting.
  `script/release_check.sh` passed again on that commit with a clean working
  tree (739 tests, 1 existing skip, 0 failures; local DMG SHA-256
  `68d0675844ca40e8305c5047a673584392f8cf8b0c8b122364acb1783f78c305`). That
  script does not build or run the UI test target, which was only compiled
  locally.
- **Second CI run.** [CI run 43716225216](https://github.com/DEFY-AN94/codex94/actions/runs/43716225216)
  tested merge `d0d0b5c52ab6f56c4cfc4d28c8bb9df10d6f5852` of PR head
  `008695abf1e90cfc748fcc980426d42b2392da3c` (shared tree
  `1800fddbcc991f24e7bdd19d1f6d3b5907591d91`) with Xcode 16.4. Its release
  gate executed 739 tests with the same skip and 0 failures, and all five
  synthetic UI smokes passed on their first attempt, including the new
  Providers assertions.
  [CodeQL run 43716224407](https://github.com/DEFY-AN94/codex94/actions/runs/43716224407)
  passed Actions, Python and Swift analysis. Main-only DMG attestation was
  skipped again.
- **Second PR candidate.** The two-file artifact of that run holds a DMG with
  SHA-256 `c11581e454d2926f26eb4245d5c2eabd5b49de3bb1d95e51130c17d72665d11a`
  and a checksum file that matches it. The App executable inside it has the
  same SHA-256 as in the first candidate,
  `09c132501f626165f841e8993bde490da6316e83b270d5a0e8545315db0db1c2`, because
  the commits between the two changed no App input.
  `script/package_dmg.sh verify` passed on the downloaded files. The fix
  below supersedes this candidate.
- **Synthetic UI review of the second run.** An AI assistant read all 55 PNGs
  (49 distinct) and 45 JSON reports in two independent passes per scenario;
  the maintainer has not reviewed them. It found no privacy problem and no
  layout regression attributable to 4.3.1. The two new Providers images show
  the disabled preview and the complete requirement in English and Simplified
  Chinese, equal to the string catalog.
- **Candidate acceptance, not passed.** On 2026-11-16 the maintainer exercised
  the second candidate on macOS 27.2 (26B123), Apple silicon, dark appearance.
  The maintainer operated the App and supplied screenshots. An AI assistant
  ran the commands, watched the files read-only, compared them and restored
  them. The installed 4.3.0 (34) was quit first and was never replaced.
  - Identity: the DMG and executable hashes matched the candidate, and
    `codesign --verify --deep --strict` passed on an ad-hoc signature with
    Hardened Runtime and no entitlements, for arm64 and x86_64. The DMG
    carried no quarantine attribute, so nothing here is a Gatekeeper check.
  - From a read-only mount of the DMG, About showed 4.3.1 (35), and the
    Launch at Login switch was dimmed and could not be changed, still showing
    on, with its requirement. The existing connection, created
    by an earlier version and without an installation ID, was shown as
    installed, with the preview disabled and removal offered. The Claude Code
    settings file and the installation manifest did not change until the
    maintainer removed the connection.
  - Removal from that location succeeded. The settings file lost its
    statusline entry, held no escaped slash and kept its other keys, and the
    manifest was removed. The disabled preview and the complete requirement
    then appeared in Simplified Chinese and in English.
  - From a temporary copy at `~/Applications/Codex94.app`, made with the
    maintainer's explicit approval and moved to the Trash afterwards, the
    preview button was enabled and the requirement was gone. The first press
    presented an empty sheet with no control. It could not be closed, a quit
    request was refused while it was up, and the process had to be terminated.
    Nothing was written. This copy was not the gate 6 installation.
  - The installed 4.3.0 (34) showed the same empty sheet in the same state,
    so the defect is not new in 4.3.1.
  - Not executed: cancelling, installing and removing from a stable location,
    so the settings bytes of a real installation were not observed in that
    round; a real CLI read; any Gatekeeper flow.
  - The settings file and the manifest were copied back from a backup taken
    before the removal, and are byte-identical to their state before
    acceptance.
  - One cosmetic observation predates this candidate: with no connection
    installed, source health shows "not installed" together with "Connection
    activity diagnostics are unavailable for this installation".
- **Cause and fix.** The sheet's content was read from view state inside a
  `sheet(isPresented:)` closure, and the view body never read that state. A
  press that no other view update followed presented the sheet while the
  state still looked empty. The pattern dates from 4.0.0. Until 4.1.7 every
  preview press also made the store publish, which refreshed the view; commit
  `7adf5a079481e94e5bc4c1c9e5aa096d00c19ef9` (4.1.8, first tagged in
  `v4.2.0`) made that publish conditional. Versions other than 4.3.0 and this
  candidate were not retested. Commit
  `a9af9303e36f0a7fec322cd39b34f37d74c1f6ee` presents the sheet from the
  preview value itself and adds a hosted test that drives the real setup view
  in a real window with synthesized mouse and key events. The test fails on
  the previous sources, where the sheet is 100 points wide and Escape cannot
  close it, and passes with the fix. `script/release_check.sh` passed on
  that commit with Xcode 27.2 (27B52) and a clean working tree: 740 tests, 1
  existing skip, 0 failures; local DMG SHA-256
  `ceac1186378b9aa17773f9d64aa1f598adfc77647b2688034d35b929cf21209d` (a local
  artifact, not a release asset). That commit changes App source, so it
  invalidated the second candidate and everything observed on it.
- **Third CI run.** [CI run 43867728225](https://github.com/DEFY-AN94/codex94/actions/runs/43867728225)
  tested merge `528c553e78c8900699ae6752ae5e9eee75320e6c` of PR head
  `941260b01ce27e1e391054399d3e594d90787e0e`, which is the fix commit plus one
  documentation-only commit (shared tree
  `eca529a79095c23fb748e2efd6b4f552a2fc931b`), with Xcode 16.4. Its release
  gate executed 740 tests with the same skip and 0 failures, among them the
  new preview sheet test, and all five synthetic UI smokes passed on their
  first attempt.
  [CodeQL run 43867725050](https://github.com/DEFY-AN94/codex94/actions/runs/43867725050)
  passed Actions, Python and Swift analysis. Main-only DMG attestation was
  skipped again.
- **Third PR candidate.** The two-file artifact of that run holds a DMG with
  SHA-256 `0ae1b4d5ce4af38bbc5801ac239293073ca105e9cb6a4e2aa072eb439d28555b`
  and a checksum file that matches it. The App executable inside it has
  SHA-256 `b49e4f12c620b1541b41b21ad0f7428ba7edcd1620032745ce0d2448b441db1f`,
  new because the fix changes App source. `script/package_dmg.sh verify`
  passed on the downloaded files.
- **Synthetic UI review of the third run.** An AI assistant read all 55 PNGs
  (49 distinct) and 45 JSON reports in two independent passes per scenario;
  the maintainer has not reviewed them. It found no privacy problem and no
  blocking layout problem, only cosmetic observations, none of them in the
  statusline setup section, the one view this candidate changes. All 43
  reports that carry a source revision name the tested merge. No image shows
  the preview sheet, because no scenario opens it.
- **Candidate acceptance, passed.** On 2026-11-17 the maintainer exercised
  the third candidate on macOS 27.2 (26B123), Apple silicon, dark appearance,
  with Simplified Chinese chosen in the App and English first among the
  system languages. As the day before, the maintainer operated the App and
  supplied screenshots, and an AI assistant ran the commands, watched the
  files read-only, compared them and restored them. The installed 4.3.0 (34)
  was quit first and was never replaced. At the maintainer's instruction this
  round is recorded as passed. The AI assistant wrote this record; the known
  issue and the items not executed are listed in it.
  - Identity: the DMG and executable hashes matched the candidate, and
    `codesign --verify --deep --strict` passed on an ad-hoc signature with
    Hardened Runtime and no entitlements, for arm64 and x86_64. The DMG
    carried no quarantine attribute, so nothing here is a Gatekeeper check.
  - From a read-only mount of the DMG, About showed 4.3.1 (35), and the
    Launch at Login switch was dimmed, with its requirement. The settings
    file and the manifest of the existing connection, which has no
    installation ID, did not change until the maintainer removed it. No
    screenshot was taken of the Services page before that removal.
  - Removal from that location succeeded. The settings file lost its
    statusline entry, held no escaped slash and kept its other keys, and the
    manifest was removed. Services then showed the disabled preview and the
    complete requirement in Simplified Chinese.
  - From a temporary copy at `~/Applications/Codex94.app`, made with the
    maintainer's explicit approval and moved to the Trash afterwards, the
    preview button was enabled and the requirement was gone. A press on it
    presented the filled sheet: the settings file, the connection command,
    Cancel and Install. The process started for this stage ran without a
    restart until the end of the round, so no press presented the empty
    sheet, which could be left only by terminating the process. Nothing was
    written before Install, and the connection installed afterwards carries
    a different installation ID from the preview in the screenshot, so that
    preview was discarded. This copy was not the gate 6 installation.
  - A later press followed by Install wrote the settings file and the
    manifest. The settings file held no escaped slash, its bytes equaled a
    re-encoding of its content with sorted keys and plain slashes, its other
    keys were unchanged and its mode was 0600, as before. The command named
    the copy and the bridge argument, and the manifest carried the
    installation ID of that command. Services then showed the connection as
    installed.
  - Known issue: the sheet appeared in English, the first system language,
    while the page behind it was in Simplified Chinese. The Simplified
    Chinese strings exist, so this is not a missing translation. The
    suspected cause, not yet confirmed by a test, is that the sheet's
    content does not receive the language that the windows set on their root
    views; no other language combination was tried. Whether 4.3.0 or an
    earlier version behaves the same was not observed; the sheet's content
    view is unchanged since 4.0.0. The maintainer decided to track this as
    [issue #79](https://github.com/DEFY-AN94/codex94/issues/79) and not to
    fix it in 4.3.1.
  - Not executed: removing a connection from a stable location; the English
    App language, which this round covers only through the CI images of the
    disabled preview; a real CLI read; any Gatekeeper flow.
  - The settings file and the manifest were copied back from a backup taken
    before the removal, and are byte-identical to their state before
    acceptance. The record file that the installer wrote for this round's
    connection was moved to the Trash.
- **Fourth CI run.** Commit `6f7f6135fbbe95247b063ca4d0ad0159404aab54`
  recorded the third run and the acceptance and changed documentation only.
  [CI run 43923606098](https://github.com/DEFY-AN94/codex94/actions/runs/43923606098)
  tested its merge `35d869cb9c7527d126dceea52155875711a785e9` (shared tree
  `164fb99c5cbf5e7685d8ba90da60d812a1861e76`) with Xcode 16.4. The release
  gate executed 740 tests with the same skip and 0 failures, and the
  Providers, Token usage and Floating smokes passed, all in attempt 1. The
  Display and Recovery smokes did not start in that attempt: GitHub canceled
  both because no hosted macOS runner picked them up, and the attempt ended
  as failed without either job executing a step. Both passed in attempt 2, a
  re-run of only those two jobs.
  [CodeQL run 43923598099](https://github.com/DEFY-AN94/codex94/actions/runs/43923598099)
  passed Actions, Python and Swift analysis. Main-only DMG attestation was
  skipped again.
- **Fourth PR candidate.** The two-file artifact of that run holds a DMG with
  SHA-256 `ddd0a1174f0f4dbbf29ed1b3fc20ec6fbd1634d2c78ea4896b7c233d981b6026`
  and a checksum file that matches it, and `script/package_dmg.sh verify`
  passed on the downloaded files. All eight files of its App have the same
  SHA-256 as in the accepted third candidate, the executable included; only
  the outer disk image differs.
- **Synthetic UI review of the fourth run.** An AI assistant read all 55 PNGs
  (49 distinct) and 45 JSON reports in two independent passes per scenario;
  the maintainer has not reviewed them. It found no privacy problem and no
  blocking layout problem, only cosmetic observations. All 43 reports that
  carry a source revision name the tested merge. This review was finished
  before PR #78 was marked Ready.

The acceptance covers the App of run 43867728225, whose executable has the
SHA-256 given above, and the fourth candidate holds that same App. Results
recorded for other versions do not validate 4.3.1.

The paragraphs above record the authorization as it stood while PR #78 was a
Draft. On 2026-11-17 (Australia/Melbourne), after the fourth run was green
and its candidate had been compared, the maintainer authorized gate 2, and
[PR #78](https://github.com/DEFY-AN94/codex94/pull/78) was marked Ready. The
maintainer then authorized gates 3 to 7 in one explicit instruction. PR #78
was squash-merged as `8e1ffefb9cef10f335f8968ee6709da7b18e92a6`; its tree
`164fb99c5cbf5e7685d8ba90da60d812a1861e76` equals the tested PR tree.

The maintainer confirmed a planned release date of 2026-11-18
(Australia/Melbourne). The dated revision changed documentation only: App
sources, resources, project settings, tests, scripts and CI were unchanged,
so the candidate App acceptance still applied. The revised commit needed its
own PR checks, final-main CI, two-file DMG artifact and attestation, and the
Melbourne date was to be verified again before tagging.

The date change was a prerequisite of gate 4 and went through its own Draft
PR, [PR #80](https://github.com/DEFY-AN94/codex94/pull/80). The maintainer's
instruction named gates 3 to 7 and said to continue, and the maintainer chose
the date when asked about that PR; no separate instruction named gates 1 and
2 for it.

Gates 4 to 7 were authorized by that instruction, given on 2026-11-17 before
the final-main evidence existed. The agent carried them out on 2026-11-18
(Australia/Melbourne), after the dated revision had been merged and its
final-main evidence was complete. Gate 6 was an agent-run installation and
launch check: nobody viewed the interface, the maintainer did not inspect the
installed App before publication, and first-launch Gatekeeper acceptance was
not established. Version 4.3.1 was published that day; public stable
downloads now identify it. Final source and distribution evidence is recorded
[below](#431-release-verification--2026-11-18). The v4.3.0 tag and its public
assets are unchanged. After publication the maintainer asked for the
documentation follow-up that records it; that request did not name marking
its PR Ready or merging it.

Three notes for whoever exercises this candidate again:

1. Installing a new statusline connection can be exercised only from a stable
   install, `/Applications/Codex94.app` or `~/Applications/Codex94.app`, not
   from a mounted disk image.
2. The Providers UI scenario runs the App outside Applications, where the
   install preview button is disabled. It asserts that state and never opens
   the preview, so no UI scenario shows the enabled preview or the preview
   sheet. The hosted test named above covers the sheet inside the test host
   with synthesized events, which is not an observation of the candidate App.
   Opening the preview, cancelling it and installing from a stable install
   still need a person. Do not rely on UI results recorded for earlier
   versions.
3. Both acceptances above removed the maintainer's real connection after a
   backup of the settings file and the manifest, and copied both back
   afterwards. The maintainer approved that for this Mac; it is not the
   default procedure. The manifest location is fixed, so an isolated setup
   needs a separate macOS account.

<a id="430-candidate-scope-and-authorization--unreleased"></a>

## 4.3.0 candidate acceptance and release scope — 2026-11-15

Candidate `4.3.0 (34)` starts from main
`70f9d413438d0f7a19141b19f34dddfda3164532`, after the published 4.2.0 source
`c13f886151b5932518352a3b92caafb71dbbf44f`. Its scope is A/C/D/E: repair
application Settings/Command-comma routing (#73), record bounded local bridge
activity, separate Claude report eligibility from retained display, and admit
automatic CLI reads only when needed under shared timing/cooldown rules.
The separate HTTP/OAuth research is not a production feature or release gate.

For this candidate the maintainer explicitly authorized development, committing
and pushing the branch, creating the PR, completing all cloud-capable validation,
and marking the PR **Ready after all required cloud checks are green**. The
maintainer explicitly reserved local acceptance for themselves and instructed
**do not merge**. This changes gate 2's order for this candidate only: local
candidate acceptance remains pending after Ready and is not represented as a
pass. This authorization does not extend to merge, tag, Draft Release assets,
installation/replacement of the maintainer's App, or public publication.

The PR must identify its exact head SHA and tested merge SHA/tree, link the
current release-gate/UI/CodeQL runs and reviewed synthetic artifacts, and keep
local acceptance visible. A green workflow badge alone is not screenshot review
or real-account compatibility evidence. Main-only release provenance may be
inapplicable on a PR; record an intentional skip rather than claiming it passed.
Do not change or relax a required assertion to obtain a green result.

Cloud results are recorded as they are actually obtained in the PR and the
[4.3.0 acceptance checklist](4.3.0-ACCEPTANCE.md). At the start of implementation,
App build, hosted tests, all five UI scenarios, screenshot review and CodeQL are
pending for this new candidate. Previous 4.2.0 results do not validate 4.3.0.
Local original-App keyboard, real-provider behavior, bridge coexistence and
maintainer installation acceptance remain separate and pending.

The paragraphs above record the authorization as it stood while PR #75 was open.
Maintainer-local acceptance was reported complete on 2026-11-14
(Australia/Melbourne) with documented limits. Every executed scenario passed;
the partial and unexecuted items are listed in the
[4.3.0 acceptance checklist](4.3.0-ACCEPTANCE.md) and in
[PR #75's local acceptance record](https://github.com/DEFY-AN94/codex94/pull/75#issuecomment-6877150745),
and are not represented as passes. The maintainer then separately authorized
gate 3. PR #75 was squash-merged as
`ccdbeb2bd0634736a40405cb408e387a313aedba`; its tree
`47a66c5ee4b33fa6fd649fade41986cc821d57e7` equals the tested PR tree.

The maintainer confirmed a planned release date of 2026-11-15
(Australia/Melbourne). The dated revision changes documentation only: App
sources, resources, project settings, tests, scripts and CI are unchanged, so
the candidate App acceptance still applies. The revised commit still needs its
own PR checks, final-main CI, two-file DMG artifact and attestation. Verify the
actual Melbourne date before tagging and correct it through the same gates if it
changes.

The date change did not authorize gates 4–7. On 2026-11-15 the maintainer
authorized gates 4–7 in one explicit instruction after reviewing the final-main
evidence. Version 4.3.0 was published that day, and public stable downloads
identified it until 4.3.1 was published. Final source and distribution
evidence is recorded
[below](#430-release-verification--2026-11-15). The v4.2.0 tag and its public
assets are unchanged.

<a id="unreleased-candidate-420-33"></a>

## 4.2.0 candidate acceptance and release scope — 2026-11-14

The initial development baseline was PR #71 head
`0c2343981c9b5858e575048d213f51f6230fd1e4`. After #71 was squash-merged,
[4.2.0 PR #72](https://github.com/DEFY-AN94/codex94/pull/72) was synchronized
on 2026-11-13 with main commit `7adf5a079481e94e5bc4c1c9e5aa096d00c19ef9`.
Only the four 4.2.0 commits after that original baseline were replayed, avoiding
duplicate 4.1.8 history. The App, tests and build inputs are preserved; document
conflicts retain main's 4.1.8 date, acceptance record and known Issue #73.
The synchronized candidate was revalidated as recorded below. PR #72 targeted
`main` so the default-branch security checks applied. Version 4.2.0 was
published on 2026-11-14 (Australia/Melbourne); public stable downloads
identified it until 4.3.0 was published. Final source and distribution evidence is recorded [below](#420-release-verification--2026-11-14).

Scope: Claude source-health presentation and recovery guidance, an explicit
passive-only local reread, per-read completed diagnostics in the existing
redacted Diagnostics flow, and synthetic compatibility/lifecycle regressions.
The 4.1.8 configuration, notification and cancellation fixes are included in
4.2.0. Version 4.1.8 was merged but never published separately; its original
preparation date and local acceptance are retained in the historical section below.

For the initial 2026-11-13 synchronization, the maintainer authorized updating the PR,
rerunning CI and then replacing the local App with the verified candidate for
acceptance after applicable checks passed; that stage excluded merge and
publication. The earlier implementation authorization also permitted Ready
after green checks, followed by local acceptance, overriding gate 2's default
order for this candidate. Neither earlier authorization itself allowed publication.

The accepted candidate is bound to PR head
`bb3945236e53b603f04f965d34e37e39e0fb4482`, tested merge
`22bf6a9651fa08033a654537cca8c89ab3df0945`, and their shared tree
`491dc7448984c4626e966cd6503f8d6593298402`. The 178 App, resource, project,
test, build-script and CI inputs match the original 4.2.0 head byte for byte.
The local Xcode 27.2 (27B52) release gate and
[PR CI run 43393170679](https://github.com/DEFY-AN94/codex94/actions/runs/43393170679)
each executed 675 XCTest cases with 0 failures and 1 existing hosted-key-window
skip. The skip is not counted as a pass. The validation also passed 61 Python
tests, 13 synthetic CLI fixtures, full-history static security and resource/
localization checks, and Universal App/DMG verification. All five synthetic
UI smokes passed; all 53 original PNGs were newly reviewed, with 45 JSON reports
and their source/hash bindings checked.
[CodeQL run 43393165476](https://github.com/DEFY-AN94/codex94/actions/runs/43393165476)
passed Actions, Python and Swift analysis. Main-only DMG attestation was
intentionally skipped on the PR, not treated as a successful attestation.

The accepted, pre-release CI candidate was 4.2.0 (33), executable SHA-256
`b4ce84b050756357cbe99443107ec0d1e180cdfdd95fe0c4b4014f4ca7842d18`, from
the PR candidate DMG with SHA-256
`69c110334849dc1405fca8f5fc0ed182e730f6b8c5464f4bf58adb24e2b880dc`.
The preceding 4.1.8 App was retained as a recoverable backup. On 2026-11-13,
the maintainer explicitly confirmed this installed candidate's local acceptance
as passed. This is overall candidate acceptance; it does not relabel individual
unperformed checks as verified. Automatic Claude CLI remained off and the agent
performed no real Claude usage read during this 4.2.0 acceptance. Quarantine was
absent before and after launch and was not modified, so first-launch
Gatekeeper/Open Anyway acceptance is not established.

Recovery CI remains click-functional: keyboard activation, AX Press and localized
tooltip acceptance remain pending. Its read-only focus diagnostic is an
instrumented AUT, not production-App keyboard evidence. Other synthetic UI
checks do not establish real-provider login, whole-CLI-version compatibility,
Spaces/fullscreen, every keyboard path or actual clipboard/save acceptance.
Earlier 4.1.8 observations below retain their original candidate scope.
[Issue #73](https://github.com/DEFY-AN94/codex94/issues/73), the existing
Command-comma empty-Settings route, remains unfixed in 4.2.0.

After accepting the candidate, the maintainer explicitly authorized merging
PR #72 and the full 4.2.0 release: the verified annotated tag, final CI DMG and
checksum assets, and public stable GitHub Release with release notes. This later
authorization supersedes the development/synchronization-only handoff limits
recorded above and in the implementation plan. It is not evidence that those
release actions or their verification have already completed.

During release preparation, the dated-revision Usage UI job could not acquire
a hosted runner and never started testing. Display completed all assertions
successfully, but the full job exceeded its 20-minute limit.
Display now has the same bounded 25-minute CI job budget as Providers. Test
assertions, App sources/resources/project settings, build scripts and the CLI's
own deadlines are unchanged. The cancelled jobs are not counted as passes;
the revised PR and final-main check outcomes are recorded separately below.
Runner delays moved the planned publication to 2026-11-14.
App sources, project settings, tests and build scripts were preserved.
The CI workflow changed only the Display job budget; the earlier 178-input
identity comparison applies to the accepted candidate before that change.
The final PR revision, frozen main commit, CI/CodeQL, main-only attestation,
distribution acceptance and public-asset verification are recorded separately
below. The accepted PR candidate and its hashes are not substitutes for the
final release artifacts. The inherited statusline downgrade rule below
continues to apply; 4.1.8 was never a separate published release.

## Unpublished 4.1.8 (32) preparation — 2026-11-08

This section preserves the original preparation date and acceptance record.
PR #71 was merged, but 4.1.8 was never published separately; its changes are
included in 4.2.0.

Baseline main was `08dee47aa935856234aa3a80c06908e298d88cf7`. This candidate
addressed Claude configuration/installation consistency and notification
continuity, Codex discovery cancellation, development Xcode selection, and Token
statistics retry presentation. The implementation and regression scope is
recorded in the dated changelog; earlier release test counts do not
validate this candidate.

Record the PR head and tested merge SHA/tree, script and hosted tests, all five
external UI smokes, actual screenshot review and CodeQL results in its Draft PR.
The implementation head is `0c2343981c9b5858e575048d213f51f6230fd1e4`, tree
`cb6c772c779683f0288d18350c05a424eff387ef`. The maintainer completed local
candidate acceptance on 2026-11-07 using macOS 27.2 and Xcode 27.2 (27B52).
The installed 4.1.8 (32) executable SHA-256 is
`c3c5fe3c91200bf88d8d49f2aa58c692758cbbba5b430b1816ad0662201f7cc0`.
The local release gate passed: 629 tests, 1 existing hosted-focus skip,
0 failures, script/security checks, Universal App and DMG verification.
GitHub-hosted UI smokes launch isolated synthetic Apps and do not establish
maintainer acceptance of the installed production App or real CLI compatibility.

Native acceptance covered Dashboard/Services, custom chart dates, chart styles,
actual CSV/PNG saves, and Copy Image opened in Preview as a 1920 x 1400 PNG.
Floating expand/collapse, pin/unpin, Dashboard routing, Tab/Shift-Tab focus and
Space activation passed. Keyboard navigation was temporarily enabled with
permission and restored off. Physical dragging, ordinary Spaces and fullscreen
visibility/operation were confirmed by the maintainer; they are not whole-display
automated captures. A single authorized post-login Claude CLI 2.1.319 read
completed successfully in 3492 ms. No real bridge reinstall or real notification
delivery was performed; those boundaries were tested with synthetic fixtures.

The existing Command-comma empty-Settings route is tracked separately in
[#73](https://github.com/DEFY-AN94/codex94/issues/73). Its Settings scene is
unchanged from 4.1.7, and normal Dashboard buttons work. The maintainer requested
tracking it separately while proceeding with the candidate. Neither that
candidate nor 4.2.0 fixes it or establishes exhaustive keyboard/focus-stealing acceptance.

The original PR checks passed on merge `624c5506b2efbbc2d055e7361b39bb76449f39f8`
with the same implementation tree. Their seven-day artifacts have expired.
This documentation-only date/acceptance change preserves all App inputs and
candidate acceptance, but requires fresh PR checks and final-main artifacts.
Use the final-main CI bytes and attestation for publication, not the local build.

Configuration migration must cover default/custom directories, old manifests,
old commands invoked after reinstall, cache-write/reinstall interleavings and
per-installation duplicate-report timestamps. Verify original statusline stdout
and cancellation as well as new report isolation. Cancellation checks use
controlled queued and running fake probes; notifications use injected services.
Rollback: remove a newly installed statusline connection with this candidate
before replacing it with 4.1.7 or earlier; those bridge entrypoints do not
understand the new wrapper argument. Preserve user settings and backups.

The originally requested release date was 2026-11-08 (Australia/Melbourne),
but no separate 4.1.8 publication followed. Its changes are carried into the
4.2.0 release preparation above; this historical acceptance is not final 4.2.0
distribution evidence.

## 2. Local candidate and shared metadata

The **4.1.7 (31)** release was published on **2026-10-18**
(Australia/Melbourne). It fixes CLI screen evaluation being indefinitely
postponed by continuous redraws and adds one payload-free final diagnostic per
read. Fixed phase/result/issue enums, `usage_sent`, `terminal_received` and
integer elapsed milliseconds exclude terminal text, paths, identity and quota
values. Keep the default 20-second session deadline, 1 MiB output cap,
one-second stable-report guard and rejection of refreshing cached panels.
Incomplete UTF-8/control sequences and open synchronized redraws must neither
authorize input nor reuse old report candidates. Actions retain a 200 ms
semantic stability guard and the existing trust/single-command limits.

Local synthetic validation: the old implementation failed both valid continuous
redraw regressions; unknown startup and refreshing-panel protections passed.
The corrected reader passed 44 focused backend tests and the full local gate
on Xcode 27.1: 607 tests, 1 existing hosted-focus skip, 0 failures, plus script,
security, Universal App and DMG checks. The installed candidate executable
SHA-256 is
`4106daf189f26ed9ad50281d6b8ee321f5a958505f8af33e0f3f2732c170ed4b`.
The maintainer confirmed the manual retry works and requested Issue #68,
a PR, green checks, merge and full tag/Release publication. No extra real CLI
read was run by the agent. PR checks, final-main attestation, exact CI assets
and final distribution verification are separate evidence recorded in the
final 4.1.7 release record below. Stable links were updated to 4.1.7 after that publication.

The **4.1.6 (30)** release was published on **2026-10-18**
(Australia/Melbourne), following **4.1.5 (29)**. The
[release verification record](#416-release-verification--2026-10-18) below
identifies the frozen source, checks, artifacts and acceptance limits.
The new Boolean preference is
`claude.popoverShowsFable.v1`, default off; it adds only the reported Fable row
to the popover's shared five-hour/Weekly rows. Dashboard retains every reported
model limit, and native menu-bar quota selection remains independent.

The following checklist defines the 4.1.6 validation scope. Actual outcomes and
limits are recorded below against the revision and artifacts checked:

- Verify fresh and existing preference stores default to off, on/off choices
  survive restart, and unrelated provider/menu-bar preferences remain intact.
- Use synthetic current, cached and historical reports to verify the default
  shared-only rows, Fable opt-in, missing Fable, other model names, absent shared
  windows, zero/100/fractional percentages and long labels. Keep Dashboard's
  complete model list, original report time and current-quota-unknown notice.
- Verify the toggle in Claude-only and combined provider popovers, with English
  and Simplified Chinese and both themes. Exercise repeated growth/shrinkage in
  the same open popover, scrolling, and the command area with no blank tail.
- Verify toggling causes no provider read, CLI launch or quota-cache write and
  does not change native Auto/manual selection, notification inputs or refresh
  scheduling. Extend the existing synthetic Providers smoke; never seed real
  app/Claude data or bypass its fresh-hosted-runner restrictions.
- Record focused tests, the full local release gate, actual visual review, PR
  CI/all five UI smokes/Actions-Python-Swift CodeQL, and final-main
  CI/attestation separately. Earlier release test counts do not validate this
  release.
- Verify the frozen annotated tag and final-main CI DMG/checksum, both public
  API digests and downloads, package version/build, source archives and public
  Latest/non-prerelease status. After publication, audit English/Chinese
  READMEs, privacy preference inventory, supported-version references, templates
  and release records without moving the tag or replacing published assets.

Package verification does not establish native interaction, installation or
manual Gatekeeper acceptance. Record those checks as unperformed when they
are outside the authorized release work; do not install/replace the user's App
or operate System Settings as a side effect of these candidate checks.

The **4.1.5 (29)** release was published on **2026-10-18**
(Australia/Melbourne). It includes Dashboard history meters, Codex session
preparation and Git-history scan guards, model-limit meters and the shrinking
provider viewport fix described in `CHANGELOG.md`. Its synthetic checks cover
English/Chinese, light/dark, fresh/cached/history and model quota extremes,
including content growth and shrinkage in the same popover and disappearing
five-hour rows. Candidate App acceptance, PR CI/UI/CodeQL, final-main
CI/attestation, exact two-file assets and final installation acceptance remain
separate evidence; the release record below identifies what was verified.

The preceding menu and single-read release was **`4.1.4 (28)`**, published on
**2026-10-07** (Australia/Melbourne) from PR #55. Its verified package and
installation record appears below. The `4.0.2 (23)` candidate
was merged through PR #43 and carried into 4.1.0 without a separate release.
Never move or reuse existing tags, including the retained `v4.0.0` candidate.

The **4.1.4 (28)** release checks verify current/history/unknown native inputs, historical
weekly-first Auto and manual zero/missing choices, time-only tooltip updates,
Dashboard-only quota pickers, the separate report-age line and Claude-only
five-hour countdown suppression. Verify one-time menu clicks against a fake
CLI, and slow shutdown/fetch completion in both orders with no overlapping
clients or automatic one-shot retry. All routine tests use synthetic data.
The maintainer authorized at most two real CLI acceptance attempts for this
update, with failed starts/timeouts included; prefer one and stop after success.
Keep automatic CLI off, record attempts before launch, and never retry in a loop.
A production-client harness is separate evidence from the Store/UI fake tests;
report its process-cleanup and quota-consumption limitations accurately. OAuth
remains paused. The final source, package and installation evidence is recorded below.

The **4.1.3 (27)** release checks validate shared meter geometry for current Codex/Claude
and historical Claude rows in both languages/themes, including 0/100, fractional
percentages and long names. History must keep its original time and remain
separate from current snapshots, Auto, notifications and native rings. Reuse
existing synthetic rendering and Providers scenarios; do not invoke real
`/usage` or write test data into the user's cache. Record the local candidate,
brief background observation, PR checks and final-main CI assets separately.
The verified 4.1.3 source, package and installation are recorded below.

The **4.1.2 (26)** release checks use synthetic data to verify that fully expired
accepted reports retain values and source time in historical UI, while current snapshots/rings/Auto/notifications
remain empty or unchanged. Check source switching, account invalidation, disable,
late CLI results, pending confirmations, unchanged rereads, clock changes and cold
local-cache recovery. No-record and malformed/future-data states remain unknown.
Review history cards/terminal rows in both languages and themes, native tooltip
and floating expanded detail, and enforce zero extra requests from presentation.
Record 4.1.2 local, PR, final-main, package and installed-App evidence separately.
Do not launch real `/usage` or seed the user's actual cache for these checks.

For 4.1.1, use synthetic reports and disposable files to verify:

- Observed account change, cache absence/unreadability/decoded-invalid state,
  stop/restart and late CLI completion cannot restore a previous context.
  A transient torn write preserves the last good report. An already-open report
  confirmation cannot approve a replacement; validate its captured confirmation ID. Reconfirmed statusline
  data is a report stream, not authenticated account proof.
- The first accepted report establishes a notification baseline. A fallback to
  an older observation never causes a fresh recovery alert. Later new reports
  still trigger the configured thresholds.
- Source eligibility is checked before usable-window filtering and newest-report
  selection. Keep exactly one report and its timestamp, including on fallback.
- FIFO, directory, symlink, hardlink, ownership and size rejection remain bounded.
  A file changed during reading is retried by the existing poll.
- Future-timestamp recovery works without a file change; unchanged normal polls
  avoid parsing. Expiry and freshness still advance without duplicate published state.
- Local-only refresh does not invoke CLI; explicit one-time and scheduled CLI
  paths remain distinct. Use fakes for both, not live `/usage`.
- Auto's caption matches the existing resolver, including model/weekly-only,
  unavailable and manual-selection states in both languages and themes.

Run focused regressions, the full local release gate, all five UI smokes,
Actions/Python/Swift CodeQL and final-main artifact attestation. Record local
candidate installation and approximately ten minutes of observation separately.
The previous release's 544-test result does not validate 4.1.1. OAuth remains paused.

The following 4.1.0 checks remain applicable to the local-cache source.
For 4.1.0, verify the following against its own source and artifacts. Use
synthetic state files under `CLAUDE_CONFIG_DIR` and the synthetic Claude
executable; do not read the maintainer's real `~/.claude.json`, launch the real
CLI or send a prompt to populate test data.

- Local cache states: absent (no file), valid, unreadable (symlink, foreign
  owner, non-regular or hard-linked file, over 16 MiB) and invalid (no usable
  `cachedUsageUtilization`). Check the Claude card's empty states and the
  Services local-cache state for each, that a torn rewrite keeps the last good
  report while the state reads invalid, that a decoded file without usage data
  drops it, and that the diagnostics export carries `claudeLocalCache` with
  exactly one of absent/valid/unreadable/invalid while Claude monitoring is on
  (none once it is off) and no path or account identifier. Confirm the reader
  never writes the file.
- Expired windows leave the current snapshot, picker and menu-bar percentage;
  expiry never implies 100% remaining. From 4.1.2, an accepted fully expired
  report may be shown separately as historical values with its original time
  and an explicit current-quota-unknown label.
- 60-minute freshness: a cache report is current for 60 minutes after
  `fetchedAtMs`, then shows the amber cached marker and the **Claude Code
  fetched** time while keeping its numbers. Statusline keeps 10 minutes; CLI
  keeps max(10 min, refresh interval + 60 s). Re-reading an unchanged file
  must not renew report age.
- Source switching: with cache and statusline reports present, the cache is
  shown unless the statusline report's observation time is strictly newer;
  equal times keep the cache. The same rule applies to a CLI report. Values
  are never averaged or merged. An observed identity change resets the notification
  baseline; `accountUuid` stays in memory. In 4.1.1, context loss also clears old
  backups, and older fallback reports cannot generate new alerts.
- CLI option off keeps passive data: turning `claude.cliUsageEnabled.v1` off
  discards only CLI data and leaves the cache or statusline report shown with
  no CLI launch. Turning it on runs the reader on the existing interval and its
  result participates in selection. The key keeps its meaning and default.
- Read once with the CLI: the Dashboard → Services action runs the official
  `/usage` exactly once with the option off, shows the quota-consumption
  warning, retires the one-shot client afterwards and does not enable the
  option. The cache then picks up Claude Code's refreshed file on the next poll.
- Per-model weekly limits: `weekly_scoped` entries (for example "Fable") appear
  under **Per-model weekly limits**, in the menu-bar quota picker and in
  automatic most-constrained selection. Malformed rows are skipped without
  invalidating the shared windows; older cached reports without the field decode.
- Security scanner: `script/security_check.sh` rejects `.credentials.json`,
  `Claude Code-credentials`, `SecItemAdd`/`SecItemUpdate`/`SecItemDelete`,
  `SecKeychain` and `api/oauth/usage` in production sources, and rejects
  `claude.json` outside `Services/ClaudeLocalUsageCacheReader.swift`;
  `script/tests/test_security_check.py` covers both rules.
- No new network client: `AppUpdateClient.swift` remains the only network
  client. The diff adds no HTTP/OAuth client, Keychain, cookie or token reading,
  preference key, cache file, entitlement, endpoint or installer step. Codex
  behavior, existing Codex preferences and cache v2 are unchanged.

The Providers UI smoke fixture seeds a synthetic `.claude.json` through
`CLAUDE_CONFIG_DIR` and is intended to show that turning the CLI option off
displays the cache source without launching the CLI; it passed on the release
commit (see the 4.1.0 record below).

Local evidence so far: The App target and the UI test bundle build locally on Xcode 27.0, and the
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
to stay on while the smoke itself toggles it), so its rerun, candidate
acceptance, tag, the CI DMG and publication followed; the 4.1.0 acceptance
record below is the authoritative result.

The `4.0.2 (23)` checks below are retained because that candidate was carried
forward into 4.1.0 without publication; verify them on the 4.1.0 revision:

- Invoke authorization, permission and delivery completions from a background
  fake notification adapter. They must not trigger MainActor isolation checks;
  disabled defaults and late-result cancellation must remain intact. Do not
  request real notification permission as part of automated tests.
- Inspect large dual-service Dashboard cards, compact terminal-style popover
  rows and the smaller read-only reset count in both languages and themes.
  Retain unknown/zero/reset-expired and cached-data distinctions.
- Check all three service-display choices: `single`, new `compactBoth` with
  one native item and two independent rings, and unchanged `both` with two
  native items. Existing saved `both` must retain its behavior. Verify either
  service alone, both, and neither; single-service items hide redundant names.
  Display changes must not fetch quota, redeem resets or rewrite quota cache.
- Verify the passive empty state names Claude Code statusline as its source and
  explains that App/web chats do not supply it. Verify the SwiftUI Link's fixed
  official Usage destination and that rendering causes no additional request
  or browser opening; do not activate the live link during CI.
  There is no new quota API or automatic App/web reader. `/usage` stays
  separately default-off; do not resume real CLI probing for these checks.

Record actual local tests, synthetic UI results, changed-behavior acceptance,
final-main checks and package identities separately. No 4.0.2 or 4.1.0
validation result is implied by the historical records below.

Version 4.0.1 follows the revised conditional data-source plan. The OAuth
authorization prerequisite is not met, so it uses passive statusline reports
by default. Live `/usage` probing
remains suspended. The CLI reader stays an independent default-off option with
a quota-consumption warning, never an automatic fallback. Validate source
isolation and report age with synthetic data; do not launch Claude or send a
prompt merely to populate test data. Earlier green CI does not validate these
new source boundaries or resolve the historical CLI consumption/timeout concern.
Version 4.1.0 replaces that mode isolation with tiered selection, as described
above; the 4.0.1 records do not validate the tiered rules.

Version `4.0.1 (22)`, released on 2026-10-03 (Australia/Melbourne), carries
forward dual-provider monitoring with passive Claude
reports by default and a separate, explicitly enabled CLI option.
The maintainer chose to retain `v4.0.0` unchanged and removed its Draft Release;
do not move or reuse that tag. The 4.0.0 candidate's test and native-observation
records do not establish validation of these source boundaries. Final checks,
artifacts and installation need separate records. Its release records remain
historical; stable links pointed to 4.2.0 when this was written.

During the earlier 4.0 release work, the maintainer approved a ten-minute
live-observation scope.
The earlier 4.0.0 candidate observation lasted 626 seconds: two Codex and one
Claude background refreshes, plus one popover read per service, all succeeded
with zero failures. It included interaction and is neither an unattended run
nor evidence for the new fix. Record the new candidate's outcome separately.

Start from a clean, freshly fetched baseline. Review changes since the published
tag and any branch/tag/Release name conflicts. Preserve unknown worktree
changes and existing tags; do not stash/reset/clean or force-push as preparation.
Keep candidate changelog notes under Unreleased without inventing a date.
Historical release entries and the existing synthetic screenshot provenance
remain unchanged. Planning and Goal files stay outside the Git repository.

Version `3.1.4 (20)`, dated **2026-09-28** (Australia/Melbourne), separates
quota 10/20-second budgets from Token usage 5/15 and optional-account 2 seconds.
Retain exact four-attempt checks for the 5/20/60 retry schedule, a no-request
observation beyond the longest backoff, and closed-popover automatic recovery.
Check the next scheduled time across retry/background/reset changes and unknown
clock estimates, with no extra image render, timer or RPC. Record local
background-refresh observation separately from synthetic CI.

Version `3.1.3 (19)`, dated **2026-09-28** (Australia/Melbourne), prioritizes
quota before optional identity, uses at most two transient-failure retries,
and freshness-gates popover opens. Retain quota-first/identity-isolation,
retry-budget/cancellation, and no-read-on-fresh-reopen tests. Native image
checks cover sRGB colors, transparency, dimensions, the real status-button
image and independent blue/amber/error state colors. Keep manual Spaces
acceptance tied to its exact candidate and Mac rather than inferring it from
static image or AX-geometry checks.

Version `3.1.2 (18)`, dated **2026-09-27** (Australia/Melbourne), restores
discovery of the newer nested bundled Codex CLI layout while retaining legacy
fallbacks and explicit manual selection. Retain synthetic new-layout,
fallback-ordering and manual-path regression checks; record live RPC acceptance
separately from automated tests.

Version `3.1.0 (16)` adds the floating strip, custom Token ranges, and image
exports. Retain the following regression checks for those features:

- The floating strip's 680 × 90 logical-point target, screen fitting, dragging,
  pinning, hiding/reopening, expansion, and hover/keyboard-focus refresh control.
  Showing or changing the strip must not start polling, redeem reset credits,
  or rewrite quota cache. Explicit refresh uses the existing manual path;
  the global shortcut still toggles the same popover. Check both themes and
  languages. Record native macOS 14+ behavior across Spaces/fullscreen apps
  only after testing it; configured NSPanel flags alone are not acceptance.
- `floatingWindowPinned.v1` and `floatingWindowPosition.v1` contain only pin
  state and position. Expansion, visibility, and custom dates stay memory-only.
- Custom inclusive source-date ranges, reported average/selected-range peak,
  coverage, and prior equal-length interval totals/coverage. Test gaps, explicit
  zero, ranges beyond returned data, overflow, and zero/incomplete baselines;
  percentage change must remain unavailable where it is not defined. Preserve
  summary cards, bar/line selection, and no-fetch/no-cache-write behavior.
- CSV retention and user-triggered PNG save/copy. Inspect actual synthetic
  images in English/Chinese, light/dark, and bar/line styles for chart, date
  range, fetch time, coverage, and an unclipped stale-data notice. Check PNG
  format/dimensions, current selection, failure versus cancellation, and absence
  of identity. Copy tests use named pasteboards, never the general pasteboard.

For `3.1.1 (17)`, additionally verify 480-point weekly-only/cold
layouts have no 5-hour accessibility node, reported dual layouts remain 680,
and live quota-group changes reuse the same panel and preserve the top-left
where available screen space permits. Keep ordinary typography in the
480-point layout. Check explicit zero, cached/failed responses, no extra
requests or cache writes, hidden updates and post-shutdown notifications.

Local validation for `3.1.1 (17)` recorded 345 tests executed, 1 skipped, and
0 failures. The hosted focus skip is not a pass. Record external UI, CodeQL,
final-main packaging and installed-artifact acceptance from the actual final
revision and assets; this local count does not establish those outcomes.

Validation for `3.1.0` includes a fourth **Floating** UI scenario and expanded
Token usage coverage. Its local unit suite recorded 340 tests executed, 1 skipped,
and 0 failures; the skipped hosted key-window focus check is not a pass.
Keep local, external UI, CodeQL, native interaction, and final-package evidence
separate and tied to the revision actually tested.

Version `3.0.1 (15)` was published on 2026-09-21 (Australia/Melbourne).
Its historical tag and DMG remain bound to
`ab6d48e5011eba2c10e9f31f51e4ef1f3c166307`. Current download and clone
instructions point to `v4.1.4`. The 3.0.1 maintenance release isolates quota
request contexts, shares strict
service-value parsing, reuses chart preparation/formatting, retires old Token
clients outside the main actor, and validates development-script arguments
before side effects. It does not introduce a broad timer rewrite, new data
source, cache schema, signing policy, or automatic installer. See
[component ownership and reuse rules](ARCHITECTURE.md).

For the `3.0.1` maintenance changes, regressions must inspect the interval between
an obsolete response and its queued replacement, not only the final snapshot:
the old success/error must not change cache, pinned preferences, alert baselines,
or the new Token context. Also retain malformed-value/date tests, source-date
gap and chart/CSV equivalence checks, and bounded cleanup/shutdown tests using
synthetic clients. An invalid build-script mode must exit before process or
filesystem side effects. Report the actual validation evidence separately.

Version `0.2.2 (13)` was published on 2026-09-20. It introduced a fourth
dual-window layout with independent bucket selection, mouse left/right clicks
toggling the same popover, a global shortcut unset by default, opt-in local
quota notifications, and a read-only Manual quota resets card. These quota
features remain available in `0.3.0`.

Version `0.3.0 (14)` was published on 2026-09-21 (Australia/Melbourne). It adds
service-reported Token statistics, bar/line daily charts and CSV export, plus
manual checks of the latest public stable GitHub Release. Downloading and
installing an App remain user-managed. The historical `v0.3.0` tag and DMG
remain bound to `21f2b60097b742a036af0ab9eac0535c7361c77d`; later maintenance
or documentation releases do not move that tag or replace those asset bytes.

Regression checks for the `0.2.2` features should cover the three legacy layouts and
their saved selection, the independent dual-window preference, and both mouse
buttons using the same popover toggle and the current freshness-gated refresh path. Check
hotkey registration/failure through a fake adapter, requiring Control or Option
with optional Command and Shift. Notification tests use a fake system service:
disabled defaults,
explicit-enable authorization, adjustment/disabling of the 20% and 10% thresholds,
default and optional extra buckets, optional recovery, baseline suppression,
and per-cycle memory-only deduplication. Keep real notification permission and
shortcut interaction in maintainer-led acceptance rather than automated tests.
Verify messages exclude email and other identity, while documentation discloses
system Notification Center retention. Verify reset-credit zero versus null,
cold versus cached states, unchanged cache v2, and no consume request or credit
details on disk. The new preference keys are `dualWindowBucketSelection.v1`,
`globalHotKey.v1`, and `notifications.v1`; history, updater, and multi-account
features were not included in `0.2.2`.

Regression checks for the `0.3.0 (14)` features also cover the following:

- Token statistics use only the official `account/usage/read` request, on first
  page entry or an explicit statistics refresh. Keep requests and error states
  independent of quota polling and the menu-bar connection state. Verify
  complete, partial, unavailable, and unsupported responses with synthetic
  data, and ensure repeated reads replace rather than accumulate usage.
- Check 7-day, 30-day, and all-returned ranges against the latest returned
  source date. Verify both bar and line charts, remembered
  `tokenUsageChartStyle.v1` selection, centered selection guides, and line breaks
  across missing dates. Missing fields/dates must remain distinct from explicit
  zero. Range and style changes must not fetch usage or rewrite the quota cache.
  Do not infer a reporting timezone, complete history, cost, or model/project
  breakdown from the aggregate response.
- Verify CSV export contains only the displayed reported dates and exact token
  counts, preserves missing dates without filling them, and retains explicit
  zero values. Cancelling export must not report a write failure. Statistics
  otherwise remain in memory and cache v2 stays unchanged. Published screenshots
  and test fixtures must remain synthetic.
- Check the manual About update action with injected responses for newer,
  equal, and older stable versions, invalid metadata/URLs, offline/timeouts,
  rate limits, and oversized responses. The only metadata endpoint is
  `https://api.github.com/repos/DEFY-AN94/codex94/releases/latest`; retain its
  fixed HTTPS boundary, disabled cookie/credential/cache storage, rejected
  redirects, and absence of account or usage data in the request. Release notes
  remain plain text, and only a validated repository Release page may open in
  the system browser. Automated tests must not browse, download, install, or
  poll for real updates. Record maintainer-led verification of the About action
  and Release-page navigation separately; this feature does not automate App
  replacement or relaunch. See [docs/updating.md](updating.md).

Read version/build from the App target using the shared standard-library
helper. It requires one App target and matching explicit Debug/Release values:

```bash
metadata="$(/usr/bin/python3 -I script/release_metadata.py)"
release_version="$(jq -er '.version' <<< "$metadata")"
release_build="$(jq -er '.build' <<< "$metadata")"
release_tag="v$release_version"
dmg_name="Codex94-$release_version-macos-universal-unnotarized.dmg"
checksum_name="Codex94-$release_version-SHA256SUMS.txt"
distribution="$PWD/.build/Distribution/$release_version"
```

Do not use shell `eval` or a second VERSION file. Local checks read worktree
metadata; CI uses `--revision "$GITHUB_SHA"` and requires HEAD to equal that
SHA. UI fixture preparation validates the helper's regular tracked blob before
loading it, retaining Python `-I` and the explicit build-input allowlist.

Run the gate with full Xcode and the existing contributor tools:

```bash
brew install ripgrep jq
./script/release_check.sh
git diff --check
git status --short
```

The gate runs isolated metadata/installer tests, the static security check,
hosted XCTest, and one Universal Release build. The packager owns the complete
App verifier and checks both the supplied App and its mounted DMG copy:
metadata, exact arm64/x86_64 slices, signature integrity, runtime, empty
entitlements, and absence of private builder paths. The gate compares built
version/build to the project metadata before invoking packaging.

`package_dmg.sh` keeps its narrow `create APP OUTPUT_ROOT` and
`verify DMG CHECKSUM VERSION BUILD` interfaces. It never builds, installs,
launches/stops Apps, reads credentials, or changes quarantine. Output is exactly
the DMG and checksum, with no screenshots or auxiliary manifest:

```bash
./script/package_dmg.sh verify \
  "$distribution/$dmg_name" "$distribution/$checksum_name" \
  "$release_version" "$release_build"
```

Preserve the readonly UDZO mount, strict two-entry payload, literal
`Applications -> /Applications` link, unsigned outer image, checksum grammar,
no-overwrite lock, atomic output-directory publication, and exact mount cleanup.
`spctl` rejection is expected for this distribution and is diagnostic only.

Tests use synthetic data and disposable directories. The source installer
requires running Codex94 copies to be quit and uses lock/staging/signature
checks plus rollback; two renames are not crash-atomic. Never run its production
entry point as an automated test or delete an unrecognized transaction, backup,
or lock. Do not wait for real Reset/sleep, alter system time, use real quota, or
repeat extensive manual UI checks for this patch.

If implementation changes invalidate a local candidate, record its hash and
archive it recoverably under the approved
`.build/DistributionArchive/<UTC timestamp>-<12-character HEAD>/<version>/`
layout before rebuilding. Do not overwrite a destination or damage the formal
candidate during negative tests.

## 3. Draft PR, candidate App, and merge

After gate 1, record baseline main, PR head, the tested merge SHA/tree,
version/build, checks, risks, rollback, artifact hashes, and both acceptance
states. GitHub's default PR artifact identifies the tested merge SHA, not the
PR head; record them separately.

Wait for CI, every synthetic UI smoke required by the candidate, and
Actions/Python/Swift CodeQL on the actual tested revision. The current release gate
includes five UI scenarios: Display, Recovery, Token usage, Floating, and
Providers. Providers uses synthetic data, including a synthetic local usage
cache under `CLAUDE_CONFIG_DIR`; passing it does not verify real Claude account
quota, ordinary App/web collection or a restored live CLI reader.
Skipped, cancelled, unavailable, pending, or failed is not passed. Review the
synthetic images themselves for UI and privacy. Retain the existing screenshots
as historical captures unless separately replacing them with reviewed evidence.

Prepare the candidate App from the exact PR head and give its version/build,
commit and hash to the maintainer for a brief acceptance of changed behavior.
Any App source/resource/project-setting/Info.plist change invalidates this
acceptance. Pure documentation edits need relevant checks and CI, not repeated
App interaction. Only then may gate 2 mark Ready. Gate 3 separately permits
merge.

Before tagging, the maintainer confirms the actual release date. Replace the
candidate's Unreleased heading through a reviewed change and the normal
Draft/Ready/merge gates; do not permanently tag an Unreleased changelog. If
the release day changes before tagging, correct the date and repeat the checks
on the revised commit. Public stable links still point to the published version.

After the date change is merged, fetch and freeze the release commit as
`RELEASE_SHA`.
Wait for all checks on that commit, its two-file DMG artifact, and main-only
attestation. Resolve release-blocking source/docs defects through the normal
Draft/Ready/merge flow before tagging; do not repair a tagged binary in place.

## 4. Final CI bytes, tag, and Draft Release

Download the artifact named `codex94-dmg-<RELEASE_SHA>` from its verified
final-main workflow run after the date change into a new review directory.
Record the run ID,
release SHA/tree, both file hashes, and attestation URL. Reverify those exact
files with `package_dmg.sh verify`. Public assets must use these CI bytes,
not a locally rebuilt substitute. If the seven-day artifact expires, rerun the
workflow on the same release commit, reverify the new bytes and obtain fresh
asset acceptance.

From a checkout at the frozen release commit, re-read committed metadata:

```bash
test "$(git rev-parse HEAD)" = "$RELEASE_SHA"
metadata="$(/usr/bin/python3 -I script/release_metadata.py --revision "$RELEASE_SHA")"
release_version="$(jq -er '.version' <<< "$metadata")"
release_build="$(jq -er '.build' <<< "$metadata")"
release_tag="v$release_version"
```

Set `dmg_path`, `checksum_path`, and `release_body_file` to the exact reviewed
local files. The body is local review material, not a third release asset.
Verify provenance and, only after gate 4, publish the tag:

```bash
gh attestation verify "$dmg_path" -R DEFY-AN94/codex94
test "$(git rev-parse origin/main)" = "$RELEASE_SHA"
test -z "$(git tag --list "$release_tag")"
test -z "$(git ls-remote --tags origin "refs/tags/$release_tag" "refs/tags/$release_tag^{}")"
git tag -a "$release_tag" "$RELEASE_SHA" -m "Codex94 $release_tag"
test "$(git cat-file -t "$release_tag")" = tag
test "$(git rev-parse "${release_tag}^{}")" = "$RELEASE_SHA"
git push origin "refs/tags/${release_tag}:refs/tags/${release_tag}"
```

Recheck the remote tag object and peeled commit, and a shallow clone's commit
and version/build. Never move an existing tag or use `git push --tags`.
Verify the Release name is unused. After gate 5:

```bash
gh release create "$release_tag" "$dmg_path" "$checksum_path" \
  --title "Codex94 $release_tag" --notes-file "$release_body_file" \
  --draft --verify-tag --latest=false --prerelease=false
```

Do not use `--clobber`. Download both Draft assets again, verify the DMG,
checksum and provenance, and compare each asset's GitHub API
`sha256:<64 lowercase hexadecimal characters>` digest with its local hash.
Missing or mismatched digests stop publication. GitHub's automatic source
ZIP/TAR files are additional source downloads, not manual assets and not
covered by the DMG checksum.

## 5. Release notes and final asset acceptance

Use a concise bilingual body with actual version/build, verified DMG SHA,
release changes, installation instructions, and this safety notice. Replace
all placeholders before upload. Use the actual release date confirmed and
reviewed before tagging; do not invent a date during candidate implementation.

```markdown
# Codex94 VERSION (BUILD)

Release date / 发布日期: CONFIRMED_RELEASE_DATE

CHANGE_SUMMARY_EN
CHANGE_SUMMARY_ZH

Assets / 资产:
- Codex94-VERSION-macos-universal-unnotarized.dmg
- Codex94-VERSION-SHA256SUMS.txt
- macOS 14+, Apple Silicon arm64 + Intel x86_64
- DMG SHA-256: VERIFIED_DMG_SHA256

The DMG is unsigned and unnotarized. The App inside is ad-hoc signed with
Hardened Runtime only; macOS may block its first launch. GitHub attestation
proves provenance, not Apple trust or a malware/security review.
DMG 未签名且未公证；内部 App 只有 Hardened Runtime ad-hoc 签名，macOS 可能
阻止首次启动。GitHub attestation 证明构建来源，不代表 Apple 信任或安全审查。

Verify both downloaded assets before opening:
请先同时下载 DMG 和 checksum，再验证：
    shasum -a 256 -c Codex94-VERSION-SHA256SUMS.txt
    gh attestation verify Codex94-VERSION-macos-universal-unnotarized.dmg -R DEFY-AN94/codex94

Quit every Codex94 copy, drag Codex94.app onto Applications, and open that
installed copy. If blocked and you trust the verified release, follow Apple's
[Privacy & Security → Open Anyway](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/26/mac/26)
flow. Do not remove quarantine or disable Gatekeeper.
退出所有 Codex94 副本，把 Codex94.app 拖入 Applications，再打开安装后的副本。
如被阻止且你信任已验证版本，请使用上面的 Apple 官方“仍要打开”流程，
不要删除 quarantine 或关闭 Gatekeeper。

Source installation remains available from annotated vVERSION. Do not run
copies from /Applications and ~/Applications together; they share local data.
Codex94 has no automatic updater.
仍可从 annotated vVERSION 源码安装。不要同时运行两个 Applications 位置的副本，
它们共用本地数据；Codex94 没有自动更新功能。
```

Gate 6 permits final-asset installation/replacement separately from candidate
acceptance. Download from the Draft Release in a browser, verify hashes and
attestation, inspect quarantine without changing it, and inspect the mounted
two-item payload. The maintainer may then replace the intended App and open the
exact installed path; preserve any other installed copy.

Only the maintainer operates Privacy & Security/Open Anyway or real Login
Items. Automation must not enter passwords, alter quarantine, disable Gatekeeper,
or change system settings. Confirm version/build, basic launch, and the accepted
installation paths. If quarantine is absent or an existing account approval
allows direct launch, record first-launch Gatekeeper evidence as uncertain;
the maintainer decides whether to accept that limitation.

## 6. Publish and document the actual release

After the maintainer accepts the exact final assets, gate 7 permits publishing
the same Draft:

```bash
gh release edit "$release_tag" --draft=false --latest --prerelease=false --verify-tag
```

Redownload the public assets and verify names, exactly two manual files, both
hashes/API digests, checksum, mounted structure, signature and architecture,
attestation, annotated tag, source archives, and Latest/non-prerelease state.
The tag must still peel to the frozen `RELEASE_SHA`.

Once publication is confirmed, prepare the documentation follow-up: verify the
changelog date already matches publication and update README English/Chinese
stable status, download
and clone instructions, SECURITY supported version, and any current-version
references. Remove candidate wording only for the version that was actually
published. Recheck PR/bug templates and release notes; retain history and
screenshot provenance. That docs-only PR still needs its own commit/push,
Ready, and merge authorizations and passing checks; publication does not
automatically authorize those writes.

Such a later docs-only commit can advance main beyond `RELEASE_SHA`. Record
that distinction: the release tag/DMG remain bound to the verified release
commit, and the documentation follow-up does not move the tag or regenerate
assets. Published assets follow a manual no-replacement policy; Immutable
Releases is not enabled. If App or DMG bytes need repair, publish a new patch
version through these gates.


### 3.1.0 final acceptance — 2026-09-23

- [PR #26](https://github.com/DEFY-AN94/codex94/pull/26) was marked Ready after
  its checks passed and then merged. The release commit is
  `e580729dc81fd8db295c965119cdbcee87b7a157`; annotated tag `v3.1.0` has object
  `7250e3a2a272a6f5b973d0844211d508ba04727e` and peels to that commit.
- The exact final-main [CI run](https://github.com/DEFY-AN94/codex94/actions/runs/35736572657)
  passed the test/package gate, all four external UI scenarios, and DMG
  attestation. The hosted suite executed **340 tests: 1 skipped, 0 failures**.
  The separate [Actions/Python/Swift CodeQL run](https://github.com/DEFY-AN94/codex94/actions/runs/35736572351)
  passed. The skipped key-window focus test is not counted as a pass; mandatory
  panel lifecycle/no-fetch coverage ran separately.
- Floating evidence verifies both entry points, the same owned window after
  hide/reopen, drag/position, pin/expand, cold and cached failures, and manual
  refresh. Token evidence verifies custom-range entry, interval metrics,
  comparison, PNG/CSV native save-panel cancellation, and image actions being
  disabled during a live retry. Direct date-field editing, native cross-app
  focus, Spaces and fullscreen remain outside that automated acceptance.
  Recovery retains its instrumented click-only acceptance and pending keyboard,
  AXPress and hosted-tooltip limitations.
- The published DMG and checksum were re-downloaded anonymously; their names,
  sizes and GitHub digests matched the verified CI files. Public ZIP and TAR
  archives matched all **144** frozen Git blobs and executable modes. The
  production anonymous update client discovered `v3.1.0` and its exact DMG URL.
- DMG SHA-256:
  `7a6f3dec5cc8e2a06697fea79992a2951fb3908a828fe14c977e64cf93347464`.
  SHA256SUMS-file SHA-256:
  `2dff0c90e28959bfebdf8683a4ca7785ac9eb5d5b342e94fbbba6e06e68dee21`.
  Build provenance was verified against this repository's CI workflow,
  `refs/heads/main`, the exact source digest, and GitHub-hosted runners.
- `/Applications/Codex94.app` was backed up, replaced, and verified against the
  complete CI-App file/mode manifest, both-architecture signature and installed
  process path. The installed main-binary SHA-256 is
  `75df87d444fa33afefbde83d6c0f1a2c8cbc97dd3232dae5392b759f39c2714a`.
  The old 3.0.1 App was retained for rollback. The local desktop inspection
  connection was unavailable, so no new local visual/manual acceptance is
  claimed. Quarantine and Gatekeeper were unchanged; fresh-account first-launch
  Gatekeeper acceptance remains unverified. The unsigned/unnotarized DMG and
  ad-hoc-signed App retain the distribution limitations above.

The maintainer authorized implementation, installation and the PR-to-release
workflow. This record distinguishes delegated automated checks from a new
human manual test. Later documentation commits update stable links and this
record without moving the release tag or replacing either asset.


### 3.1.1 final acceptance — 2026-09-23

- [PR #28](https://github.com/DEFY-AN94/codex94/pull/28) passed its checks, was
  marked Ready and merged. The release is frozen at
  `370e3800de1f54b94efe2e4d4761d671a2710fd4`; annotated tag `v3.1.1` has object
  `55e1041e14baae6c376a379e1a955927bfcc8d53` and peels to that commit.
- The exact final-main [CI](https://github.com/DEFY-AN94/codex94/actions/runs/35749196911)
  passed its test/package gate, four external UI scenarios and DMG attestation.
  The suite recorded **345 executed, 1 skipped, 0 failures**. The separate
  [Actions/Python/Swift CodeQL](https://github.com/DEFY-AN94/codex94/actions/runs/35749196810)
  run passed for the same source. The optional hosted key-window test remains
  a skip; mandatory panel lifecycle and adaptive-layout coverage passed.
- New main-sourced floating evidence verifies **480 → 680 → 480**, absence of
  the unreported 5-hour accessibility node, normal single-column typography,
  the same window and position, and no additional request or quota-cache write
  from quota selection/layout changes. Six actual synthetic screenshots were
  reviewed. Pin, drag, expand/hide/reopen and cached failure behavior also passed.
  Existing native focus/Spaces/fullscreen and Recovery instrumented-click
  limitations remain; older releases' screenshots are not substituted for this
  run's adaptive-layout evidence.
- Both public assets were downloaded anonymously and matched CI bytes and API
  digests. Public source ZIP/TAR inventories matched all **144** frozen Git
  blobs and executable modes. The production anonymous update client returned
  `v3.1.1` and the exact DMG URL.
- DMG SHA-256:
  `364285015fa44a652b8370c8d4399660bd51e2a5c41e7f671b82aa4e3ca1b14a`.
  SHA256SUMS-file SHA-256:
  `0ace064685e9ccfb1fa81b14578143d90708b351aa7ea472d67ee7fdd269cfa0`.
  Attestation was checked against this repository's CI workflow, main ref,
  exact source digest and GitHub-hosted runner provenance.
- The installed `/Applications/Codex94.app` matched the complete CI file/mode
  manifest and both-architecture signature, and launched from that exact path.
  Its main-binary SHA-256 is
  `6165a756f72e22469b02b1ec6b335775cc60b14e5c9a63f0bdcbbb1f9cce9364`.
  The previous 3.1.0 App was retained for rollback. The desktop inspection
  connection remained unavailable; no additional local visual/manual test is
  claimed. Quarantine and Gatekeeper were unchanged, and fresh-account
  first-launch acceptance remains unverified. Distribution signing limitations
  are unchanged. Documentation follow-ups do not move this tag or replace assets.

### 3.1.2 compatibility release — 2026-09-27

[PR #31](https://github.com/DEFY-AN94/codex94/pull/31) fixes
[issue #30](https://github.com/DEFY-AN94/codex94/issues/30). The release source is
`8df7f920316b05f7065053d86203f66e6cf6e846`. Local validation recorded **353 tests
executed, 1 skipped, 0 failures**; the skip is not a pass. Final
[main CI](https://github.com/DEFY-AN94/codex94/actions/runs/36274627725):
passed, including packaging, all four external UI scenarios and DMG attestation; [CodeQL](https://github.com/DEFY-AN94/codex94/actions/runs/36274626869):
passed for Actions, Python and Swift.

- Publication/Latest verification: public Latest, non-prerelease, published on 2026-09-27 (Australia/Melbourne).
- Annotated tag object: `0bb89d58004e9c601f98e94fc37dbea625ff662e`; frozen-source binding: `v3.1.2` peels to the release commit above.
- DMG SHA-256: `1a450a19b21f436089b0a04ed161a0f15f68ba5e12f088a178be0006faec80bd`; checksum-file SHA-256: `7fda028de93ddcbaaba309e6e4830544e3119963ffd15282913bdac8d1f80638`.
- Public assets/attestation/source archives: both public assets matched the final CI bytes
  and GitHub API digests; attestation matched the exact main source. ZIP and TAR
  each matched all 144 tracked files. The production update client found `v3.1.2`.
- Installed App binary SHA-256: `a5ac3b39cdf2c88fc3a53c4eabddd963166fee814e2b00f7320e32ec8ee2352e`.
  Installation, retained 3.1.1 backup, and final live-quota check: the exact
  `/Applications/Codex94.app` matched the complete file/mode manifest, signature
  and all attributes, and ran as the only instance. The previous 3.1.1 App was
  retained for rollback. With no manual CLI override, the cache fetch time
  advanced after launch and no refresh errors were observed.

Quarantine was unchanged. The local desktop inspection connector was unavailable,
so no new local visual/manual UI acceptance is claimed. Previously documented
signing, first-launch Gatekeeper and untested native-interaction limits remain.


### 3.1.3 refresh and menu-bar release — 2026-09-28

[PR #34](https://github.com/DEFY-AN94/codex94/pull/34) fixes
[issue #33](https://github.com/DEFY-AN94/codex94/issues/33). The full suite
recorded **381 tests executed, 1 skipped, 0 failures**, including 11 native
menu-bar renderer tests. The hosted key-window focus skip is not a pass.

PR head `956aa1744dd4d71f03c0d714a4935d5dba952181` was tested as merge commit
`f476d066c857cf7c71b980ab2d00c81c9c677918`, tree
`e2410a6e6533a94bc7fb3329340f0f45cbe7a7e5`.
[PR CI 36325976370](https://github.com/DEFY-AN94/codex94/actions/runs/36325976370)
passed the full test/package job and Display, Recovery, Token usage and
Floating UI jobs.
[PR CodeQL 36325973592](https://github.com/DEFY-AN94/codex94/actions/runs/36325973592)
passed Actions, Python and Swift. Main-only attestation was skipped for that
PR run and is not counted as a passed PR check.

The maintainer confirmed that the reported menu-bar color flash during Spaces
switching was resolved on the tested Mac with the exact reviewed PR CI
candidate: `3.1.3 (19)`, App main-binary SHA-256
`1fd8dcbcdcb27c250ab6939f3f0eb761a603c68622fc286f2431caa72a17d26a`, copied
from the PR DMG with SHA-256
`949b19ec364b7d418fc844ce83eaac2aca5e920928137276b340b2719ee5e0fd`.
That candidate's files/modes matched its DMG, its signature was checked and
quarantine was not modified. These are candidate identifiers, not the final
published asset hashes. This manual acceptance is limited to that Mac and
candidate; it is not a claim about every macOS version, fullscreen configuration,
floating-panel Spaces behavior, keyboard focus, or fresh-account Gatekeeper.

- Frozen release source: `1dedf6230753f52510004c0355ec91ad626fbc23`.
- Final-main CI and DMG-attestation evidence: [CI 36345607838](https://github.com/DEFY-AN94/codex94/actions/runs/36345607838) passed the full suite (381 executed, 1 skipped, 0 failures), all four synthetic UI jobs, packaging and DMG attestation.
- Final-main Actions/Python/Swift CodeQL evidence: [CodeQL 36345607726](https://github.com/DEFY-AN94/codex94/actions/runs/36345607726) passed Actions, Python and Swift.
- Publication/Latest verification: anonymous GitHub readback confirmed [v3.1.3](https://github.com/DEFY-AN94/codex94/releases/tag/v3.1.3) as public, non-draft, non-prerelease and Latest (Release ID `397794268`, published `2026-09-27T20:11:27Z`, or 2026-09-28 in Australia/Melbourne).
- Annotated tag object and `v3.1.3` source binding: tag object `f1f841f8a50e6e1f7e0178cdfac40cd8955ca8d8` peels to the frozen release commit above; its tree is `f435dda8ccfa6e72a05ceca1561815ac3223fd8a`.
- Final DMG SHA-256: `15ee4d64be474c765ccb3d3480a712c1f581c11dd952bc085e5984fd0faf824c`; checksum-file SHA-256: `d839fa7693998e42d2c8c1936fafc24a20fd585957f906d42270626b98c97ee2`.
- Public assets: both downloads matched the final-main CI bytes and GitHub API
  digests. Package verification confirmed Universal 2, ad-hoc Hardened Runtime,
  empty entitlements, no Team ID, and an unsigned, unnotarized outer DMG.
- Strict DMG attestation verification passed for this repository's `main`, the
  frozen source/signing SHA, and `.github/workflows/ci.yml`; the certificate
  identified CI run `36345607838`, attempt 1, on a GitHub-hosted runner.
- Public ZIP and TAR archives each matched all 146 tracked files at the frozen
  commit, without extraction. The production update client used no cookies or
  credentials, recognized 3.1.3 as newer than 3.1.2, and returned the correct
  release and DMG URLs.
- Installed App binary SHA-256: `1fd8dcbcdcb27c250ab6939f3f0eb761a603c68622fc286f2431caa72a17d26a`.
- Final installation, retained rollback copy and live-refresh acceptance: the final App was installed and launched; its full file manifest, signature and extracted extended attributes were verified after launch. Launch refresh and the first scheduled background refresh succeeded. The complete 3.1.2 backup and original were retained; quarantine, signatures and user preferences were not changed. The installed main binary matches the PR candidate accepted for the reported Spaces color issue; no new animation capture or broader native acceptance is claimed.

The synthetic UI evidence confirms freshness-gated reopening, bounded retry
exhaustion, existing layout/selection behavior, and the amber cached indicator
versus blue active refresh. Recovery remains click-functional with pending
keyboard/AXPress/tooltip acceptance. Token UI checks open and cancel PNG/CSV
save panels; they do not perform real Save/Copy or validate direct custom-date
field editing. There is no CI capture of a real Spaces animation in these
artifacts. Final package and installation evidence above must remain distinct
from the maintainer's PR-candidate color acceptance. Documentation follow-ups
do not move the release tag or replace asset bytes.


### 3.1.4 background recovery release — 2026-09-28

[Fix PR](https://github.com/DEFY-AN94/codex94/pull/37) addresses
[issue #36](https://github.com/DEFY-AN94/codex94/issues/36), now closed.

- Full test result: 396 tests executed, 1 existing hosted-focus skip, 0 failures.
- Frozen release source: `0aae38d7eff9c910ce25778c60ccf429b67cd22a`.
- Final-main CI, four synthetic UI jobs and DMG attestation: [CI
  36380134556](https://github.com/DEFY-AN94/codex94/actions/runs/36380134556) passed the
  full suite, all four synthetic UI jobs, packaging and DMG attestation.
- Final-main Actions/Python/Swift CodeQL: [CodeQL
  36380133690](https://github.com/DEFY-AN94/codex94/actions/runs/36380133690) passed
  Actions, Python and Swift.
- Annotated `v3.1.4` tag and source/tree binding: tag object
  `6f3e03525fc74a4443e37eec5660abc8677993b3` peels to the frozen commit above, tree
  `02f3cefaa9e2454bb4a44f6c85faa5f49c271a14`.
- Final DMG SHA-256: `24f1b3a5dc5bbbd0cb084e8f242cb5eb817653b059e44cef619c0127940620a5`.
- Checksum-file SHA-256:
  `8686683b54ce34a4e70f66997c81dffc76f2d055a6cd5087ba0e51e268e52ac0`.
- Public Latest, asset digests, strict attestation and ZIP/TAR verification: anonymous
  readback confirmed public, non-prerelease Latest Release `397971188`, published
  `2026-09-28T05:25:29Z`. Both public assets matched final CI bytes and API digests.
  Package verification and strict attestation passed for the exact source/signing SHA,
  `main`, `ci.yml` and GitHub-hosted run `36380134556` attempt 1. Public ZIP and TAR
  each matched all 146 tracked files. The production updater recognized 3.1.4 as newer
  than 3.1.3 with valid release/DMG URLs.
- Local candidate background-refresh observation and exact binary identity: the locally
  built Release candidate, binary SHA-256
  `29bf8026cf99385a4adc7fad32af6383561c27a9f096c365fc163d889c3bd22c`, ran without
  menu/manual refreshes for 50 minutes 23 seconds, with 10 background successes.
  Across launch and those background cycles, four successful quota stages took
  just over five seconds. No real quota
  failure occurred during this observation; it does not establish failure recovery for
  that candidate.
- Installed App binary SHA-256:
  `e19d83ff7d3176aba2d8d556003821d4c1a6ac0d6e3708b0dfe01fd32c0a1b7b`.
- Final installation, retained rollback copy and refresh acceptance: the final CI
  Release App was installed and observed without clicks. Its launch quota read timed out
  after 10.001 seconds; an automatic retry started 5.04 seconds later and succeeded with
  a 722 ms quota stage. The first five-minute background refresh also succeeded. Full
  files/modes, signature and all extracted extended attributes were verified; the
  complete old 3.1.3 backup and original were retained, and quarantine was unchanged.

[PR Display CI](https://github.com/DEFY-AN94/codex94/actions/runs/36378589587)
verified exactly four attempts, 61 seconds without a fifth, and recovery with
the popover closed after at least 31 seconds of simulated service failure,
using production retry delays. This synthetic Debug UI evidence is separate
from both Release binaries and the local observations above. Earlier 3.1.3
Spaces acceptance remains bound to that Mac and candidate; it is not new 3.1.4 native-interaction evidence. Documentation
follow-ups do not move the release tag or replace its assets.

### 4.0.1 passive Claude monitoring release — 2026-10-03

- Version/build: `4.0.1 (22)`. Release source: `841a4e57fff51ddc7813e642cc013c2211a93622`;
  tree `4e1308bf0c59d2852c781bee1066866749b3cabc`. [PR #41](https://github.com/DEFY-AN94/codex94/pull/41)
  was marked Ready and squash-merged after its final-head checks passed.
- Final-main [CI 37120608417](https://github.com/DEFY-AN94/codex94/actions/runs/37120608417)
  passed test/package, five synthetic UI scenarios and main-only attestation.
  **503 tests executed, 1 existing hosted-focus skip, 0 failures**; the skip is
  not counted as a pass. The installed-entry-point regression also passed on CI.
- Final-main [CodeQL 37120608168](https://github.com/DEFY-AN94/codex94/actions/runs/37120608168)
  passed Actions, Python and Swift analysis. The tested PR tree and final main
  tree match. A shallow clone of the annotated release tag reproduced the
  frozen commit/tree and version/build.
- Annotated `v4.0.1` tag object: `021bd52acfb1e1f98a316dd1234dcd83eb3a365a`,
  peeling to the frozen source above. The unpublished `v4.0.0` tag remains
  unchanged (`bff5a990619c3f05faf30c134c9ba8e17043c051`, peeling to
  `53b20227a1689c5200c13f53130e987a8a843b93`); its Draft Release was removed.
- CI artifact `11273218056`, `codex94-dmg-841a4e57fff51ddc7813e642cc013c2211a93622`, had ZIP
  SHA-256 `9d2f9f292f5e49869b2254b95edfa301bcbe6758f3143930131f810ed146d0be`.
  It contained exactly the DMG and checksum file.
- DMG SHA-256: `c60ba6f6ea94a9e488caec1a6fac63e2425cd816ec8adebabef754b231b5c03b`.
- Checksum-file SHA-256: `eb9aa98d4db94d30cc9412368c4a40c2292459fd67043960ad8e2679cfcdce05`.
- [GitHub attestation 52408733](https://github.com/DEFY-AN94/codex94/attestations/52408733) was strictly verified
  against the exact source/signing SHA, this repository, `refs/heads/main`,
  `.github/workflows/ci.yml`, a GitHub-hosted runner, and CI run 37120608417
  attempt 1. The verified statement's subject matches the DMG name/hash.
- [Public v4.0.1 Release](https://github.com/DEFY-AN94/codex94/releases/tag/v4.0.1), ID `402497037`,
  was published as Latest at `2026-10-03T12:13:44Z`. Both Draft and anonymous
  public asset downloads matched the original CI bytes and GitHub API SHA-256
  digests. Anonymous Latest discovery returned this stable, non-draft release.
  Manual asset IDs are `607756378` (DMG) and `607756379` (checksum).
- The installed `/Applications/Codex94.app` executable SHA-256 is
  `a90674b3249795508b25ef5edd20685d3f0d226ac3f09b420cba8efe0f3cdc96`. Its 14 bundle entries plus root mode match the
  extracted final CI App. Original signing was preserved; quarantine was not
  removed or changed. Extraction added only macOS `com.apple.provenance`
  metadata, recorded separately. The installed copy was verified without
  re-signing, and the previous local candidate was retained during replacement.
- Final-package checks confirmed macOS 14+, arm64 and x86_64, an unsigned and
  unnotarized outer DMG, and an ad-hoc Hardened Runtime App with no Team ID or
  added entitlements. This existing installation context did not require a new
  Open Anyway operation; it does not establish notarization or first-launch
  Gatekeeper acceptance on another Mac.
- Codex startup quota reading succeeded. Claude monitoring is enabled locally
  in passive mode and the independent CLI flag remains off. The optional
  statusline connection was installed without changing unrelated Claude
  settings; there was no previous statusline command to replace.
- Two calls to the exact final installed App's bridge entry point used only
  isolated synthetic manifests/settings/caches. Both exited successfully,
  captured the expected two windows, preserved the original `reportedAt` on
  repeated input, advanced only receipt time, and left the GUI process and
  binary unchanged. No fake report was written into the user's actual cache,
  and no Claude process or model request was started for this validation.
- No natural passive account report had arrived at acceptance, so real passive
  quota values are not claimed as verified. Native UI control was unavailable;
  reviewed local renders and fresh-host CI interactions used synthetic data.
  The earlier interaction-inclusive 626-second CLI observation is historical
  and does not validate passive account data.

Direct OAuth remains unimplemented because the proposal's official-authorization
prerequisite was not established. Passive reports have no verified account ID;
report-stream selection is not authentication. The optional CLI reader remains
default-off, with a quota-consumption warning and suspended live probing.
Later documentation commits do not move either tag or replace release assets.

### 4.1.0 local usage cache release — 2026-10-05

- Version/build: `4.1.0 (24)`. Release source: `5931618240b9fc60090f9626f292d1f7bdba20d6`;
  tree `c4636fee119e292902f1d82d15c44d8d03d247c8`. [PR #46](https://github.com/DEFY-AN94/codex94/pull/46)
  (the change; final head `f7b197f`) was marked Ready and squash-merged as
  `d0ff9bd` after its final-head checks passed, and [PR #47](https://github.com/DEFY-AN94/codex94/pull/47)
  dated the changelog and was squash-merged as the release source. The maintainer
  authorized Ready, merge and the remaining gates in chat once CI was green.
- Final-main [CI 37213593738](https://github.com/DEFY-AN94/codex94/actions/runs/37213593738)
  passed test, five synthetic UI scenarios and main-only attestation on Xcode 16.4.
  **544 tests executed, 1 existing hosted-focus skip, 0 failures**; the skip is not
  counted as a pass. The display smoke was cancelled at the 20-minute job timeout on
  attempt 1 after uploading its evidence and passed on attempt 2 (failed-jobs
  rerun); the DMG artifact and attestation come from attempt 1.
- Final-main [CodeQL 37213593623](https://github.com/DEFY-AN94/codex94/actions/runs/37213593623)
  passed. A shallow clone of the annotated release tag reproduced the frozen
  commit/tree and version/build.
- Annotated `v4.1.0` tag object: `394c142673c417d9742fb21adc5490eaba670b5b`,
  peeling to the frozen source above. The first narrow push attempt reported a
  transient failure without creating the remote ref; the retry created it.
- CI artifact `11307836866`, `codex94-dmg-5931618240b9fc60090f9626f292d1f7bdba20d6`,
  had the GitHub API ZIP digest
  `sha256:d7bab2a036b2804d161fe9425731b0336e9a51c50403e593d73adc1359efd9b9`.
  It contained exactly the DMG and checksum file.
- DMG SHA-256: `658e00bf5fc24239cbe4fe2a8e71a08614ff8ceac29a9e15f8eae7f0e2a669fc`.
- Checksum-file SHA-256: `c8ddeee6bb0b24d9352e1d07886ad1a6cb24e064f8d161ca4da011777e1e2c05`.
- [GitHub attestation 52604145](https://github.com/DEFY-AN94/codex94/attestations/52604145)
  was verified against this repository, `refs/heads/main`,
  `.github/workflows/ci.yml`, the source commit above and CI run 37213593738
  attempt 1; the statement's subject matches the DMG name/hash.
  `package_dmg.sh verify` passed on the artifact, on the Draft download and on
  the anonymous public download.
- [Public v4.1.0 Release](https://github.com/DEFY-AN94/codex94/releases/tag/v4.1.0), ID `403105633`,
  was published as Latest at `2026-10-04T16:30:10Z` (2026-10-05 03:30
  Australia/Melbourne). Draft and anonymous public asset downloads matched the
  original CI bytes and the GitHub API SHA-256 digests. Anonymous Latest
  discovery returned this stable, non-draft release. Manual asset IDs are
  `610182702` (DMG) and `610182700` (checksum).
- At the maintainer's instruction, installation followed publication. The
  running `/Applications/Codex94.app` 4.0.2 (23) candidate (executable SHA-256
  `74f58ef7db3265abedb0a141018230c220d5528f836884eabc107db6710f2b27`) was quit
  and moved to the Trash, not deleted, and the App from the verified DMG was
  installed at the same path. The installed executable SHA-256 is
  `f2fc931e94d1e7604a7c1e5d16f2978c79b7b916f29306c693d0c44d12ea07fd`; its 15
  bundle entries, every file hash and the root mode match the DMG payload, and
  the original signing was preserved. The DMG was fetched with the GitHub CLI,
  so no quarantine attribute existed and the copy carries only
  `com.apple.provenance`; first-launch Gatekeeper evidence is therefore
  uncertain. The installed copy launched and stayed running. `~/Applications`
  holds no copy.
- Final-package checks confirmed macOS 14+, arm64 and x86_64, an unsigned and
  unnotarized outer DMG, and an ad-hoc Hardened Runtime App.
- Runtime reading of the maintainer's real Claude usage cache was not inspected
  by automation; the Providers UI smoke verified the cache source with synthetic
  data only.

Direct OAuth remains unimplemented; the paused work stays in draft PR #44.
Later documentation commits do not move the tag or replace release assets.


### 4.1.1 cache maintenance release — 2026-10-05

- Version/build: `4.1.1 (25)`. [PR #49](https://github.com/DEFY-AN94/codex94/pull/49)
  was marked Ready and squash-merged after independent review, local acceptance
  and all required PR checks. The maintainer authorized development, installation,
  Ready, merge and publication in the task goal.
- Release source: `e86cad021bf984f738df379e57cf9174dc45430c`; tree `fdf02e5b8907b4b9d671cc2ae0523385b1ca75ab`.
  PR head `4240ec5b441be113bd7edbd450743dec47774a01` and tested merge
  `e51cd6ffed0cd1700ab3873019f331c2bab792db` have the same tree.
- Local Xcode 27.0 full gate: **565 tests executed, 1 existing hosted-focus skip,
  0 failures**; metadata/installer/security checks, Universal build and package
  verification passed. The skip is not a pass. Initial focused testing passed
  116 tests; the added confirmation-context follow-up passed 62 focused tests.
- PR [CI 37232196265](https://github.com/DEFY-AN94/codex94/actions/runs/37232196265)
  passed its 565-test gate and all five UI scenarios on Xcode 16.4. PR
  [CodeQL 37232194575](https://github.com/DEFY-AN94/codex94/actions/runs/37232194575)
  passed Actions/Python/Swift and aggregate analysis. Main-only attestation was
  intentionally skipped for the PR.
- Final-main [CI 37233582007](https://github.com/DEFY-AN94/codex94/actions/runs/37233582007)
  and [CodeQL 37233582061](https://github.com/DEFY-AN94/codex94/actions/runs/37233582061)
  passed for the frozen release source, including all five UI scenarios and
  DMG attestation.
- Local candidate executable SHA-256: `140a414ac84a6594f4a4b44a9453e67eac1071671e07bad449bb97a15082371b`.
  Local DMG SHA-256: `6ef934133ae6ab370eb050b67bb3d1773c7d0e154455be2444522e9d1c7648fd`; these were local
  validation artifacts, not the public release bytes.
- Local candidate observation ran for 610 seconds in the same App process:
  two successful Codex background refreshes, zero failures, zero Claude CLI
  read starts, and the CLI preference off before and after. Startup confirmed
  a valid Claude local-cache read. No live `/usage` or cloud quota comparison
  was performed; no synthetic data was put into the user's real cache.
- Reviewed synthetic bilingual/theme renders and native CI screenshots. The
  first floating capture was blank; later compact, expanded and dual-window
  captures plus functional assertions provide the accepted visual evidence.
  Local native UI control was unavailable. Existing keyboard, Spaces, hosted
  tooltip and custom-date-editing limits remain explicit in artifact JSON.
- CI artifact `11314614865` supplied exactly the DMG and checksum.
  DMG SHA-256: `898c9bf487ffdfabd3e8c7a2e70e410baf2829f9d8e25b4e6b9d9bd867ac95ce`.
  Checksum-file SHA-256: `614b1b767cd93880382cbd0e237c634a87631c76389bddd9190d5d454b59d743`.
  [Attestation 52645893](https://github.com/DEFY-AN94/codex94/attestations/52645893)
  was verified against this repository, `refs/heads/main`, the CI workflow,
  GitHub-hosted runners and the frozen source. The annotated tag object is `d042833df34800baa9a6983a73bdb006d4b77cec` and peels
  to that source.
- [Public v4.1.1 Release](https://github.com/DEFY-AN94/codex94/releases/tag/v4.1.1)
  (ID `403215362`, published `2026-10-04T21:27:34Z`) was verified through the
  Release API as public, stable and latest. Asset IDs are `610706738` (DMG)
  and `610706741` (checksum). Draft and
  public downloads matched the verified CI bytes. The exact final CI App was
  installed and launched, with executable SHA-256 `1910fd7e666b62f94371e533c4ec67981031d1afe9f01d65229a4d59ea659c52`.
  All 14 descendant bundle entries matched the CI App, including file bytes,
  modes and link destinations. Public ZIP and TAR archives matched all 173
  committed Git blobs and executable modes; a fresh shallow tag clone reproduced
  the frozen source/tree and version/build. The prior App was preserved for
  rollback. No tag or published asset was moved
  or overwritten. The App remains ad-hoc signed and the DMG unnotarized;
  attestation is provenance evidence, not Apple notarization. No quarantine was
  removed; none was present on the installed App. Fresh-account first-launch
  Gatekeeper acceptance remains unverified.

### 4.1.2 historical quota display release — 2026-10-05

- Version/build: `4.1.2 (26)`. [PR #51](https://github.com/DEFY-AN94/codex94/pull/51).
  Release source: `eb893574db3d57863803532f1d8a11c576bac3ea`; tree `617898d72b7ea2bb8b6fc26dbb59c450ce31c22f`.
  PR head `0983a6a04a7e0701dd555aec7d1e6dadb31bbd1e` and tested merge `2b8818896f375104411c0426669e0d718651675d`
  are bound to the reviewed evidence; the tested merge and release have the same tree.
- Local full gate: **582 tests executed, 1 existing hosted-focus skip,
  0 failures**, with Universal build and package checks. A skip is not a pass.
  Local executable SHA-256: `82a21717888915ab8881275e236c6a06ac8d5b194c90b9ee2913b393d8eac275`.
  Local DMG SHA-256: `5ea8f722c6406d62ecb1804be8551ae223daf39d6e4a32d058a34424ac7a2bdc`.
  These were local validation artifacts, not the public release bytes.
- PR [CI 37241341675](https://github.com/DEFY-AN94/codex94/actions/runs/37241341675) and
  [CodeQL 37241339329](https://github.com/DEFY-AN94/codex94/actions/runs/37241339329) passed.
  Final-main [CI 37242985953](https://github.com/DEFY-AN94/codex94/actions/runs/37242985953) and
  [CodeQL 37242985978](https://github.com/DEFY-AN94/codex94/actions/runs/37242985978) passed,
  including all five UI scenarios and main-only DMG attestation.
- Local candidate observation: 610 seconds, 2 successful
  Codex background reads, 0 failures and 0 Claude CLI read starts.
  The CLI preference was off before and after. This records background behavior,
  not manual native interaction or a cloud-usage comparison.
- Synthetic English/Chinese, light/dark card and terminal renders cover history;
  floating expanded detail leaves the current main quota unknown. Automated checks
  are not manual native UI, keyboard, Spaces or fresh-account Gatekeeper acceptance.
- Final CI artifact `11318037262` supplied the two manual assets.
  DMG SHA-256: `05416c94f9df834bcf8955ceff1b84c5cdf30a7ef3fb34fd6325b9e100901a92`.
  Checksum-file SHA-256: `b36b0f4be179a2e3384189a87f58b07b9d91049455ecbf8a56a706f4435739f7`.
  [Attestation](https://github.com/DEFY-AN94/codex94/attestations/52662320) was verified for the frozen source and main workflow.
  Annotated tag object `3dcb2d3aa5dee3da5040b563d648b3ae5f95d756` peels to the release source.
- [Public v4.1.2 Release](https://github.com/DEFY-AN94/codex94/releases/tag/v4.1.2), ID `403257203`,
  was verified as public, stable and latest. Draft and public asset downloads
  matched final CI bytes. Public ZIP and TAR matched the frozen source's
  175 tracked blobs and executable modes.
- The final CI App was installed and its startup verified. Installed executable
  SHA-256: `fa0aedc77ce90cc88c72f3f9e773c7f04f190c35d0dc7b61d6627a35e5368af9`; the installed bundle matches CI.
  This is separate from the local candidate and its observation record above.
  Distribution remains an unsigned, unnotarized DMG with an ad-hoc signed inner App;
  attestation does not establish Apple trust. No automatic installation was added.
  The previous App was preserved for rollback. No quarantine was removed; none
  was present on the installed App. Fresh-account first-launch Gatekeeper
  acceptance remains unverified.

### 4.1.3 shared quota meter release — 2026-10-07

- Version/build: `4.1.3 (27)`. [PR #53](https://github.com/DEFY-AN94/codex94/pull/53).
  Release source: `a1eb34d30b36e31365817c77f90dfda4f96e4a8d`; tree `4e5621a3f016cbd203445f3095ec35cbc76d7eb9`.
  PR head `d5c2903fa4e0011313df7e1e93eebc36a3d6da80` and tested merge `584c24a22167d1d1312b3b36e763909a7fb0eebc`
  are bound to the reviewed evidence; the tested merge and release have the same tree.
- Local full gate: **582 tests executed, 1 existing hosted-focus skip,
  0 failures**, with Universal build and package checks. A skip is not a pass.
  Local executable SHA-256: `b74a2b6084c757f077f18c807f1a0244fa8911cc895f5b56db07b72618a1b2de`.
  Local DMG SHA-256: `a10b99c36eca621fc3e4444745a4cf0f99626569789f492164d58a1681000bc1`.
  These are local validation artifacts, not the public release bytes.
- PR [CI 37474226344](https://github.com/DEFY-AN94/codex94/actions/runs/37474226344) and
  [CodeQL 37474186049](https://github.com/DEFY-AN94/codex94/actions/runs/37474186049) passed.
  Final-main [CI 37477924191](https://github.com/DEFY-AN94/codex94/actions/runs/37477924191) and
  [CodeQL 37477923781](https://github.com/DEFY-AN94/codex94/actions/runs/37477923781) passed,
  including all five UI scenarios and main-only DMG attestation.
- Local candidate observation: 610 seconds, 2 successful
  Codex background reads, 0 failures and 0 Claude CLI read starts.
  The CLI preference was off before and after. This records background behavior,
  not manual native interaction or a cloud-usage comparison.
- The shared `QuotaMeterRow` change is presentation-only. Synthetic checks cover
  bilingual/theme geometry, precise percentages, long names and the unchanged
  original time of historical reports. Dashboard history keeps its text layout;
  native rings, Auto selection and notifications still exclude historical data.
  Existing test methods were extended; no new test count is inferred from them.
- Automated checks are not manual native UI, keyboard, Spaces or fresh-account
  Gatekeeper acceptance. No live `/usage` validation is claimed; the optional
  CLI reader stays default-off and OAuth work remains paused.
- Final CI artifact `11419738051` supplied the two manual assets.
  DMG SHA-256: `4528c745cff87bcad6af4ae717297273f2b71f1520aaac5a06332389230a20c2`.
  Checksum-file SHA-256: `c3f5424f86dbf58f06322737f54ece45330676e9c798d003bc7f61d025f5fd27`.
  [Attestation](https://github.com/DEFY-AN94/codex94/attestations/53209179) was verified for the frozen source and main workflow.
  Annotated tag object `ddf6488ed1f09be7ba127665ad0e615e9e1d6be9` peels to the release source.
- [Public v4.1.3 Release](https://github.com/DEFY-AN94/codex94/releases/tag/v4.1.3), ID `404845580`,
  published `2026-10-06T14:53:53Z`, was verified as public, stable and latest.
  Draft and public asset downloads matched final CI bytes. Public ZIP and TAR
  matched the frozen source's 175 tracked blobs and executable modes.
- The final CI App was installed and its startup verified. Installed executable
  SHA-256: `ff48901c2df031dd3986968b571bd4c74e44331858151d79b64cd57207f42a59`; the installed bundle matches CI.
  This is separate from the local candidate and any observation record above.
  Distribution remains an unsigned, unnotarized DMG with an ad-hoc signed inner App;
  attestation does not establish Apple trust. No automatic installation was added.
  The previous App was preserved for rollback. No quarantine was removed; none
  was present on the installed App. Fresh-account first-launch Gatekeeper
  acceptance remains unverified.

### 4.1.4 menu history and single-read release — 2026-10-07

- Version/build: `4.1.4 (28)`. [PR #55](https://github.com/DEFY-AN94/codex94/pull/55).
  Release source: `bd6eed21806f4d710992ae1628c2bc31fd4dd380`; tree `c11d6e5a54395e35f8238b2a11471367278f29a8`.
  PR head `50358d914ea7ee0e5121c1624c951fabfb59a412` and tested merge `3e386737554e944bea33b1178695bc79ed72db29`
  are bound to the reviewed evidence; the tested merge and release have the same tree.
- Local full gate: **594 tests executed, 1 existing hosted-focus skip,
  0 failures**, with Universal build and package checks. A skip is not a pass.
  Focused verification passed 153 tests with zero failures.
  Latest local verification executable SHA-256: `b8cb51a99d6d814d761bdb2e7d2771040bc33a035a5bb29f5ae165260b162aa6`.
  Latest local verification DMG SHA-256: `c70bd72a8e8d584c881724033b3c076b6d1f99060a78c8eb521d60d5db1a12b3`.
  These are local validation artifacts, not the public release bytes; they do
  not inherit the initial candidate's observation or CLI-harness evidence below.
- PR [CI 37505828108](https://github.com/DEFY-AN94/codex94/actions/runs/37505828108) and
  [CodeQL 37505822967](https://github.com/DEFY-AN94/codex94/actions/runs/37505822967) passed.
  Final-main [CI 37509015940](https://github.com/DEFY-AN94/codex94/actions/runs/37509015940) and
  [CodeQL 37509015141](https://github.com/DEFY-AN94/codex94/actions/runs/37509015141) passed,
  including all five UI scenarios and main-only DMG attestation.
- Historical native rendering uses `MenuBarQuotaDisplay`, separate from current
  snapshots, notification policy and reset scheduling. Historical Auto chooses
  shared weekly before five-hour; manual zero and missing selections retain their
  meaning. Legacy dual-window metrics stay current-only.
- Dashboard Display is the single quota-picker entry. Menu and Services share
  the warned one-time CLI action. Retirement blocks a new client until shutdown
  and the old fetch both finish; manual repeated clicks are not queued or retried.
  Claude menu age is a separate line based on the accepted report's original time.
  Only its five-hour countdown text is hidden; absolute reset time/data and the
  Dashboard presentation remain. Synthetic UI and delayed-cleanup tests cover
  these paths; they do not establish manual native interaction or Gatekeeper acceptance.
- Real CLI budget: 1 of 2 authorized attempts started; failed starts
  and timeouts count toward this cap.
  Source scope: 5c80586 production reader before the accessibility-identifier-only follow-up; unchanged reader on 50358d9; not a Store/UI click test.
  Attempt 1 (production-client harness): fetch success; validation passed;
  owned-process cleanup verified exited; trace valid.
  fetch calls: 1; version processes: 1; usage-session processes: 1.
  The recorded live CLI validation passed within the scope above.
  A production-client harness is not a Store/UI human-click acceptance test.
  Its result is bound only to the recorded source scope, not to a later
  local App or final installed executable hash.
  Neither a successful report nor cleanup proves zero Token or subscription
  quota consumption. No live result is substituted for the synthetic Store/UI checks.
- Initial local candidate observation: 610 seconds, 2 successful
  Codex background reads, 0 failures and 0 Claude CLI read starts.
  Observation scope: 5c80586 candidate before accessibility-identifier-only follow-up; reader and scheduler unchanged.
  Observed initial App executable SHA-256: `8e3d5d851ac9447ca813b676adb47703c6f1c76bc0116c5cb340fce6f14d64da`.
  Initial local DMG SHA-256: `016a229ee1e59f924cd38286649f548caf1ed7eecdda6683bc1fad1d86ff5d3e`.
  This is not a 610-second observation of the later accessibility
  follow-up App or the final CI executable.
  Automatic CLI was off before and after. These counts describe the candidate
  App observation separately from the explicit CLI attempts above.
  Additional popover reads during that observation: 1.
- Final CI artifact `11435815568` supplied the two manual assets.
  DMG SHA-256: `182ca01c2efa1b8412d31f2c0e67866036d88df5c3591b89d24112ae77a70c46`.
  Checksum-file SHA-256: `5afeb772cd6f54319d2651fb7de63f17280ced184b86cc4f6a1fd1703a5b18eb`.
  [Attestation](https://github.com/DEFY-AN94/codex94/attestations/53289771) was verified for the frozen source and main workflow.
  Annotated tag object `5f48d0cdbe6f6fe4da7388c917dc8e3d71bf2b57` peels to the release source.
- [Public v4.1.4 Release](https://github.com/DEFY-AN94/codex94/releases/tag/v4.1.4), ID `405033167`,
  published `2026-10-06T18:40:50Z`, was verified as public, stable and latest.
  Draft and public asset downloads matched final CI bytes. Public ZIP and TAR
  matched the frozen source's 177 tracked blobs and executable modes.
- The final CI App was installed and its startup verified. Installed executable
  SHA-256: `17c7e37382d42eaf1b16b1238cc5f15199433ea8787fcc61b388bf144c98c18e`; the installed bundle matches CI.
  This is separate from the local candidate and any observation record above.
  No ten-minute observation or live CLI run is inferred for this final CI hash.
  Distribution remains an unsigned, unnotarized DMG with an ad-hoc signed inner App;
  attestation does not establish Apple trust. No automatic installation was added.
  OAuth remains paused and automatic CLI reading remains default-off.

### 4.1.5 final acceptance — 2026-10-18

- [PR #64](https://github.com/DEFY-AN94/codex94/pull/64) fixed the provider
  popover's shrinking viewport and added current/cached model-limit meters in
  the popover and Dashboard. The maintainer accepted the installed candidate's
  appearance and explicitly requested continuation through merge, tag and full
  GitHub Release publication with a DMG and checksum.
- The frozen release commit is
  `fe7f3fde0b50b0129c7774169d41afd8a76f9696`, tree
  `10271bc4ff561e4a02bfb5f58b1ffa05a3ff8b3b`. Annotated tag `v4.1.5` has object
  `c98421649f9e173b79bd42ad5154de3256aaa3bd` and peels to that commit. A fresh
  shallow tag clone confirmed the commit and `4.1.5 (29)` metadata; it was not
  used to claim a complete-history security scan. Public ZIP and TAR source
  archives each matched all 186 tracked files in the frozen tree.
- The release also carries PR #61's Dashboard history meters, PR #60's Codex
  preparation and product guide, PR #59's complete-history scan guard, and
  PRs #57/#58's separate Claude Code cloud guidance and SessionStart hook.
  The Claude hook attempts history completion only with `CLAUDE_CODE_REMOTE=true`;
  it is independent of Codex session preparation and does not run in the App.
- Local validation recorded 53 focused provider/layout tests and the full
  release gate: 597 tests, 1 existing hosted-focus skip, 0 failures, plus the
  Universal App and DMG checks. The menu-height regression exercised growth
  and shrinkage in the same popover, and the Claude-only case covered 16 to 1
  model limits. The model-meter image check covers both languages/themes and
  terminal/card styles; restoring the old text-only row made all eight variants
  fail. Its final native-tint adjustment changed tests only.
- Final PR head `cd59dc429df98b48d8f545f7b7f42c51230d6c0f` was tested as merge
  `e1cccf105c24391ec877b175e6e15ab2435e0524`, with the same tree as the release.
  [PR CI](https://github.com/DEFY-AN94/codex94/actions/runs/39053814740)
  passed the release gate and all five UI scenarios; the main-only attestation
  job was intentionally skipped on the PR.
  [PR CodeQL](https://github.com/DEFY-AN94/codex94/actions/runs/39053812010)
  passed Actions, Python, Swift and its aggregate check with no findings.
- The exact release commit's
  [main CI](https://github.com/DEFY-AN94/codex94/actions/runs/39055537272)
  passed the test/package gate, all five UI scenarios and DMG attestation.
  The Xcode 16.4 suite recorded 597 tests, 1 existing hosted-focus skip and
  0 failures. [Main CodeQL](https://github.com/DEFY-AN94/codex94/actions/runs/39055537245)
  passed Actions, Python and Swift; their exact-commit main analyses each had
  zero results and empty error/warning fields, with no open main alerts.
  Runner-capacity and Ubuntu-image notices were informational.
- All five final-main UI artifact summaries and 13 representative screenshots
  were reviewed without blocking layout/privacy findings. The preceding PR
  review covered 19 representative screenshots. Existing coverage limits
  remain: recovery diagnostics copy has click-functional evidence but pending
  keyboard/AXPress/tooltip coverage; native Spaces/fullscreen and some provider
  keyboard paths are not established. Usage save/copy dialogs were opened and
  cancelled, without exercising real exports or the general pasteboard.
- The two release assets came from main CI artifact
  `codex94-dmg-fe7f3fde0b50b0129c7774169d41afd8a76f9696` (artifact ID
  `12108334813`), not a local rebuild. The DMG SHA-256 is
  `9dfbd4582a41ac43d1d3e73fef61bc468439e6b8f982b6bea581b97a6831b92f`;
  the checksum-file SHA-256 is
  `d8a1615648545fefbce740a18b876ceb905ac89c762d816611b5b30f06159701`.
  Strict verification of [attestation 56988695](https://github.com/DEFY-AN94/codex94/attestations/56988695)
  bound the DMG to this repository's `ci.yml`, `refs/heads/main` and the frozen
  source commit. This is provenance evidence, not Apple trust approval.
- The final CI App was copied to `/Applications/Codex94.app` without
  re-signing, after retaining the previous candidate as a recoverable backup.
  Recursive content comparison, both architecture signatures, `4.1.5 (29)`
  metadata and launch at the installed path passed. Its executable SHA-256 is
  `8ba85eee675b2558bfb6f88497523d0d17d2f2d3eb9dc57e77fa674c006e8d71`.
  Changed behavior had maintainer acceptance on the candidate; this final
  installation provides exact-byte and launch evidence. The installed bundle
  had no quarantine attribute, so first-launch Gatekeeper/Open Anyway acceptance
  is not proven. No quarantine, Gatekeeper or Login Items setting was changed.
- [Release v4.1.5](https://github.com/DEFY-AN94/codex94/releases/tag/v4.1.5)
  (ID `415984104`) was published from the verified Draft at
  `2026-10-17T18:20:54Z`, or `2026-10-18 05:20:54` in Australia/Melbourne,
  and verified as Latest, public and not a prerelease. Exactly two manual
  assets are present: the
  [DMG](https://github.com/DEFY-AN94/codex94/releases/download/v4.1.5/Codex94-4.1.5-macos-universal-unnotarized.dmg)
  (asset `651225058`, 3,803,851 bytes) and
  [checksum](https://github.com/DEFY-AN94/codex94/releases/download/v4.1.5/Codex94-4.1.5-SHA256SUMS.txt)
  (asset `651225059`, 112 bytes). Draft and public redownloads matched each
  GitHub API `sha256:` digest and the final-main bytes. Public package checks
  reconfirmed the two-item mounted payload, Universal architecture, ad-hoc
  Hardened Runtime App signature, unsigned/unnotarized DMG and provenance.
- The later documentation follow-up advances current stable links and records
  publication only. It does not move `v4.1.5`, change App/build inputs or
  regenerate release assets. Immutable Releases is not enabled; the existing
  manual no-replacement policy continues to apply.

### 4.1.6 release verification — 2026-10-18

- [PR #66](https://github.com/DEFY-AN94/codex94/pull/66) adds the persisted,
  default-off Fable switch in Claude's popover. Dashboard retains all reported
  model limits; the popover defaults to shared five-hour/Weekly rows for current,
  cached and historical reports. It changes no quota source, native Auto/manual
  selection, refresh schedule or quota-cache schema. Work began only after the
  predecessor task completed and v4.1.5's public release and assets were verified.
  User authorization for this task covered Ready/merge after green CI and
  publication of the tag and release; installation and Open Anyway were outside
  scope.
- PR #66 merged at `2026-10-17T20:26:04Z`. The frozen release commit is
  `deddba6242440cd668bf218d8babd0e64dddfdf0`, tree
  `e5dda76907cc2a0c1357fc1cd9182eb9b7e90fba`. Final PR head
  `2bf49800509a7f425119ab27df045e5314cd9731` was tested as merge
  `e46df8ff5f79e1dcc34ca13e167555481a9a4496`; the reviewed head and frozen
  release have the same tree. Annotated tag `v4.1.6` has object
  `a06a2967e254212ba933e44b0cb38dbac8a3ea50`; the public annotated tag peels exactly to the frozen commit and tree above.
- The corrected local release gate passed on Xcode 27.1: 600 tests, 1 existing
  hosted-focus skip and 0 failures, plus script, Universal App and DMG checks.
  The UI test bundle passed `build-for-testing`; that is compile-only evidence.
  The initial Documents-based run encountered Finder metadata that prevented
  re-signing the isolated bridge fixture. That failed attempt was not counted
  as a passing gate; validation used a fresh temporary clone and tracked-source
  patch without copying build products or changing the installed App.
  The corrected local source tree matched the reviewed head. Its local DMG
  was 3,731,576 bytes, SHA-256
  `5c6288679c9cdbdc378e1ff9739ee9fb799bce2a48ac1112880d6d0ee14016cd`;
  its 112-byte checksum file had SHA-256
  `353a09be38717e080d1813179cf74070cef2c80c1339bd41e15e8165edef30ec`.
  These are local validation artifacts, not the public release assets.
- [Final PR CI](https://github.com/DEFY-AN94/codex94/actions/runs/39064714009)
  passed the release gate and all five UI scenarios. The Xcode 16.4 suite
  recorded 600 tests, 1 existing hosted-focus skip and 0 failures; main-only
  attestation was intentionally skipped on the PR.
  [Final PR CodeQL](https://github.com/DEFY-AN94/codex94/actions/runs/39064710094)
  passed its applicable Actions, Python, Swift and aggregate checks.
- PR visual review covered 51 PNGs: Providers 13, Display 14, Usage 9,
  Floating 6 and Recovery 9. Providers exercised 16 real switch clicks across
  combined/Claude-only current/history paths in the same open popover, with
  strict Boolean persistence and unchanged request counts, caches and native
  identifiers. Clean history and Dashboard captures supplement current views;
  transient tooltips obscure some metadata/footer content, and the current
  Claude tooltip is clipped. These visual limits are retained in the evidence.
  Recovery provides instrumented click-functional evidence only: its seven
  keyboard-focus captures were identical and `activationVerified=false`, with
  no AX trust/full keyboard access, so keyboard/AXPress/tooltip acceptance is
  not established. Usage custom-date editing and actual export save/copy were
  not tested. Floating Spaces/fullscreen behavior and keyboard focus were not
  tested. These limitations are not converted into passing native acceptance.
- The exact frozen release commit's
  [main CI](https://github.com/DEFY-AN94/codex94/actions/runs/39066691547):
  passed the test/package gate, all five UI smokes and the DMG attestation job. The suite recorded 600 tests, 1 existing hosted-focus skip and 0 failures on Xcode 16.4.
  [Main CodeQL](https://github.com/DEFY-AN94/codex94/actions/runs/39066691559):
  Actions, Python and Swift analyses all passed. No separate aggregate CodeQL check is attached to the main commit; all ten attached checks (seven CI and three CodeQL) succeeded.
  Final-main UI artifact/visual review: all 51 fresh PNGs were reviewed (Providers 13, Display 14, Usage 9, Floating 6, Recovery 9), with no blocking layout/privacy findings. All completion/isolation reports match the frozen commit. Providers again passed 16 real switch clicks and same-window assertions. The specific synthetic/manual acceptance limits above still apply.
- The release assets use final-main CI artifact
  `codex94-dmg-deddba6242440cd668bf218d8babd0e64dddfdf0`, artifact ID
  `12113686753`, run attempt `1`, rather than a local
  rebuild. DMG SHA-256: `9a55eb0b26840b7fd5b782405d647e5669f5e4f6b07b5236eff63cb09be0b141`; checksum-file SHA-256:
  `1d116b2129bb7db02d1a8a07955204e3d58d6ddb6b462611a2ec68488bc997ef`. Package verification for `4.1.6 (30)`:
  passed for the CI, redownloaded draft and anonymous public assets. Read-only verification confirmed exactly Codex94.app plus the /Applications shortcut, arm64/x86_64, macOS 14 minimum, an unsigned/unnotarized DMG, and strict ad-hoc Hardened Runtime App integrity without Team ID or entitlements. The verification mounts and temporary directories were removed.
- Strict [attestation verification](https://github.com/DEFY-AN94/codex94/attestations/57012295):
  passed for the exact DMG digest, GitHub-hosted runner and final-main run 39066691547, attempt 1. The expected binding is
  `DEFY-AN94/codex94/.github/workflows/ci.yml`, `refs/heads/main`, source commit
  `deddba6242440cd668bf218d8babd0e64dddfdf0`, with
  `--deny-self-hosted-runners`. Attestation is provenance, not Apple signing,
  notarization, malware review or Gatekeeper approval.
- [Release v4.1.6](https://github.com/DEFY-AN94/codex94/releases/tag/v4.1.6),
  ID `416053306`, was published at `2026-10-17T20:57:26Z`, or
  `2026-10-18 07:57:26 AEDT` in Australia/Melbourne.
  Public status and observation time: anonymous APIs confirmed Latest, public, non-draft and non-prerelease; the complete package/source/provenance audit was verified at 2026-10-17T21:02:34.883364+00:00.
  Exactly two manual assets were verified:
  [DMG](https://github.com/DEFY-AN94/codex94/releases/download/v4.1.6/Codex94-4.1.6-macos-universal-unnotarized.dmg)
  (asset `651575712`, `3815134` bytes) and
  [checksum](https://github.com/DEFY-AN94/codex94/releases/download/v4.1.6/Codex94-4.1.6-SHA256SUMS.txt)
  (asset `651575713`, `112` bytes).
  Public downloads, API digests, checksum and final-main byte comparison:
  all passed. Both uploaded-state assets match their API SHA-256 digests and sizes, the one-line checksum, and the exact final-main CI bytes. The checksum file is not a separately attested subject.
- Public source ZIP SHA-256: `e36652f92bed8192d811acd63ed9436bacf4fb05568341de4df848a29e4202c3`; TAR.GZ SHA-256:
  `ef27de723b5465dc22d3eaa9e3ad48003049b83a8fcd5ca2fb5039a42c4612e2`. Exact frozen-tree file/content/mode verification:
  both passed without extraction: 186 tracked files, 6 executables and 0 symlinks, with exact paths, contents and executable modes. Tree-manifest SHA-256: `c355cfa2b11616003c447ce4706f54f31e01219790ec28bcbe13b7a0005fdc5b`.
- Manual installation, installed-App replacement, Gatekeeper/Open Anyway,
  real Login Items and real-account acceptance were not performed for this
  release. Package/provenance checks and synthetic CI evidence do not establish
  those outcomes. No quarantine, Gatekeeper or Login Items settings were changed.
- This documentation follow-up advances stable download/source links and
  records verification only. It does not move `v4.1.6`, alter App/build inputs
  or regenerate the release assets. Previous release records and historical
  screenshots retain their original provenance.

### 4.1.7 final acceptance — 2026-10-18

- [Issue #68](https://github.com/DEFY-AN94/codex94/issues/68) records the Claude
  CLI timeout and the synthetic continuous-redraw reproduction.
  [PR #69](https://github.com/DEFY-AN94/codex94/pull/69) was marked Ready after
  its checks passed and merged at `2026-10-18T07:27:33Z`, closing the issue.
  The maintainer requested the Issue, PR, green checks, merge, tag and full
  GitHub Release publication with updated release notes.
- The frozen release commit is
  `0ec67e917ea9a96ddee993d280fcc377a93bdc0c`, tree
  `9ddf23b13493b3299dcbb937595c91da26e85c4e`. PR head
  `779b86273d761efe8ee9c9f9099838ef0a2286d1` was tested as merge
  `0c62c7e3d0e7838c6fa48c8844e05e8ca9a01dd6`; all three trees match.
  Annotated tag `v4.1.7` has object
  `06f7c3959c2a2e4b3d85308e4c2b744320d29ba2` and peels to the frozen commit.
  A fresh shallow tag clone confirmed source, tree and `4.1.7 (31)` metadata;
  it was not used to claim a complete-history security scan.
- The old reader failed both valid continuous-redraw regressions while the
  refreshing-panel and unknown-startup protections passed. The corrected
  reader passed 44 focused backend tests and the full local gate on Xcode
  27.1: 607 tests, 1 existing hosted-focus skip, 0 failures, plus script,
  security, Universal App and DMG checks. New tests also cover incomplete
  UTF-8/control sequences, synchronized redraws, exact single-command input,
  bounded final diagnostics and complete process-group cleanup.
- The maintainer accepted the installed local candidate after a successful
  manual CLI retry. Its executable SHA-256 is
  `4106daf189f26ed9ad50281d6b8ee321f5a958505f8af33e0f3f2732c170ed4b`.
  At `2026-10-18 17:58:08` Australia/Melbourne, the payload-free diagnostic
  recorded `completed/success`, `usage_sent=true`, `terminal_received=true`
  and 3357 ms; the Store completion was 3379 ms. The agent did not initiate
  another real Claude CLI read. This acceptance is specific to that candidate;
  it does not guarantee future network availability or zero quota consumption.
- [PR CI](https://github.com/DEFY-AN94/codex94/actions/runs/39106250759)
  passed the release gate and all five UI smokes on Xcode 16.4 with
  607 tests, 1 existing hosted-focus skip and 0 failures. Ten actual screenshots
  covering all scenarios were reviewed without blocking findings. The main-only
  attestation job was intentionally skipped on the PR.
  [PR CodeQL](https://github.com/DEFY-AN94/codex94/actions/runs/39106249558)
  passed Actions, Python, Swift and its aggregate check. The three exact-head
  analyses had zero results and empty error/warning fields, with no open alerts.
- The frozen commit's
  [main CI](https://github.com/DEFY-AN94/codex94/actions/runs/39107733851)
  passed test/package, all five UI smokes and Attest DMG. The suite recorded
  607 tests, 1 existing hosted-focus skip and 0 failures. All five UI completion
  and isolation records match the frozen source and `4.1.7 (31)`; twelve fresh
  screenshots were reviewed without blocking visual/privacy findings.
  [Main CodeQL](https://github.com/DEFY-AN94/codex94/actions/runs/39107733885)
  passed Actions, Python and Swift; all three exact-commit analyses had zero
  results, empty error/warning fields and no open main alerts. All ten attached
  main checks succeeded. CodeQL job annotations were only runner notices.
- Existing acceptance limits remain: Recovery provides diagnostic-copy click
  evidence while keyboard/AXPress/tooltip coverage is pending; some provider
  and floating keyboard/Spaces/fullscreen paths are not established. Usage
  actual save/copy and date-field editing were not exercised. These synthetic
  UI checks do not establish live provider-account quota correctness.
- The final assets came from main CI artifact
  `codex94-dmg-0ec67e917ea9a96ddee993d280fcc377a93bdc0c` (ID `12129775443`).
  DMG SHA-256:
  `15c18ed74015c8697e058a4b279ceeebb03c11540709dd617a5bbebcc7278884`;
  checksum-file SHA-256:
  `6830b0e5736f4ca65c17d9425fc9db3bc43bcab35ece63935fb39aeec7e862e0`.
  CI, Draft and public copies passed package verification: exactly the App and
  literal Applications shortcut, arm64/x86_64, `4.1.7 (31)`, macOS 14 minimum,
  strict ad-hoc Hardened Runtime App signature with no Team ID or entitlements,
  and an unsigned/unnotarized DMG. No locally rebuilt package replaced CI bytes.
- Strict [attestation verification](https://github.com/DEFY-AN94/codex94/attestations/57092052)
  passed for the exact DMG digest, this repository's `ci.yml`, `refs/heads/main`,
  the frozen source commit and a GitHub-hosted runner, with self-hosted runners
  denied. This proves provenance, not Apple trust, notarization or a malware
  review. The checksum file is not a separately attested subject.
- The exact App from the verified Draft DMG was installed at
  `/Applications/Codex94.app` without re-signing, after retaining the accepted
  local candidate as a recoverable backup. Its executable SHA-256 is
  `fb1afeb2dc615d704870d118ebb5d4071294a1c1cc1fc760bfcd4e001f34fab1`.
  Content comparison before/after launch, version/build, signatures and running
  executable path passed. Automatic Claude CLI remained off. Mounted and
  installed bundle quarantine attributes were absent, so first-launch
  Gatekeeper/Open Anyway acceptance is not proven. No quarantine, Gatekeeper
  or Login Items settings were changed and no extra real CLI read was invoked.
- [Release v4.1.7](https://github.com/DEFY-AN94/codex94/releases/tag/v4.1.7)
  (ID `416313944`) was published from the verified Draft at
  `2026-10-18T08:00:16Z`, or `2026-10-18 19:00:16` Australia/Melbourne.
  It is public, Latest and not a prerelease, with exactly two manual assets:
  the [DMG](https://github.com/DEFY-AN94/codex94/releases/download/v4.1.7/Codex94-4.1.7-macos-universal-unnotarized.dmg)
  (asset `652867676`, 3,823,028 bytes) and the
  [checksum](https://github.com/DEFY-AN94/codex94/releases/download/v4.1.7/Codex94-4.1.7-SHA256SUMS.txt)
  (asset `652867673`, 112 bytes). Draft/public re-downloads matched both API
  digests and the verified final-main hashes. Public ZIP/TAR source downloads
  each matched all 186 tracked files, contents and executable modes in the
  frozen tree; the remote annotated tag remained unchanged.
- Subsequent publication documentation updates stable links and records only.
  They do not move `v4.1.7`, change App/build inputs or regenerate assets.
  Immutable Releases is not enabled; the manual no-replacement policy remains.


### 4.2.0 release verification — 2026-11-14

- [PR #72](https://github.com/DEFY-AN94/codex94/pull/72) added Claude source-health
  presentation, passive-only local rereading, completed-read diagnostics and
  synthetic CLI compatibility/lifecycle regressions. It includes the merged,
  never-separately-published 4.1.8 configuration, installation, notification,
  cancellation and retry fixes. Issue #73 remains unfixed.
- Final reviewed PR head: `f00c899967b51b274b6b3a65518f24bd0b79001e`; tested PR merge: `cd7af28274fc2bdbe47663aecc70b6ac6fa44129`.
  Frozen release commit: `c13f886151b5932518352a3b92caafb71dbbf44f`; tree: `fe6639120455f46af9bc4295d1ef5bb01f109e98`.
  The annotated `v4.2.0` tag and both manual assets remain bound to that frozen
  commit. Documentation-only commits may advance main without moving the tag
  or regenerating the release assets.
- Final-main [CI run](https://github.com/DEFY-AN94/codex94/actions/runs/43430067162)
  and [CodeQL run](https://github.com/DEFY-AN94/codex94/actions/runs/43430067447)
  record the final revision's build/package, five required UI scenarios and
  Actions/Python/Swift analysis. Their observed outcomes, reviewed UI evidence
  and any skips or limits belong to the final acceptance record below; the
  earlier PR candidate's green checks are separate evidence.
- The maintainer accepted the installed 4.2.0 (33) PR candidate on 2026-11-13,
  bound to head `bb3945236e53b603f04f965d34e37e39e0fb4482`, tested merge
  `22bf6a9651fa08033a654537cca8c89ab3df0945`, tree
  `491dc7448984c4626e966cd6503f8d6593298402`, and executable SHA-256
  `b4ce84b050756357cbe99443107ec0d1e180cdfdd95fe0c4b4014f4ca7842d18`.
  The local and PR gates each executed 675 XCTest cases with one existing
  hosted-key-window skip and zero failures; 61 Python tests and 13 synthetic
  fixtures passed, and all 53 original UI PNGs were newly reviewed. This
  acceptance is not a new real-CLI, Gatekeeper or exhaustive keyboard test.
- Release preparation increased the Display CI job budget from 20 to 25 minutes
  after its assertions passed but the overall job timed out. Providers already
  had 25 minutes; the other UI scenarios kept 20. The queued Usage job never
  began testing. Neither cancelled job counts as a passing gate. App sources,
  test assertions, build scripts and the CLI's own deadlines were unchanged;
  the later CI workflow is not included in the accepted candidate's earlier
  178-input identity claim.
- Recovery's synthetic UI acceptance remains click-functional; keyboard
  activation, AX Press and localized tooltip acceptance are not promoted by
  this publication. Its read-only focus probe uses an instrumented AUT. The
  earlier 4.1.8 native observations retain their own candidate scope and do
  not establish new 4.2.0 desktop or provider compatibility.
- [Release v4.2.0](https://github.com/DEFY-AN94/codex94/releases/tag/v4.2.0)
  has two manual assets from the final-main distribution:
  [Universal DMG](https://github.com/DEFY-AN94/codex94/releases/download/v4.2.0/Codex94-4.2.0-macos-universal-unnotarized.dmg),
  SHA-256 `7f9b0db2772defa41f16c10999b260740731b26d38b05030e732c18ff358b01d`, and
  [checksum file](https://github.com/DEFY-AN94/codex94/releases/download/v4.2.0/Codex94-4.2.0-SHA256SUMS.txt),
  file SHA-256 `1ac66b4984b43e086df8819e747b31f575e7d2bf4a1e6242646c0bfe711454a1`. The checksum text records the DMG digest;
  its own file digest is separate. The DMG remains unsigned and unnotarized;
  the Universal App uses only ad-hoc signing with Hardened Runtime.
- [Artifact attestation](https://github.com/DEFY-AN94/codex94/attestations/67184868) binds the final DMG to this
  repository's `.github/workflows/ci.yml`, `refs/heads/main` and the frozen
  source commit. Verification denies self-hosted runners. Provenance is not
  Apple signing, notarization, malware review or Gatekeeper approval; the
  checksum file is not a separately attested subject.
- Final CI App executable SHA-256: `b4ce84b050756357cbe99443107ec0d1e180cdfdd95fe0c4b4014f4ca7842d18`.
  Final CI, package, installation, tag and publication verification:
  The final reviewed PR CI 43422778364 and CodeQL 43422770716 passed on the exact
  final PR revision: 675 tests, one existing skip, zero failures, five UI scenarios,
  and 53 reviewed PNGs (49 new reviews plus four exact-hash reuses). The final-main
  test and five UI jobs succeeded on producer attempt 1. Its Attest job waited
  1,579 seconds with no runner or started step; after all other jobs had finished,
  only that remaining wait was cancelled and the Attest job was rerun on attempt 2.
  The test/UI outputs and all six existing artifacts were retained unchanged.
  Attest job 131918651084 succeeded. The release-gating CI and original main CodeQL
  43430067447 passed; the latter's Actions/Python/Swift analyses reported zero
  results, errors or warnings, with no open main alerts. All final-main UI reports
  and 53 PNGs were verified: 52 new visual reviews and one exact-hash reuse.

  The final CI DMG passed the strict two-entry payload, 4.2.0 (33), arm64/x86_64,
  signature, Hardened Runtime and no-entitlement checks. Its entire App matched
  the accepted installed candidate across all 15 file/link/POSIX-mode entries;
  both signatures and the accepted executable hash were verified separately.
  The existing installation was retained, without a replacement, relaunch,
  provider CLI read or system-setting change. Timestamps, other extended
  attributes, ownership and ACLs were not compared. Quarantine was absent on both
  App bundles and was not modified; first-launch Gatekeeper acceptance remains
  unestablished. The candidate installation's recoverable 4.1.8 backup was retained.

  Annotated tag object `1f02e9fccac4d67a223131564f0c0e046280ac78` was narrowly pushed
  and its remote peeled commit verified as `c13f886151b5932518352a3b92caafb71dbbf44f`.
  A shallow tag clone verified only source identity and version metadata, not a
  full-history scan. The automatic source ZIP and TAR each matched the contents
  of all 214 tracked files in the frozen Git tree.

  Release ID `444284574` was published at `2026-11-13T13:58:53Z`, or
  `2026-11-14 00:58:53` Australia/Melbourne, and verified public, Latest and not a
  prerelease. It has exactly two manual assets: DMG `743825043` (3,921,749 bytes)
  and checksum `743825036` (112 bytes). Draft and unauthenticated public downloads
  matched both GitHub API digests and the final-main hashes recorded above.
  Both downloaded DMGs passed package and provenance verification against the
  repository, workflow, main ref, frozen source digest and hosted-runner policy.

  GitHub Advanced Security separately started a `Scheduled` dynamic scan,
  [run 43435814996](https://github.com/DEFY-AN94/codex94/actions/runs/43435814996),
  on the same unchanged commit after the release CodeQL run had passed. That
  extra scan was still pending at publication and was not counted as passed
  then. It later completed successfully with zero results, errors and warnings
  in all three analyses, and no open main alerts. It remains separate evidence
  from the completed release-gating runs above.
- [Issue #73](https://github.com/DEFY-AN94/codex94/issues/73) still tracks the
  existing Command-comma empty-Settings route. Use the menu-bar Dashboard
  action or the floating window's Dashboard button. No 4.1.8 Release is
  implied by its inherited changelog or retained preparation record.


### 4.3.0 release verification — 2026-11-15

- [PR #75](https://github.com/DEFY-AN94/codex94/pull/75) repaired application
  Settings/Command-comma routing ([#73](https://github.com/DEFY-AN94/codex94/issues/73)),
  added the bounded local bridge-activity record, unified the strict
  ten-minute Claude recent-report boundary and made automatic CLI reads
  conditional with shared spacing and cooldown.
  [PR #76](https://github.com/DEFY-AN94/codex94/pull/76) then set the release
  date and recorded local acceptance; it changed documentation only.
- PR #75 head: `7ee63a8df97d6211e69aa3330615c9c2d1390bc8`; tested merge:
  `1725f0174cf1202a07ff653553d7d4c77d886a04`; merged as
  `ccdbeb2bd0634736a40405cb408e387a313aedba` with tree
  `47a66c5ee4b33fa6fd649fade41986cc821d57e7`, equal to the tested tree.
  Frozen release commit: `fd991dff95a9595e96d0d2d615847b4fd4f40487`; tree:
  `98b99b76c2f1af4022487361876b7f7152807d72`. The annotated `v4.3.0` tag and both
  manual assets remain bound to that frozen commit. Documentation-only commits
  may advance main without moving the tag or regenerating the release assets.
- Final-main [CI run](https://github.com/DEFY-AN94/codex94/actions/runs/43607889126)
  succeeded on attempt 1: the release gate, all five UI scenarios and the
  attestation job. It executed 719 XCTest cases with one existing
  hosted-key-window skip and zero failures. The
  [CodeQL run](https://github.com/DEFY-AN94/codex94/actions/runs/43607889681)
  completed its Actions, Python and Swift analyses successfully. PR #76's own
  [CI run](https://github.com/DEFY-AN94/codex94/actions/runs/43600657495) and
  CodeQL run 43600656139 passed on its tested merge
  `c645203a0b94438528eb7e0997b5571380be7efd`; that PR run's UI captures were
  not separately reviewed.
- Final-main UI evidence: 53 PNGs and 45 JSON reports, the same file set as the
  reviewed PR #75 run. Every report's source revision equals the release commit.
  46 captures were viewed, six keyboard-focus captures are byte-identical to a
  viewed one, and one is an exact-hash reuse; no blocking layout or privacy
  finding. Eleven popover captures are 17 px taller than in the PR set because
  the synthetic far-future countdown reached two-digit hours and wrapped.
- Maintainer-local acceptance of the PR #75 candidate was reported complete on
  2026-11-14 with documented limits; see the
  [acceptance checklist](4.3.0-ACCEPTANCE.md) and
  [PR #75's record](https://github.com/DEFY-AN94/codex94/pull/75#issuecomment-6877150745).
  Partial and unexecuted items are not passes. Recovery's synthetic UI
  acceptance remains click-functional; keyboard activation, AX Press and
  localized tooltip acceptance are not promoted by this publication.
- [Release v4.3.0](https://github.com/DEFY-AN94/codex94/releases/tag/v4.3.0)
  has two manual assets from the final-main distribution:
  [Universal DMG](https://github.com/DEFY-AN94/codex94/releases/download/v4.3.0/Codex94-4.3.0-macos-universal-unnotarized.dmg),
  SHA-256 `f8618b4b67ca38c199ee564e1e2295c7754e506c34f9156e33020080c9f21d50`, and
  [checksum file](https://github.com/DEFY-AN94/codex94/releases/download/v4.3.0/Codex94-4.3.0-SHA256SUMS.txt),
  file SHA-256 `e4bdc80ebc07c3d84eeae0f8b668d219a49df0d57cdd69220198ead1229533b2`.
  The checksum text records the DMG digest; its own file digest is separate.
  The DMG remains unsigned and unnotarized; the Universal App uses only ad-hoc
  signing with Hardened Runtime.
- [Artifact attestation](https://github.com/DEFY-AN94/codex94/attestations/67561716)
  binds the final DMG to this repository's `.github/workflows/ci.yml`,
  `refs/heads/main` and the frozen source commit. Verification denies
  self-hosted runners. Provenance is not Apple signing, notarization, malware
  review or Gatekeeper approval; the checksum file is not a separately attested
  subject.
- Final CI App executable SHA-256:
  `089eb33e7385355ecaba77324283dd431b5684234e247d0616bf62a580e90871`.
  Final package, installation, tag and publication verification:
  The final CI DMG passed the strict two-entry payload, 4.3.0 (34),
  arm64/x86_64, signature, Hardened Runtime and no-entitlement checks. Its App
  is identical file for file to the PR #75 candidate used for local acceptance.

  With the maintainer's gate 6 authorization, the agent quit the running App,
  moved the installed 4.2.0 (33) bundle aside as a recoverable rollback copy and
  copied the App from the re-downloaded Draft DMG to `/Applications`. The
  installed bundle matched the DMG payload file for file and passed strict
  signature verification. It was opened from the installed path and observed
  for 60 seconds: one instance, no crash report and no error or fault log
  entries. The agent could not view the interface, and Login Items were not
  inspected. No password, quarantine, Gatekeeper or system setting was touched.
  Quarantine was absent on the download and the installed App, so first-launch
  Gatekeeper acceptance remains unestablished. No provider CLI read was
  triggered by the agent.

  Annotated tag object `23c88bee9aefb9c0b2b6b84b0639c8678d706c48` was narrowly
  pushed and its remote peeled commit verified as
  `fd991dff95a9595e96d0d2d615847b4fd4f40487`. A first push attempt failed
  locally without sending anything, because the documented refspec expanded
  incorrectly under zsh; section 4 now braces the variable. A shallow tag clone
  verified only source identity and version metadata, not a full-history scan.
  The automatic source ZIP and TAR each report the frozen commit ID; their
  file contents were not compared entry by entry.

  Release ID `445445950` was published at `2026-11-14T16:58:57Z`, or
  `2026-11-15 03:58:57` Australia/Melbourne, and verified public, Latest and
  not a prerelease. It has exactly two manual assets: DMG `748140458`
  (3,991,698 bytes) and checksum `748140456` (112 bytes). Draft and
  unauthenticated public downloads matched both GitHub API digests and the
  final-main hashes recorded above. Both downloaded DMGs passed package and
  provenance verification against the repository, workflow, main ref, frozen
  source digest and hosted-runner policy.
- Subsequent publication documentation updates stable links and records only.
  It does not move `v4.3.0`, change App/build inputs or regenerate assets.


### 4.3.1 release verification — 2026-11-18

- [PR #78](https://github.com/DEFY-AN94/codex94/pull/78) made new statusline
  connections require a stable install, fixed the install preview that could
  open as an empty sheet, stopped writing escaped slashes into the Claude
  Code settings file, bounded control-sequence parameters in the CLI screen
  replay, validated Codex app-server integers and moved the Codex quota cache
  read to the bounded local-file reader.
  [PR #80](https://github.com/DEFY-AN94/codex94/pull/80) then set the release
  date and recorded the merge; it changed documentation only.
- PR #78 head: `6f7f6135fbbe95247b063ca4d0ad0159404aab54`; tested merge:
  `35d869cb9c7527d126dceea52155875711a785e9`; merged as
  `8e1ffefb9cef10f335f8968ee6709da7b18e92a6` with tree
  `164fb99c5cbf5e7685d8ba90da60d812a1861e76`, equal to the tested tree.
  Frozen release commit: `bc17435e0492f6bc9ead8286dab7323236430a53`; tree:
  `aa6171d0bdb23c6f2958a6f715c0dd1922c8315f`. The annotated `v4.3.1` tag and both
  manual assets remain bound to that frozen commit. Documentation-only commits
  may advance main without moving the tag or regenerating the release assets.
- Final-main [CI run](https://github.com/DEFY-AN94/codex94/actions/runs/44089987074)
  succeeded on attempt 1: the release gate, all five UI scenarios and the
  attestation job. It executed 740 XCTest cases with one existing
  hosted-key-window skip and zero failures. The
  [CodeQL run](https://github.com/DEFY-AN94/codex94/actions/runs/44089986631)
  completed its Actions, Python and Swift analyses successfully. PR #80's own
  [CI run](https://github.com/DEFY-AN94/codex94/actions/runs/44048727500)
  passed on its tested merge `d08c190b28bccf845d736f9e932b3d4189f49511`, and
  CodeQL run 44048722192 passed on the PR head
  `9f8296ae30a9896d7d6c350ba2c95a32db15423b`, which has the same tree. That PR
  run's UI captures were not reviewed and its DMG artifact was not downloaded.
- Final-main UI evidence: 55 PNGs, 49 of them distinct, and 45 JSON reports,
  with the same file names as the second, third and fourth PR #78 runs. All
  43 reports that carry a source revision name the release commit; the two
  focus-observation reports carry none. An AI assistant read every file in
  two independent passes per scenario and found no privacy problem and no
  blocking layout problem, only cosmetic observations. The maintainer has not
  reviewed these captures.
- Maintainer-local acceptance of the PR #78 candidate was recorded as passed
  on 2026-11-17, at the maintainer's instruction, with documented limits; see
  the [candidate record](#431-candidate-scope--unreleased). It found one known
  issue, the language of the install preview sheet
  ([#79](https://github.com/DEFY-AN94/codex94/issues/79)), which 4.3.1 does not
  fix. Removing a connection from a stable location, the English App
  language, a real CLI read and any Gatekeeper flow were not exercised and
  are not promoted by this publication.
- [Release v4.3.1](https://github.com/DEFY-AN94/codex94/releases/tag/v4.3.1)
  has two manual assets from the final-main distribution:
  [Universal DMG](https://github.com/DEFY-AN94/codex94/releases/download/v4.3.1/Codex94-4.3.1-macos-universal-unnotarized.dmg),
  SHA-256 `add26983d44117b1d7ad77f2babc00a07033cb996f5abd61c8bc771d735fc318`, and
  [checksum file](https://github.com/DEFY-AN94/codex94/releases/download/v4.3.1/Codex94-4.3.1-SHA256SUMS.txt),
  file SHA-256 `645757afdde3a64d25329210733c30b4e4ee09d8e793949c24895f8fa5f178d5`.
  The checksum text records the DMG digest; its own file digest is separate.
  The DMG remains unsigned and unnotarized; the Universal App uses only ad-hoc
  signing with Hardened Runtime.
- [Artifact attestation](https://github.com/DEFY-AN94/codex94/attestations/68630981)
  binds the final DMG to this repository's `.github/workflows/ci.yml`,
  `refs/heads/main` and the frozen source commit. Verification denies
  self-hosted runners, and it fails when another source commit is named.
  Provenance is not Apple signing, notarization, malware review or Gatekeeper
  approval; the checksum file is not a separately attested subject.
- Final CI App executable SHA-256:
  `b49e4f12c620b1541b41b21ad0f7428ba7edcd1620032745ce0d2448b441db1f`.
  Final package, installation, tag and publication verification:
  The final CI DMG passed the strict two-entry payload, 4.3.1 (35),
  arm64/x86_64, signature, Hardened Runtime and no-entitlement checks. Its App
  is identical file for file to the PR #78 candidate used for local acceptance.

  With the maintainer's gate 6 authorization, the agent moved the installed
  4.3.0 (34) bundle to the Trash under a rollback name, where it stays
  recoverable until the Trash is emptied, and copied the App from the
  re-downloaded Draft DMG to `/Applications`. No Codex94 process was
  running at that time. The installed bundle matched the DMG payload file for
  file and passed strict signature verification. It was opened from the
  installed path on macOS 27.3 (26C5035r) and observed for about 65 seconds:
  one instance, no crash report and no child process. The unified log held
  nine error-level entries for the process in that time, all from the
  system's App Intents registration (subsystems `com.apple.appintents` and
  `com.apple.AppKit`), and no fault entry. The Claude Code settings file and
  the installation manifest did not change. The agent could not view the
  interface, and Login Items were not inspected. No password, quarantine,
  Gatekeeper or system setting was touched. Quarantine was absent on the
  download and the installed App, so first-launch Gatekeeper acceptance
  remains unestablished. No provider CLI read was triggered by the agent.

  Annotated tag object `c69aacfc5686f79b28c0b6e80b0ad2410844c758` was narrowly
  pushed and its remote peeled commit verified as
  `bc17435e0492f6bc9ead8286dab7323236430a53`. The Melbourne date was checked as
  2026-11-18 before tagging. A shallow tag clone verified only source identity
  and version metadata, not a full-history scan. The automatic source ZIP and
  TAR each report the frozen commit ID; their file contents were not compared
  entry by entry.

  Release ID `449338092` was published at `2026-11-17T23:49:48Z`, or
  `2026-11-18 10:49:48` Australia/Melbourne, and verified public, Latest and
  not a prerelease. It has exactly two manual assets: DMG `761105120`
  (3,993,200 bytes) and checksum `761105117` (112 bytes). Draft and
  unauthenticated public downloads matched both GitHub API digests and the
  final-main hashes recorded above. Both downloaded DMGs passed package and
  provenance verification against the repository, workflow, main ref, frozen
  source digest and hosted-runner policy.
- Subsequent publication documentation updates stable links and records only.
  It does not move `v4.3.1`, change App/build inputs or regenerate assets.

### 4.3.2 release verification — 2026-12-29

[Release v4.3.2](https://github.com/DEFY-AN94/codex94/releases/tag/v4.3.2) was published as
Latest at `2026-12-29T05:40:57Z` (`2026-12-29 16:40:57` Australia/Melbourne).
The GitHub Latest API returned the same release ID `501918313` as the verified draft.
The public Latest link resolved to this tag. Both draft and prerelease flags
are false. The App's update parser rejected the draft, then recognized the
public version as an upgrade from 4.3.1 and resolved the Universal DMG link.

#### Source and checks

- [PR #83](https://github.com/DEFY-AN94/codex94/pull/83) dated the changelog after
  [#82](https://github.com/DEFY-AN94/codex94/pull/82). The change was documentation only.
  Its head `9f0098552be6c5d48845c0194e8f416b76a76377`,
  [tested merge](https://github.com/DEFY-AN94/codex94/actions/runs/52380789349) `caeb33a096363c4a3b855a7118aaa4e649c1efd4`
  and release commit `5cfb4ae67fd5cfb7f0b01c9dee2c4e5fef5ee336`
  all have tree `4ad95a9bc9cdd1a29eb19b1a383b47d6ae8389a0`.
- [Main CI](https://github.com/DEFY-AN94/codex94/actions/runs/52438686014) succeeded on
  attempt 3 after retries for hosted Mac capacity. The
  [release gate](https://github.com/DEFY-AN94/codex94/actions/runs/52438686014/job/162223368705)
  ran 780 XCTest cases with 779 passes, one existing hosted key-window
  skip and zero failures. All five synthetic UI scenarios and the
  [DMG attestation job](https://github.com/DEFY-AN94/codex94/actions/runs/52438686014/job/162227397985)
  passed. The package came from the two-file main artifact
  `18111746178`.
- The assistant inspected 55 synthetic PNGs (49 distinct) and 45 JSON reports.
  All 43 recorded revisions matched the release commit. The 38 recorded
  binary hashes were consistent within their scenarios. No blocking layout
  issue or visible private data was found. Recovery used an instrumented App.
  Keyboard focus and VoiceOver remain outside this evidence. See the
  [scoped local acceptance](4.3.2-ACCEPTANCE.md) for live quota testing.

**Swift CodeQL exception.** GitHub
[cancelled the main Swift job](https://github.com/DEFY-AN94/codex94/actions/runs/52438685017/job/162216027994)
before it started because no hosted Mac was available. GitHub declined
the managed workflow retries. The maintainer accepted the
[successful Swift analysis on PR #83](https://github.com/DEFY-AN94/codex94/actions/runs/52380786121/job/162020485869)
for this job alone because the two commits have the identical Git tree
recorded above. The main Swift job remains cancelled. The Actions and
Python analyses succeeded on the release commit.

#### Tag and public downloads

Annotated tag object `f24b3f34e63020afb2adf3f61efb8c98e8b5bd7f` was pushed
individually. The remote tag and a fresh tag clone resolved to the frozen
release commit and version 4.3.2 (36). GitHub's generated source ZIP and
TAR each identified that commit. All 239 file contents and executable modes
matched the Git tree in both archives.

| Manual asset | GitHub ID | Bytes | SHA-256 |
| --- | ---: | ---: | --- |
| [Universal DMG](https://github.com/DEFY-AN94/codex94/releases/download/v4.3.2/Codex94-4.3.2-macos-universal-unnotarized.dmg) | `963060325` | 3952766 | `5c2960ed239e9b2f7d1bc6fa4d9ea05fc9b4dd13e29109318fd7cec0dd8c9290` |
| [Checksum file](https://github.com/DEFY-AN94/codex94/releases/download/v4.3.2/Codex94-4.3.2-SHA256SUMS.txt) | `963060320` | 112 | `a03f785b7dd777a1d8114f683465c0215736a1204d55d8f6c764e58b7b46d7e1` |

The draft was downloaded by asset ID through the authenticated GitHub API.
The browser session had no access to the draft. The draft and anonymous
public downloads matched the two original CI files byte for byte and
matched GitHub's API digests. The checksum file records the DMG hash.
Its own digest appears separately above.
[Build provenance](https://github.com/DEFY-AN94/codex94/attestations/88181794) verified
the DMG against `.github/workflows/ci.yml`, `refs/heads/main` and the frozen
commit with self-hosted runners disallowed. The checksum file has no
separate attestation.

The unsigned, unnotarized DMG passed the two-entry payload check. The App
passed arm64 and x86_64, version, ad-hoc signature, Hardened Runtime and
no-entitlement checks. Its executable SHA-256 is
`017a5029a3aebb508d260dcf9ffafa806be7440ccadf370c55ff7a812e15bcc9`.
All eight files matched the previously accepted installation. With maintainer
approval, the installed App was retained without replacement or relaunch.
Neither downloaded DMG carried a quarantine attribute. First-launch
Gatekeeper behavior remains unverified. No quarantine attributes
or system security settings were changed.

Later documentation commits can advance main. The tag and both published
files remain tied to the frozen release commit.

### 4.3.3 release verification — 2026-12-31

[Release v4.3.3](https://github.com/DEFY-AN94/codex94/releases/tag/v4.3.3) was published as
Latest at `2026-12-30T23:15:56Z` (`2026-12-31 10:15:56` Australia/Melbourne).
The draft and the public release have the same GitHub ID `504632778`.
Both draft and prerelease flags are false. The anonymous Latest URL and API
resolved to the published tag. The App's update parser excluded the draft,
then recognized 4.3.3 (37) as an upgrade from 4.3.2 and resolved the DMG.

#### Source and checks

- [PR #86](https://github.com/DEFY-AN94/codex94/pull/86) dated the changelog after
  [#85](https://github.com/DEFY-AN94/codex94/pull/85). The head of #86
  `5bd464cb1fb978f29802fb9658fb84b72ce659d6`, [tested merge](https://github.com/DEFY-AN94/codex94/actions/runs/52791923376)
  `35962f084cbc75d831144e304c2b21e5dd3d2a5e` and release commit
  `e3377ace0c60aade0303dd2d4ca5f274383733b0` share tree
  `53b3dc3d46006cc238356c4d35474e4446459cb1`. Only documentation changed.
- The [main workflow](https://github.com/DEFY-AN94/codex94/actions/runs/52833662511) passed on attempt 2 after
  GitHub could not allocate Macs for some jobs. The
  [release gate](https://github.com/DEFY-AN94/codex94/actions/runs/52833662511/job/163549469013) ran
  794 XCTest cases with 793 passes, one existing key-window skip and zero
  failures. All 62 script tests, 12 installer scenarios, 13 compatibility
  fixtures, static scans and Universal 2 packaging passed.
  [Windows CI](https://github.com/DEFY-AN94/codex94/actions/runs/52833662511/job/163549468497) passed
  203 synthetic assertions on x64 and built both Windows architectures.
  The separate Windows experiment is available in source only.
- All five synthetic UI scenarios passed. Review covered 55 PNGs
  (49 distinct) and 45 JSON reports. All 43 recorded revisions matched the
  release commit and the 38 binary hashes were consistent within each
  scenario. No blocking layout issue or visible private data was found.
  Recovery tested instrumented clicks. See [acceptance scope](4.3.3-ACCEPTANCE.md)
  for the separate Mac and Windows checks and their limits.

**Swift CodeQL exception.** GitHub
[cancelled the main Swift job](https://github.com/DEFY-AN94/codex94/actions/runs/52833661415/job/163549474618)
before any steps ran because no hosted Mac was available. GitHub declined
all three rerun requests. The maintainer accepted the
[successful Swift analysis on PR #86](https://github.com/DEFY-AN94/codex94/actions/runs/52791917883/job/163407100808)
for this check alone. It reported zero results on the identical Git tree.
The main Swift job remains cancelled. Actions and Python analyses on the
release commit succeeded with zero results.

#### Tag and public downloads

The annotated tag object `c3df90b06ae1da55bc4a613aa17001cf5d42f0e8`
was pushed individually. A fresh clone and the remote tag both resolved
to the frozen release commit and version 4.3.3 (37). The generated ZIP and
TAR.GZ source archives identified that commit and matched the contents and
executable modes of all 250 tracked files.

| Manual asset | GitHub ID | Bytes | SHA-256 |
| --- | ---: | ---: | --- |
| [Universal DMG](https://github.com/DEFY-AN94/codex94/releases/download/v4.3.3/Codex94-4.3.3-macos-universal-unnotarized.dmg) | `974620542` | 4026513 | `a1d53453c3ba01e9f62cb2015992be18aae39f6dbcb9911f01c3663270648325` |
| [Checksum file](https://github.com/DEFY-AN94/codex94/releases/download/v4.3.3/Codex94-4.3.3-SHA256SUMS.txt) | `974620540` | 112 | `4441d22919525177d8f38182b1719e4db2802415beb779c3c480e030b6b28b4f` |

Both draft downloads by asset ID and anonymous public downloads matched
the two files from main artifact `18275653217` and GitHub's API digests.
The [attestation job](https://github.com/DEFY-AN94/codex94/actions/runs/52833662511/job/163606007841) produced
[DMG provenance](https://github.com/DEFY-AN94/codex94/attestations/89127290). Verification checked
the digest, `.github/workflows/ci.yml`, `refs/heads/main`, the release
commit and the hosted runner. The checksum file is verified separately.

The unsigned, unnotarized DMG passed the two-entry payload check. Its App
passed version, arm64 and x86_64, ad-hoc signature, Hardened Runtime and
no-entitlement checks. The executable SHA-256 is
`ab08cb37ab4b38aa0cede468d9948f968da268759f9a8eb9992f6c590dc18bef`.
All eight files matched the accepted installation. The maintainer approved
retaining it without replacement or relaunch. The downloaded DMGs had no
quarantine attribute. First-launch Gatekeeper behavior remains unverified.
No quarantine attributes or system security settings were changed.

Later documentation changes can advance main without moving this tag or
replacing its assets.

### 4.4.0 release verification — 2027-01-01

[Codex94 v4.4.0 (38)](https://github.com/DEFY-AN94/codex94/releases/tag/v4.4.0)
became Latest on **2027-01-01 at 10:25:58** in Australia/Melbourne
(`2026-12-31T23:25:58Z`). GitHub release `505928008` kept its draft ID and
both asset IDs. The public release has the draft and prerelease flags off.
The anonymous Latest page and API resolved to this release. The App's
update parser ignored the draft, then recognized 4.4.0 as an upgrade from
4.3.3 and resolved the Universal DMG.

#### Release commit and checks

- After [#88](https://github.com/DEFY-AN94/codex94/pull/88), the maintainer
  confirmed the date. [#89](https://github.com/DEFY-AN94/codex94/pull/89)
  updated only the changelog and acceptance documentation. Its head
  `52f797b7df92d08319f28b73a9c265d2711b4e7f`,
  [tested merge](https://github.com/DEFY-AN94/codex94/actions/runs/53020704245)
  `403d79e1998fe4918b65dbc77dbd445222745dd9` and
  [release commit](https://github.com/DEFY-AN94/codex94/commit/dd8fdb68e40c5cb30d3766c24239acc65cf4d388)
  `dd8fdb68e40c5cb30d3766c24239acc65cf4d388` share tree
  `e038d910c69a77cdb417fe2db3ea5d777a17a208`.
- All 11 checks on the release commit passed. The
  [main workflow](https://github.com/DEFY-AN94/codex94/actions/runs/53042466117) passed
  on its first attempt. The [hosted release check](https://github.com/DEFY-AN94/codex94/actions/runs/53042466117/job/164244971231)
  and the local release check each ran 809 XCTest cases. Both recorded
  808 passes, one existing key-window skip and zero failures. The checks
  covered 63 script tests, 12 synthetic installer cases, 13 compatibility
  fixtures, the full-history scan and Universal packaging.
- [CodeQL](https://github.com/DEFY-AN94/codex94/actions/runs/53042465580) passed
  for Swift, Python and Actions on this commit.
  [Windows](https://github.com/DEFY-AN94/codex94/actions/runs/53042466117/job/164244971458)
  passed 203 synthetic assertions and built both architectures. The
  separate Windows probe remains available in source only.
- Display, Recovery, Token usage, Floating and Providers all passed.
  Review covered 55 PNGs (49 distinct) and 45 JSON reports. All 43 recorded
  revisions matched the release commit. The 38 binary hashes agreed within
  their respective scenarios. Recovery verified click routes with a read-only
  focus probe. Keyboard activation, localized tooltips and VoiceOver remain
  outside this result. Providers used synthetic Claude reports.

#### Tag, provenance and public downloads

The annotated tag `v4.4.0` has object ID
`aa2fee15ce9bbc05b2928a0e7af73e58c7ea4ffa`. Both its remote target and a
fresh shallow clone resolved to the release commit above. The clone reported
4.4.0 (38). GitHub's source ZIP and TAR.GZ each identified the same commit
and matched the contents and executable modes of all 261 tracked files.

| Manual asset | GitHub ID | Bytes | SHA-256 |
| --- | ---: | ---: | --- |
| [Universal DMG](https://github.com/DEFY-AN94/codex94/releases/download/v4.4.0/Codex94-4.4.0-macos-universal-unnotarized.dmg) | `980711590` | 4738282 | `f7e814f1e19637c953eabc4ec0e1c301ac2a58feb7814fbb48d35cd4d9a87cf3` |
| [Checksum file](https://github.com/DEFY-AN94/codex94/releases/download/v4.4.0/Codex94-4.4.0-SHA256SUMS.txt) | `980711588` | 112 | `8966b93d5b2341d2b7403e5f951950e7cbf8f60dd7f581b0e2b365bf6fe54241` |

The [main artifact](https://github.com/DEFY-AN94/codex94/actions/runs/53042466117/artifacts/18363105320)
had ZIP SHA-256
`9776cdbf448cad32ffc95fcad3d0d841be623cddb71dcc8fb0c20b2eba5ecf5f`.
The draft and anonymous public downloads matched the two files inside
byte for byte. Their SHA-256 hashes also matched the GitHub API digests.
The [attestation job](https://github.com/DEFY-AN94/codex94/actions/runs/53042466117/job/164251100007)
produced [DMG provenance](https://github.com/DEFY-AN94/codex94/attestations/89565350).
Verification bound the DMG digest to `.github/workflows/ci.yml`,
`refs/heads/main`, the release commit, this run and a GitHub-hosted runner.
The checksum file was verified separately.

#### Installation and limits

The DMG is unsigned and unnotarized. Read-only inspection found only
`Codex94.app` and the Applications link. Both arm64 and x86_64 passed
ad-hoc signature, Hardened Runtime and no-entitlement checks. The App
executable SHA-256 is
`808aab30d9fde30cd808250f7e0c896d447f2c1b19d3455b1cd8e7c433e0c804`.

The local browser was signed out of GitHub and could not access the draft.
The agent downloaded both assets by ID using the authenticated GitHub CLI.
With the maintainer's authorization, the agent backed up the local build,
verified a test extraction, replaced the copy in `/Applications` and
launched the installed App via Launch Services on macOS 27.4. All eight
installed files matched the verified main build before and after relaunch.
The download carried no quarantine attribute and launched directly. The
maintainer accepted the resulting limit on first-launch Gatekeeper evidence.
No quarantine attributes or system security settings were changed.

The [installed App checks](4.4.0-ACCEPTANCE.md) covered five themes in
light and dark appearance through native accessibility actions with
synthetic data. No real Claude account or CLI was used. The original display
preferences and window position were restored. Later documentation commits
can advance main without moving the release tag or replacing its assets.
