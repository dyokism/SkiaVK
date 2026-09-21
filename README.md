# SkiaVK

<p align="center">
  <img src="vulkan.webp" alt="Vulkan Logo" width="600">
</p>

<p align="center">
  <strong>Force Vulkan rendering on Android with built-in bootloop protection.</strong>
</p>

<p align="center">
  <a href="README.md">English</a> | <a href="README.id.md">Bahasa Indonesia</a>
</p>

## Overview

Android defaults to an OpenGL-backed HWUI pipeline on many builds. SkiaVK switches the HWUI 2D renderer to the Vulkan backend (`skiavk`). This shifts drawing commands to asynchronous GPU queues, reducing frame latency and spreading CPU work across multiple cores.

Detailed pipeline mechanics are documented in [RENDERING_REFERENCE.md](RENDERING_REFERENCE.md).

## Features

- Switches the application rendering pipeline to Vulkan for consistent frame pacing.
- Built-in bootloop safeguard that turns off the module after three failed boots.
- Manager Action button provides live renderer diagnostics and one-tap recovery.
- Installer blocks software emulators (SwiftShader, Lavapipe) to prevent interface hangs.
- Optional multithreaded SurfaceFlinger composition via RenderEngine.

## Requirements

| Component | Minimum Specification |
| :--- | :--- |
| Android Version | Android 10 (API 29) or newer |
| Graphics Driver | Hardware Vulkan HAL driver (`vulkan.*.so`) |
| Root Environment | Magisk (v20.4+), KernelSU, or APatch |

## Installation

1. Download the latest `SkiaVK.zip` from [Releases](https://github.com/dyokism/SkiaVK/releases).
2. Install through your root manager's **Modules** tab.
3. Reboot your device.

## Configuration

SkiaVK stores its persistent state and runtime files in `/data/adb/modules_config/skia_vulkan/`. Upgrades from earlier versions automatically migrate existing settings from legacy paths.

- **Log file**: `/data/adb/modules_config/skia_vulkan/skia_vulkan.log`
- **State file**: `/data/adb/modules_config/skia_vulkan/boot_state`

The module automatically applies the following property during early boot:
```properties
debug.hwui.renderer=skiavk
```

### RenderEngine Opt-in

You can configure SurfaceFlinger's RenderEngine compositor to use threaded Vulkan (`skiavkthreaded`).

> [!WARNING]
> SurfaceFlinger Vulkan composition depends heavily on vendor driver stability. If your driver mismanages image transitions, you may experience display flickering.

Enable threaded RenderEngine:
```bash
su -c "mkdir -p /data/adb/modules_config/skia_vulkan && touch /data/adb/modules_config/skia_vulkan/renderengine"
```

To use a custom backend such as single-threaded `skiavk`, write the backend name into the configuration file:
```bash
su -c "echo skiavk > /data/adb/modules_config/skia_vulkan/renderengine"
```

Disable RenderEngine:
```bash
su -c "rm -f /data/adb/modules_config/skia_vulkan/renderengine"
```

A reboot is required for RenderEngine modifications to take effect.

## Action Control

You can tap the **Action** button next to SkiaVK in KernelSU, APatch, or compatible Magisk managers at any time:

- **When running normally**: Displays a diagnostic report showing the active HWUI renderer, RenderEngine backend, detected Vulkan HAL library, SoC platform, and Android build.
- **When bootloop guard trips**: Automatically re-arms the module, clears the crash counter, and prepares the module for reactivation on the next reboot.
