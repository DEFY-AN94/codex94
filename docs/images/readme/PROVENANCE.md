# README screenshot provenance

## 4.4.0 (38) · Dashboard and menu bar

The [English](../../../README.md#screenshots) and
[Simplified Chinese](../../../README.zh-CN.md#界面截图) galleries show the
same five themes. Each pair contains a Dashboard Overview window and the
panel opened from the corresponding menu bar item. The images follow the
reader’s light or dark appearance. The links under each pair open either
appearance directly.

### Build and capture

- Captured on 2027-01-01 (UTC) on a Mac running macOS 27.4. Xcode 27.3
  built the Release configuration from
  [`de9ab957f06f72595b8499bfa0df45f4fffaa78f`](https://github.com/DEFY-AN94/codex94/commit/de9ab957f06f72595b8499bfa0df45f4fffaa78f).
  The App and project sources match the
  [v4.4.0 release commit](https://github.com/DEFY-AN94/codex94/commit/dd8fdb68e40c5cb30d3766c24239acc65cf4d388).
- A separate bundle identifier isolated preferences from the daily App.
  The local executable SHA-256 was
  `3488bb866533050b8a90dc9a234ce76e8435390032e0e2547dc4916be58b3fe3`.
  The [release workflow](https://github.com/DEFY-AN94/codex94/actions/runs/53042466117)
  identifies the distributed build. The images here came from the local
  session, with no instrumentation or changes to the UI source.
- Native macOS accessibility actions selected the language, appearance and
  theme, returned to Overview and pressed the test process’s status item.
  ScreenCaptureKit captured each window separately in sRGB, without the
  pointer, desktop or other windows. The Dashboard is 1230 × 810 pixels.
  The smaller panel uses a 2× capture (1052 pixels wide) to keep its
  labels sharp beside the Dashboard on high-density screens.
  The PNGs are the original window captures, with no cropping, compositing
  or retouching.

### Synthetic data and review

- The process used a temporary home and separate configuration, runtime and
  cache directories. A fake Codex app-server supplied two quota windows in
  quota-only mode. Its readings changed over time so Nightfall could plot
  the samples collected by the App. A synthetic local Claude Code cache
  supplied the two Claude windows. Neither real provider CLI was used.
- The final captures show 78% and 64% remaining for Codex and 67.5% and
  42.5% for Claude. These represent the five-hour and weekly windows,
  respectively. Report times, countdowns and trend spans reflect the
  capture session and can differ between images.
- Review covered all 40 images for legibility, correct language, theme,
  window contents and privacy. PNG metadata checks restricted EXIF to
  color space and dimensions. These examples demonstrate layout with
  synthetic data. They cannot establish real account or service behavior.

All files use `<theme>-<locale>-<appearance>-<surface>.png` under
[`4.4.0/`](4.4.0/). The locale is `en` or `zh-Hans`, the appearance is
`light` or `dark`, and the surface is `dashboard` or `menu`.
[SHA-256 manifest](4.4.0/SHA256SUMS.txt) covers the five themes
`grove`, `nightfall`, `ledger`, `glacier` and `orbit`. Verify the files
from the repository root.

```sh
(cd docs/images/readme/4.4.0 && shasum -a 256 -c SHA256SUMS.txt)
```

## 4.3.2 (36) candidate

The earlier README examples are unedited PNGs from [PR #82](https://github.com/DEFY-AN94/codex94/pull/82),
[CI run 51848702385](https://github.com/DEFY-AN94/codex94/actions/runs/51848702385). Each scenario ran on a fresh
GitHub-hosted macOS runner with synthetic data in quota-only mode. Each
capture was reviewed for layout and privacy. The UI builds used the
unmodified App source (`instrumentedAUT: false`).

- PR head at capture `4438ea54c8f96437574229729160ac66ff87ea8a`
- Tested merge and `sourceRevision` `a8f75b539015f80239cceebcee67571b56424630`
- Matching head and merge tree `829221e6d908fc235dd95ef6ba71d56d173f0e3a`

| Scenario and artifact | UI App executable SHA-256 |
| --- | --- |
| [providers · 17874274073](https://github.com/DEFY-AN94/codex94/actions/runs/51848702385/artifacts/17874274073) | `e5a423fda70b50f5495c1f99deb02dae8328725eba6a6e90f005c7de4b8e3028` |
| [display · 17874084206](https://github.com/DEFY-AN94/codex94/actions/runs/51848702385/artifacts/17874084206) | `0ddc304bfc5f3fd4e4885676315eb1db9caafb6181303f55dc15e3318553538b` |
| [usage · 17875844036](https://github.com/DEFY-AN94/codex94/actions/runs/51848702385/artifacts/17875844036) | `6418e96efd811c1d998cc5a555ba3c1bf682e51b902d9d457bcc0de12dffdb62` |
| [floating · 17876324454](https://github.com/DEFY-AN94/codex94/actions/runs/51848702385/artifacts/17876324454) | `91acb5e6715f46fd154c0d7805ff270c0773af1c9f8b60e09f983b3115e26d3f` |

| Repository file | Original CI filename | View |
| --- | --- | --- |
| [providers-both-4.3.2-en.png](providers-both-4.3.2-en.png) | `providers-both-en.png` | Codex and Claude Code sharing one popover, English |
| [popover-4.3.2-en.png](popover-4.3.2-en.png) | `popover-en.png` | Codex popover, English |
| [popover-4.3.2-zh-Hans.png](popover-4.3.2-zh-Hans.png) | `popover-zh-Hans.png` | Codex popover, Simplified Chinese |
| [dashboard-4.3.2-en.png](dashboard-4.3.2-en.png) | `dashboard-en.png` | Overview and available manual resets, English |
| [dashboard-4.3.2-zh-Hans.png](dashboard-4.3.2-zh-Hans.png) | `dashboard-zh-Hans.png` | Overview and available manual resets, Simplified Chinese |
| [token-usage-overview-4.3.2-en.png](token-usage-overview-4.3.2-en.png) | `usage-complete-en.png` | Token summary, English, dark appearance |
| [token-usage-overview-4.3.2-zh-Hans.png](token-usage-overview-4.3.2-zh-Hans.png) | `usage-complete-zh-Hans.png` | Token summary, Simplified Chinese, light appearance |
| [token-usage-bar-4.3.2-en.png](token-usage-bar-4.3.2-en.png) | `usage-seven-days-en.png` | Seven-day bar chart, English |
| [token-usage-line-4.3.2-en.png](token-usage-line-4.3.2-en.png) | `usage-line-seven-days-en.png` | Seven-day line chart, English |
| [floating-expanded-4.3.2-en.png](floating-expanded-4.3.2-en.png) | `floating-expanded-en.png` | Expanded floating quota strip, English |

The providers scenario used a fake Claude Code client. The reset dates
in 2033 are fixtures. Dates near the CI run reflect the runner clock.
The floating scenario used `fixed-synthetic-quota`.
The usage scenario used `fixed-synthetic-account-aggregates` with
`identityRequestsAllowed: false`. Token charts and summary cards are
separate viewports. Both seven-day charts use May 12–18, 2033. The zero
on May 15 is an explicit daily record. The seven days add up to 192,000
Tokens. The screenshots do not demonstrate the multi-sample pace estimate,
a real account, installation or manual acceptance.

Each ZIP matched its GitHub artifact digest. These hashes identify the
original PNGs and their byte-for-byte copies in this directory.

```text
388157bc4e62bbd07d61c4334d8b580714132bf2fe1c8d9a65d48d83a06b8b65  providers-both-4.3.2-en.png
4282c3e9bd2ee92d85bb718ca135ede27f5ec23aecf7bea8b63845b2cd9bb251  popover-4.3.2-en.png
5eb3af01d5e73e3e8fd149f01787554da141ae82226fabb96224fea3d746112f  popover-4.3.2-zh-Hans.png
fb5fe0a20291607ce27634f0ce6a5e348c6b41d93a650ac632b5e0bcb80e68f8  dashboard-4.3.2-en.png
6e4cdc6046827dffb12cf8560e837e97db08da428a04d92c71b77eb6722528aa  dashboard-4.3.2-zh-Hans.png
29229125e1b54c8cc0ecfa2061874a89104c205d68cb563980d69017b22931e0  token-usage-overview-4.3.2-en.png
dc704372db179786aba4fdd3ab529bf54b816467f9e8847ac4877c9dfef4b932  token-usage-overview-4.3.2-zh-Hans.png
7b1432ff71da1573bf30cc6070ff1cbd1ec3c3c7af89e6ca1fd31e6d480ab5eb  token-usage-bar-4.3.2-en.png
a831dc1ba83dfe328dba6cd26a925b1092a21302faf3bb35f6a67a136b004208  token-usage-line-4.3.2-en.png
0a2b814abc9993143d084f6878755eb738aa7b869fda31ebf8ad074ff710b261  floating-expanded-4.3.2-en.png
```

GitHub retains the artifacts for seven days. Later changes to the
first-run guidance, Services diagnostics and the missing-quota meter
affect states outside these captures. Follow the PR for final CI evidence
and DMG hashes. The sections below preserve the original evidence for
earlier captures.

## Token statistics captures

These images are unedited copies of reviewed synthetic UI artifacts. They show
the `0.3.0 (14)` candidate and do not contain real account or usage data.

- CI run: [35521556558](https://github.com/DEFY-AN94/codex94/actions/runs/35521556558),
  usage scenario on a fresh GitHub-hosted macOS runner.
- Pull request: [#21](https://github.com/DEFY-AN94/codex94/pull/21).
- PR head: `6e499eb733f8a88053d263e0878f2ce89914aba3`.
- Tested merge / artifact `sourceRevision`:
  `13fb4730efb1131a64d312a27a877759b7c752df`.
- Artifact version/build: `0.3.0` / `14`.
- Artifact App binary SHA-256:
  `88a7df1ea873e7ee13bdbf08df91c04a7faa576638cf3617fc5d00e3184f9fb9`.
- The artifact reports `instrumentedAUT: false`,
  `sourceData: fixed-synthetic-account-aggregates`, and
  `identityRequestsAllowed: false`.

| Repository file | Original CI filename | Content |
| --- | --- | --- |
| [token-usage-bar-0.3.0-en.png](token-usage-bar-0.3.0-en.png) | `usage-seven-days-en.png` | English, dark appearance, seven-day bar-chart viewport |
| [token-usage-line-0.3.0-en.png](token-usage-line-0.3.0-en.png) | `usage-line-seven-days-en.png` | English, dark appearance, the same seven days as a line chart |
| [token-usage-overview-0.3.0-zh-Hans.png](token-usage-overview-0.3.0-zh-Hans.png) | `usage-complete-zh-Hans.png` | Simplified Chinese, light appearance, summary-card viewport |

The fixture supplies 35 daily records dated **2033-04-14 through 2033-05-18**.
The seven-day screenshots show **2033-05-12 through 2033-05-18**. May 15 is an
explicit reported zero, so the line correctly touches the baseline on that
day. It is not an omitted record or a demonstration of filling missing dates.
Any visible update timestamp records the CI fetch time, not the date of usage.
The screenshots capture scrolled app viewports, not the entire statistics page.

Byte identity with the downloaded CI originals was checked after copying:

```text
164254b2a6ee74e06018faa6ad9633e7f1d014abcfee5723854afad2859c3c2e  token-usage-bar-0.3.0-en.png
d75f1cae57d92f25e3a5506f9d4706a467e4e245adb0874745246b3a889d3da8  token-usage-line-0.3.0-en.png
c44028ec46909807edbefaa18788eef57faab145e056f37c2ef2103c543c5da5  token-usage-overview-0.3.0-zh-Hans.png
```

The PR head, tested merge, and any later release/documentation commit are
different identities. Retaining these images in a later docs-only commit does
not change their capture provenance or certify a newly built binary. Updated
application code requires its own UI evidence; release and signing acceptance
remain separate from this screenshot record.

## Retained historical quota captures

The pre-existing files below were not replaced or edited in this update. Their
version labels preserve the provenance previously recorded in both READMEs:

| Files | Original documented version |
| --- | --- |
| [menu-bar.png](menu-bar.png) | `v0.1.7` default menu-bar sample |
| [popover-en.png](popover-en.png), [popover-zh-Hans.png](popover-zh-Hans.png) | Reviewed synthetic `0.1.8` popover captures |
| [dashboard-en.png](dashboard-en.png), [dashboard-zh-Hans.png](dashboard-zh-Hans.png) | Reviewed synthetic `0.1.9` Overview captures from GitHub-hosted CI |

These historical files do not demonstrate the `0.2.2` controls or `0.3.0`
statistics/update features. Their original exact run identifiers are not
reconstructed or inferred here.
