# Changelog

All notable changes to SkiaVK are documented in this file.

## [v4.0.1] - 2026-12-16

### Changed
- Cut `skiavk-ctl.sh` status latency by ~6x on Android `mksh` by eliminating redundant `tr`/`sed`/`/system/bin/printf` forks, caching `resetprop` resolution, and emitting status JSON in a single `printf` call.
- Switched `set-config` to return a lightweight acknowledgment instead of re-querying static hardware properties, and deferred WebUI config saves (`340ms`) until after the toggle pill animation settles.
- Replaced the layout-shifting top banner on WebUI config saves with native toast feedback (reboot status remains on the Home card), avoided redundant `fetchLogs()` calls on toggle, and cached unchanged DOM icons.
- Added diff-only caching (`last_desc`) to `update_card_description` and skipped fallback `module.prop` rewrites when `ksud module config` succeeds.
- Read module version dynamically from `module.prop` in `customize.sh` and `hotinstall.sh`.

### Fixed
- Fixed `monet` palette seed parsing in `skiavk-ctl.sh` when Android stores color values with a leading `#` prefix.

## [v4.0.0] - 2026-12-05

### Added
- Material You 3 WebUI (`webroot/`) featuring wallpaper Monet palette generation, safe-area status bar insets, horizontal touch-swipe navigation, live graphics telemetry, HWUI and RenderEngine controls, on-demand shader cache purge, bootloop guard recovery, and a bounded runtime log viewer.
- Unified POSIX Ash controller (`scripts/skiavk-ctl.sh`) serving single-line JSON telemetry and atomic configuration updates for both the WebUI and root shell scripts.
- Per-boot property tracking via `/proc/sys/kernel/random/boot_id` (`applied.env`) so reboot prompts reflect exact early-boot injection state across stock and custom ROMs.
- KernelSU 4.x rebootless hot-install support (`hotinstall.sh`) and native `ksud module config set override.description` module card updates.
- Native `boot-completed.sh` hook serialized via `audit.lock` alongside `service.sh` for late-boot vendor override checks.
- GitHub Actions CI (`ci.yml`) and tag-driven release automation (`release.yml`) publishing flashable archives and `update.json` directly to GitHub Releases.

### Changed
- Moved persistent runtime state and configuration to `/data/adb/skia_vulkan/` (`0700`/`0600` permissions) with automatic migration from v3.0.0 `/data/adb/modules_config/skia_vulkan/`.
- Replaced instant-exiting `action.sh` with a standalone WebUI launcher (`KsuWebUIStandalone` and `WebUI-X`) and a 4-second interactive terminal status fallback.
- Moved shader and pipeline cache purging out of early `post-fs-data.sh` into post-unlock install and WebUI actions to avoid FBE lock stalls and KernelSU's 10-second `post-fs-data` timeout.
- Changed late-boot `logcat -b crash` scanning to passive telemetry reporting instead of disabling the module when third-party apps log `VK_ERROR_DEVICE_LOST`.
- Added `skip_mount` during installation so root managers skip unnecessary overlay mounts.

### Removed
- Removed tracked `SkiaVK.zip`, `module/update.json`, `module/changelog.md`, and `module/util.sh` from the repository tree.
- Removed invalid `debug.hwui.renderer=skiagraphite` check; native RenderEngine `graphite` is preserved when RenderEngine override is set to `off`.

## [v3.0.0] - 2026-10-31

### Added
- Atomic POSIX `mkdir` lock directory (`state.lock`) to guard state writes across sudden reboots where `flock` is unavailable.
- Multi-path `resetprop` resolution across KernelSU, APatch, Magisk, and ramdisk paths.
- Dual logging to `/dev/kmsg` and disk stamped with `/proc/uptime`.
- SurfaceFlinger synchronization flags (`debug.sf.enable_gl_backpressure=1`, `debug.sf.latch_unsignaled=0`, `debug.sf.disable_backpressure=0`).
- Scoped shader and pipeline cache purge restricted to app `cache/` and `code_cache/` directories.

### Fixed
- Cleared stale boot counters and guard flags across module upgrades.
