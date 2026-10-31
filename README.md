# SkiaVK

<p align="center">
  <img src="vulkan.webp" alt="SkiaVK Logo" width="600">
</p>

<p align="center">
  <strong>Force Vulkan 2D hardware rendering on Android with built-in bootloop protection.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/License-MIT-c0392b?style=for-the-badge" alt="License">
  <img src="https://img.shields.io/badge/Android-10.0%2B-d32f2f?style=for-the-badge&logo=android&logoColor=white" alt="Android">
  <img src="https://img.shields.io/badge/Version-3.0.0-b71c1c?style=for-the-badge&logo=github&logoColor=white" alt="Version">
  <img src="https://img.shields.io/badge/Root-KSU%20%7C%20APatch%20%7C%20Magisk-880e4f?style=for-the-badge&logo=linux&logoColor=white" alt="Root">
</p>

## Overview

SkiaVK is a root module that switches Android's 2D application rendering pipeline from legacy OpenGL to Vulkan (`skiavk`).

SkiaVK started because too many vendor ROMs default to outdated OpenGL pipelines that stutter during rapid UI scrolling and leave GPU compute queues idle. Manual property tweaks often caused bootloops whenever an unstable vendor update dropped. This v3.0 rewrite brings deterministic boot-safety guards, atomic state concurrency, and kernel pipe buffer protection. You flash it once, reboot, and your interface renders through Vulkan without manual babying.


## Why Use SkiaVK?

- **Asynchronous GPU queue submission**: Moves 2D UI drawing commands off the main thread onto dedicated hardware Vulkan queues, reducing frame pacing jitter and smoothing app scrolling.
- **SurfaceFlinger anti-flicker synchronization**: Automatically enforces GPU backpressure (`debug.sf.enable_gl_backpressure=1`, `debug.sf.latch_unsignaled=0`, `debug.sf.disable_backpressure=0`) when RenderEngine is active, preventing frame latching race conditions.
- **Automated shader cache sanitization**: Purges stale OpenGL pipeline caches from application cache trees on install, guarding against Qualcomm Adreno deserialization faults without touching app libraries.
- **Fail-safe 3-strike bootloop guard**: Monitors boot progress automatically. If your device fails to reach boot completion three times consecutively, the module disarms itself and disables property injection so your device recovers cleanly.
- **Zero kernel pipe deadlock risk**: Isolates heavy forensic traces into physical disk files, keeping manager UI terminal output strictly bounded and responsive.
- **Atomic VFS concurrency locking**: Uses POSIX directory locks during early boot and action runs to prevent corrupt state files if the phone hard-reboots.
- **Pre-flight emulator blacklist**: Detects and aborts installation immediately on software CPU emulators like SwiftShader or Lavapipe, preventing severe UI freezes.
- **Live graphics diagnostic card**: Displays active renderer backends, HAL driver names, and guard strike status in an aligned terminal card via your root manager's Action button.


## How to Use

