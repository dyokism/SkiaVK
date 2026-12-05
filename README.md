# SkiaVK

<p align="center">
  <img src="vulkan.webp" alt="SkiaVK banner" width="600">
</p>

<p align="center">
  <strong>Switch Android's 2D hardware UI pipeline to Vulkan with a Material You 3 WebUI and a 3-strike bootloop guard.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Version-v4.0.0-b71c1c?style=for-the-badge&logo=github&logoColor=white" alt="Version">
  <img src="https://img.shields.io/badge/Android-10%2B%20(API%2029%2B)-d32f2f?style=for-the-badge&logo=android&logoColor=white" alt="Android">
  <img src="https://img.shields.io/badge/WebUI-Material%20You%203-9a3412?style=for-the-badge" alt="WebUI">
  <img src="https://img.shields.io/badge/Root-KSU%20%7C%20APatch%20%7C%20Magisk-880e4f?style=for-the-badge&logo=linux&logoColor=white" alt="Root">
  <img src="https://img.shields.io/badge/License-MIT-4b5563?style=for-the-badge" alt="License">
</p>

## Why this exists

Many Android vendor builds still ship with `debug.hwui.renderer` set to OpenGL (`skiagl`), even on chips with mature Vulkan drivers. Switching 2D app rendering to `skiavk` moves UI draw submission onto hardware Vulkan queues and cuts frame-pacing stutter during heavy list scrolling. Doing that by hand with raw `system.prop` edits has an obvious catch: one bad vendor OTA or broken shader cache can leave the phone stuck on the boot animation.

SkiaVK wraps those property overrides in an early-boot guard and gives you a live Material You 3 WebUI to control them. Flash it once and reboot. If three consecutive boots ever fail to reach `sys.boot_completed=1`, the module disarms itself automatically so Android boots cleanly on the next try.

## WebUI preview

<p align="center">
  <img src="assets/webui-home.webp" alt="SkiaVK WebUI Home tab" width="31%">
  <img src="assets/webui-pipeline.webp" alt="SkiaVK WebUI Pipeline tab" width="31%">
  <img src="assets/webui-logs.webp" alt="SkiaVK WebUI Logs tab" width="31%">
</p>

The WebUI pulls your wallpaper's Monet seed color directly from Android settings to build matching dark and light palettes, caches telemetry locally for instant startup, and coalesces rapid toggle taps into atomic background writes.

## Installation and daily use

