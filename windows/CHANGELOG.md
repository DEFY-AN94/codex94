# Windows tray changelog

[Build and use the Windows preview](README.md) · [macOS changelog](../CHANGELOG.md)

## Windows tray 0.2.0-preview.2 - Unreleased

- Recover automatically after network errors, CLI timeouts and temporary
  service failures, including startup without a reading. Retry after 5, 20
  and 60 seconds, then at one or two minutes until success. Respect service
  throttling, stop in manual mode and preserve the saved connection.
- Show the retry time in the panel, tooltip and expanded strip. Identify
  version, initialization and quota timeouts separately. Explicit access
  errors and incompatible responses still require attention.
- Allow the app-server process 30 seconds. Skip the optional reset-credit
  detail lookup on CLI versions with a 0.180.0 or newer version core.
  The available count remains read-only.

## Windows tray 0.2.0-preview.1 - Unreleased

- Refresh after connection at 1, 5, 15 or 30 minutes, defaulting to five.
  Manual mode disables automatic reads. Reuse recent readings, merge overlapping
  triggers, refresh after wake or reset and keep the last success on failure.
- Show the remaining percentage on the notification icon, or choose a ring or
  dual rings. Use the lowest available shared limit automatically or pin a window.
- Add a draggable, pinnable floating strip with an expandable reset count and
  shared refresh control. Save display preferences and the last dragged position.
- Optionally restore the packaged desktop CLI when the launch environment
  matches. Keep arbitrary executable paths, credentials and quota out of settings.
- Create panels on demand. Build a framework-dependent executable and an
  uncompressed self-contained alternative to reduce resident memory.

## Windows tray 0.1.0-preview.2 - Unreleased

- Add a standalone Windows tray panel with manual shared Codex reads, a
  synthetic demo, English and Simplified Chinese, local reset times, and
  one or two Orbit rings. Hide expired percentages and mark older reports.
- Share the existing CLI probe's bounded reader with the panel. Offer
  on-demand desktop CLI location and explicit custom-home consent for the
  session. The preview adds no polling, installer or macOS release asset.
- Reject the similarly named graphical desktop app before launch and guide
  users to the bundled console executable. Keep relaunches visible through
  focus changes. Support `--tray` for a hidden start and update countdowns
  at display boundaries instead of redrawing every second.