### 1. Installation
* Download `SkiaVK.zip` from [Releases](https://github.com/dyokism/SkiaVK/releases).
* Flash the archive using your root manager (KernelSU, APatch, or Magisk).
* **Reboot** your device to activate Vulkan pipeline injection.

### 2. Live Graphics Diagnostics & Action Button
Tap the **Action** button next to SkiaVK inside KernelSU, APatch, or compatible Magisk managers to inspect your graphics stack in real time.

SkiaVK displays an aligned summary card directly in your manager terminal:

```text
SkiaVK
version      : (your version)
renderer     : skiavk
renderengine : skiavkthreaded
driver       : vulkan.adreno.so
platform     : kalama (API 36)
manager      : KernelSU
guard        : normal (0/3)
```

If unstable vendor drivers ever trip the bootloop safeguard, tapping Action resets the crash counter, re-enables the module, and displays recovery confirmation below the report.

### 3. Monitoring Status and Logs
* **Live status**: Check the SkiaVK module description inside KernelSU, APatch, or Magisk. It dynamically updates during boot milestones (e.g. `status: active (skiavk+RE) | boot: normal`).
* **Live log streaming**:
  ```sh
  su -c tail -f /data/adb/modules_config/skia_vulkan/skia_vulkan.log
  ```
* **Kernel ring buffer**:
  ```sh
  su -c dmesg | grep skia_vulkan
  ```
* **Full diagnostic report**:
  ```sh
  su -c cat /data/adb/modules_config/skia_vulkan/diagnostics.txt
  ```

### 4. Optional RenderEngine Vulkan Composition
SurfaceFlinger can also compose system display layers using multithreaded Vulkan (`skiavkthreaded`). Because compositor stability depends on your vendor driver's handling of image memory transitions, it remains an explicit opt-in. When enabled, SkiaVK automatically enforces anti-flicker synchronization guards (`debug.sf.latch_unsignaled=0`, `debug.sf.enable_gl_backpressure=1`, `debug.sf.disable_backpressure=0`) to prevent fence race conditions.

> [!WARNING]
> If your vendor graphics driver mismanages image transitions, SurfaceFlinger Vulkan composition can cause display flickering.

* Enable threaded RenderEngine:
  ```bash
  su -c "mkdir -p /data/adb/modules_config/skia_vulkan && touch /data/adb/modules_config/skia_vulkan/renderengine"
  ```
* Set single-threaded Vulkan:
  ```bash
  su -c "echo skiavk > /data/adb/modules_config/skia_vulkan/renderengine"
  ```
* Disable RenderEngine and revert to default composition:
  ```bash
  su -c "rm -f /data/adb/modules_config/skia_vulkan/renderengine"
  ```
Reboot after modifying RenderEngine settings.


## Technical Details

### Early-Boot Memory Injection (`post-fs-data.sh`)
* **Init IPC bypass**: Uses `resetprop -n` exclusively to mutate system property memory blocks directly. This avoids triggering Android init's property_service socket, eliminating circular deadlocks during early boot milestones.
* **Failsafe strike counter**: Records monotonic boot milestones before system server initialization. If `sys.boot_completed` is not confirmed within three attempts, the module flags itself tripped and stops injecting properties.
* **Scoped cache sanitization**: Purges stale shader and pipeline caches strictly within `cache/` and `code_cache/` trees, protecting application binaries while preventing Adreno pipeline cache faults.

### Late-Boot Verification & Vendor Override Defense (`service.sh`)
* **Vendor override mitigation**: Polls `sys.boot_completed` with a 120-second timeout. Once boot finishes, it audits `debug.hwui.renderer` to catch and correct aggressive OEM scripts that try reverting the renderer back to OpenGL.
* **Crash buffer watchdog**: Scans `logcat -b crash` for `VK_ERROR_DEVICE_LOST` or Qualcomm compiler faults, reverting immediately to `skiagl` if driver initialization fails.
* **Clean guard disarm**: Releases bootloop tracking and updates the module badge to normal status once the system reaches a stable state.

### POSIX Concurrency & Pipe Safety (`util.sh` & `action.sh`)
* **Atomic VFS locking**: Standard Toybox and Ash environments lack `flock`. SkiaVK implements directory-level mutual exclusion using `mkdir`, guaranteed atomic at the Linux VFS layer, with automatic stale-lock recovery.
* **Kernel pipe buffer guard**: Linux standard pipe buffers are capped at 64KB. Unbuffered diagnostic dumps can deadlock manager UI reader threads in `pipe_write()`. SkiaVK stages raw dumps to `diagnostics.txt` on disk and passes bounded summaries to stdout.


## Requirements

| Requirement | Details |
|-------------|---------|
| Android | 10.0+ (API 29 to API 36+) |
| Graphics Driver | Hardware Vulkan HAL library (`vulkan.*.so`) |
| Architecture | arm64, arm, x86_64, or x86 |
| Root | KernelSU v0.6.0+, APatch v0.10.0+, or Magisk v20.4+ |


## License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.