1. Grab `SkiaVK-v4.0.0.zip` from [Releases](https://github.com/dyokism/SkiaVK/releases/latest).
2. Install the archive in KernelSU, APatch, MMRL, or Magisk (KernelSU 4.x activates the WebUI immediately via `hotinstall.sh` without waiting for a reboot).
3. Open **SkiaVK** from your root manager's **WebUI** button to pick your pipeline settings, then reboot so early `init` picks up the new properties.

If you use Magisk without a built-in WebUI host, tapping the **Action** button automatically launches `KsuWebUIStandalone` (`io.github.a13e300.ksuwebui`) or `WebUI-X` (`com.dergoogler.mmrl.wx`) when either app is installed. Without a standalone viewer, Action prints a live status summary in the terminal, resets the bootloop guard if it ever tripped, and holds the sheet open for four seconds so it doesn't vanish before you read it.

## Pipeline modes and trade-offs

Inside the **Pipeline** tab (or via `skiavk-ctl.sh`), you control three settings:

| Setting | Modes | Notes |
|---|---|---|
| Application HWUI | `skiavk`, `skiagl`, `default` | Injects `debug.hwui.renderer` during `post-fs-data`. `default` leaves your ROM's stock property untouched. |
| SurfaceFlinger RenderEngine | `off`, `skiavkthreaded`, `skiavk` | Controls `debug.renderengine.backend`. Leave `off` (Default) unless you want to test Vulkan layer composition; ROMs that already run native Skia `graphite` keep it intact when `off` is selected. |
| Fence backpressure sync | `1` (On), `0` (Off) | Sets `debug.sf.latch_unsignaled=0`, `debug.sf.enable_gl_backpressure=1`, and `debug.sf.disable_backpressure=0` whenever a RenderEngine override is active. |

> [!WARNING]
> SurfaceFlinger Vulkan composition (`skiavkthreaded` or `skiavk`) depends on how your vendor GPU driver handles fence transitions. Some drivers flicker during screen rotation or overlays; switch RenderEngine back to **Default** (`off`) and reboot if you see artifacts.

## Command-line control (`skiavk-ctl.sh`)

Every WebUI action calls `/data/adb/modules/skia_vulkan/scripts/skiavk-ctl.sh`, so you can script or inspect everything over `adb shell` as root:

```sh
# Print live telemetry and saved config as single-line JSON
su -c "sh /data/adb/modules/skia_vulkan/scripts/skiavk-ctl.sh status"

# Update config: set-config <skiavk|skiagl|default> <off|skiavkthreaded|skiavk> <0|1>
su -c "sh /data/adb/modules/skia_vulkan/scripts/skiavk-ctl.sh set-config skiavk off 1"

# Purge stale app shader/pipeline caches (requires sys.boot_completed=1)
su -c "sh /data/adb/modules/skia_vulkan/scripts/skiavk-ctl.sh purge-cache"

# Reset a tripped bootloop guard and re-enable the module
su -c "sh /data/adb/modules/skia_vulkan/scripts/skiavk-ctl.sh reset-guard"

# Read or clear the bounded runtime log (/data/adb/skia_vulkan/skiavk.log)
su -c "sh /data/adb/modules/skia_vulkan/scripts/skiavk-ctl.sh logs"
su -c "sh /data/adb/modules/skia_vulkan/scripts/skiavk-ctl.sh clear-logs"
```

Runtime configuration and state live in `/data/adb/skia_vulkan/` (`0700` directory, `0600` files) so upgrades keep your choices intact while `uninstall.sh` wipes the folder cleanly on removal. Existing v3.0.0 settings under `/data/adb/modules_config/skia_vulkan/` migrate automatically on first run.

## Under the hood

`customize.sh` blocks installation early on unsupported targets: Android 9 and older (`API < 29`), software CPU rasterizers (`swiftshader`, `lavapipe`, `pastel`, `ranchu`, `goldfish`), and ROMs without a hardware Vulkan HAL library or feature XML. It also writes `skip_mount` because SkiaVK needs zero `system/` overlay mounts.

During early boot, `post-fs-data.sh` increments the incomplete-boot counter inside `/data/adb/skia_vulkan/state.env` using atomic POSIX directory locks (`mkdir`) and writes properties directly into memory with `resetprop -n`, bypassing `property_service` socket waits. It also stamps `/proc/sys/kernel/random/boot_id` into `applied.env` so the WebUI knows the exact configuration active on the running boot without false reboot prompts. Shader cache sweeps never run here; scanning `/data/data` before File-Based Encryption unlocks can stall boot past KernelSU's 10-second `post-fs-data` timeout, so cache purges only run post-unlock during live installs or on demand from the WebUI.

Once Android finishes booting, `boot-completed.sh` and `service.sh` serialize through an audit lock, check whether late vendor init scripts reverted `debug.hwui.renderer` back to `skiagl`, re-apply your configured HWUI backend if needed, and disarm the strike counter back to `0/3`. We also scan `logcat -b crash` passively for `VK_ERROR_DEVICE_LOST` or pipeline cache faults and surface the last line in the WebUI telemetry card without killing the module over a random third-party game crash.

## Building from source

```sh
make zip       # Build WebUI with Bun + Vite, package dist/SkiaVK-v4.0.0.zip, and validate
make lint      # Run POSIX sh ShellCheck across all module scripts and lint WebUI sources
make validate  # Run the root module package validator against module/
make clean     # Clean dist/ and module/webroot/ build outputs
```

## Requirements

| Component | Requirement |
|---|---|
| Android version | Android 10+ (API 29 through API 37+) |
| Graphics HAL | Hardware Vulkan driver (`vulkan.*.so` or `android.hardware.vulkan` XML) |
| Root solution | KernelSU, APatch, or Magisk v20.4+ |

## License

Released under the [MIT License](LICENSE).
