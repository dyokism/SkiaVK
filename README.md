# SkiaVK

<p align="center">
  <img src="vulkan.webp" alt="SkiaVK banner" width="600">
</p>

<p align="center">
  <strong>Switch Android UI rendering to Vulkan with a Material You WebUI and automatic bootloop protection.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Version-v4.0.0-b71c1c?style=for-the-badge&logo=github&logoColor=white" alt="Version">
  <img src="https://img.shields.io/badge/Android-10%2B-d32f2f?style=for-the-badge&logo=android&logoColor=white" alt="Android">
  <img src="https://img.shields.io/badge/Root-KSU%20%7C%20APatch%20%7C%20Magisk-880e4f?style=for-the-badge&logo=linux&logoColor=white" alt="Root">
  <img src="https://img.shields.io/badge/License-MIT-4b5563?style=for-the-badge" alt="License">
</p>

## What it does

Many Android ROMs still draw apps and menus with older OpenGL defaults, even on phones with solid Vulkan drivers. SkiaVK switches app rendering over to Vulkan so scrolling, animations, and heavy lists feel smoother.

You don't need terminal commands or config files to use it. Everything sits inside a Material You WebUI that picks up your wallpaper colors automatically. If a bad system update ever fails to finish booting three times in a row, SkiaVK turns itself off on the next try so your phone starts up normally.

## Preview

<p align="center">
  <img src="assets/webui-home.webp" alt="SkiaVK WebUI Home tab" width="31%">
  <img src="assets/webui-pipeline.webp" alt="SkiaVK WebUI Pipeline tab" width="31%">
  <img src="assets/webui-logs.webp" alt="SkiaVK WebUI Logs tab" width="31%">
</p>

## Getting started

1. Download `SkiaVK-v4.0.0.zip` from [Releases](https://github.com/dyokism/SkiaVK/releases/latest).
2. Flash it in **KernelSU**, **APatch**, **MMRL**, or **Magisk**.
3. Reboot your phone. Tap **WebUI** on the module card anytime to check live status or change settings.

Using Magisk? Tapping **Action** opens the WebUI automatically if you have KsuWebUIStandalone or WebUI-X installed. Otherwise, it prints a quick status card right on screen.

## WebUI options

| Option | Choices | When to use it |
|---|---|---|
| Application HWUI | `SkiaVK`, `SkiaGL`, `Default` | Controls how apps draw their interface. Keep this on **SkiaVK** for Vulkan rendering, or switch to **SkiaGL** / **Default** for comparison. |
| SurfaceFlinger RenderEngine | `Default`, `Threaded`, `Single` | Controls system screen composition. Leave this on **Default** for everyday stability, or try **Threaded** if you want full Vulkan composition (ROMs that already run native Graphite keep it when **Default** is selected). |
| Fence backpressure sync | On / Off | Helps prevent frame pacing glitches when a RenderEngine override is enabled. |
| Purge shader cache | One-tap action | Clears old cached app shaders so Android rebuilds them fresh without touching your personal app data. |
| Bootloop guard | Automatic | Tracks incomplete boots and lets you re-enable the module with one tap if the safety guard ever trips. |

> [!WARNING]
> Some vendor GPU drivers flicker when **SurfaceFlinger RenderEngine** is set to **Threaded** or **Single**. If you notice screen flickering, set RenderEngine back to **Default** and reboot.

## Requirements

| Requirement | Details |
|---|---|
| Android | Android 10 or newer |
| Hardware | Phone or tablet with Vulkan support (software emulators aren't supported) |
| Root | KernelSU, APatch, MMRL, or Magisk 20.4+ |

## License

Released under the [MIT License](LICENSE).
