## [v3.0.0] - 2026-10-31

### Added
- Atomic POSIX `mkdir` mutual exclusion engine (`state.lock`) in `util.sh` to prevent state corruption during sudden reboots when `flock` is absent.
- Cached `resetprop` discovery hierarchy across Magisk, KernelSU, APatch, and Android paths to avoid repetitive process fork overhead across disparate rootfs mounts.
- 64KB kernel pipe deadlock protection in `action.sh` by staging verbose diagnostics to disk (`diagnostics.txt`), preventing manager UI thread hangs in `pipe_write()`.
- Resilient UNIX-style diagnostic layout in `action.sh` to prevent layout corruption in root manager terminal webviews caused by Unicode box glyph misalignment.
- Monotonic dual-logging to `/dev/kmsg` and disk via `/proc/uptime` to prevent 1970-01-01 RTC time distortion during early init and preserve boot traces in `dmesg`.
- Skia Graphite auto-detection to prevent downgrading modern Android 15/16 Graphite pipelines to legacy Ganesh.
- SurfaceFlinger anti-flicker synchronization guards (`debug.sf.enable_gl_backpressure=1`, `debug.sf.latch_unsignaled=0`, `debug.sf.disable_backpressure=0`) to eliminate fence race conditions and display flicker when Vulkan composition is enabled.
- Scoped cache purge restricted to `cache/` and `code_cache/` folders to prevent Qualcomm Adreno `vkCreatePipelineCache` deserialization crashes (`SEGV_ACCERR`) without removing application libraries.
- Logcat crash buffer watchdog in `service.sh` to trigger an immediate fail-safe rollback to `skiagl` if a fatal GPU driver crash occurs during boot.

### Changed
- Standardized boot completion wait timeout in `service.sh` to 120 seconds with a 5-second buffer to allow proprietary OEM post-boot scripts to finish before auditing.
- Pruned driver detection matrix to strictly `/vendor` and `/odm` HAL paths to comply with Project Treble isolation rules and avoid loader stub false-positives.
- Hardened runtime permissions to `0700` directories and `0600` state files to prevent unauthorized inter-process reads in userland.

### Fixed
- Fixed potential pipe buffer deadlocks when triggering Action button from root manager web dashboards.
- Fixed stale boot counter and state leakage across fresh installations and upgrades.
