# SkiaVK

<p align="center">
  <img src="vulkan.webp" alt="Vulkan Logo" width="600">
</p>

<p align="center">
  <strong>Force Vulkan rendering on Android, with bootloop protection built in.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/License-MIT-708090?style=for-the-badge" alt="License">
  <img src="https://img.shields.io/badge/Android-10.0%2B-78c257?style=for-the-badge&logo=android&logoColor=white" alt="Android">
  <img src="https://img.shields.io/badge/Version-2.3.3-0078d7?style=for-the-badge&logo=github&logoColor=white" alt="Version">
  <img src="https://img.shields.io/badge/Root-KSU%20%7C%20APatch%20%7C%20Magisk-e52b20?style=for-the-badge&logo=linux&logoColor=white" alt="Root">
  <br>
  <br>
  <a href="README.md">English</a> | <a href="README.id.md">Bahasa Indonesia</a>
</p>

## Overview

SkiaVK swaps the default HWUI renderer from OpenGL to Vulkan. You get smoother UI, lower animation latency, and better GPU utilization on supported devices.


## Why Use SkiaVK?

- **Butter-smooth UI**: Vulkan rendering means faster animations and less GPU lag.
- **Bootloop guard**: Auto-disables after 3 failed boots using safe atomic file writes.
- **One-tap recovery**: Re-enable the module and reset the counter via the **Action** button in your root manager.
- **Software Vulkan protection**: Blocks installation on emulators or devices with software renderers (SwiftShader, Lavapipe) to prevent GUI freezes.

Tested on a **Samsung Galaxy S23 (Snapdragon 8 Gen 2)** with KernelSU-Next. GPUWatch overlay showing active Vulkan (`skiavk`) pipeline:

<p align="center">
  <img src="s23_verify.webp" alt="GPUWatch showing SkiaVK active" width="500">
</p>


## Requirements

| Requirement | Details |
|-------------|---------|
| Android | 10.0+ (API 29+) |
| Hardware | Device with hardware Vulkan support |
| Root | Magisk, KernelSU, or APatch |


## Installation & Configuration

1. Grab the latest `SkiaVK.zip` from [Releases](https://github.com/dyokism/SkiaVK/releases).
2. Flash it through your root manager's **Modules** tab.
3. **Reboot** to activate.

### Technical Details

SkiaVK works via property injection. Persistent state lives in `/data/adb/skia_vulkan/`:
- **Log**: `/data/adb/skia_vulkan/skia_vulkan.log` (overwritten each boot)
- **Boot state**: `/data/adb/skia_vulkan/boot_state` (bootloop counter)

**Injected property (early boot):**
- `debug.hwui.renderer=skiavk`

### RenderEngine (Optional)

You can also force **SurfaceFlinger RenderEngine** to use Vulkan (`debug.renderengine.backend=skiavk`).

> [!WARNING]
> RenderEngine Vulkan is experimental on some ROMs and may cause UI glitches or flickering. Use at your own risk.

* **Enable**:
  ```bash
  su -c "touch /data/adb/skia_vulkan/enable_renderengine"
  ```
* **Disable**:
  ```bash
  su -c "rm -f /data/adb/skia_vulkan/enable_renderengine"
  ```
  *(Reboot required to apply)*


## License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.
