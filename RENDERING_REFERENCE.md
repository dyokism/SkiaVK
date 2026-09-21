# SkiaVK Rendering Reference

Technical reference for the Android rendering pipeline, HWUI backends, and SurfaceFlinger composition.

## Android Graphics Subsystem

Starting with Android 10 (API 29), Android made Skia the default 2D rendering library. This separated HWUI from older EGL and OpenGL ES state machines and added direct support for the Vulkan graphics API.

## HWUI and Skia Vulkan Pipeline

### Pipeline Selection via `debug.hwui.renderer`

The application main thread builds a DisplayList from the view hierarchy and passes it to RenderThread. The property `debug.hwui.renderer` selects the rendering backend used by RenderThread.

| Property Value | Internal Enum | Description |
| :--- | :--- | :--- |
| `opengl` | `RenderPipelineType::OpenGL` | Legacy HWUI renderer using OpenGL ES directly. |
| `skiagl` | `RenderPipelineType::SkiaGL` | Skia 2D pipeline backed by OpenGL. |
| `skiavk` | `RenderPipelineType::SkiaVulkan` | Skia 2D pipeline backed by Vulkan, bypassing EGL. |

Setting `debug.hwui.renderer=skiavk` routes draw calls through `SkiaVulkanPipeline`. This approach submits explicit command buffers directly to GPU queues, which spreads driver CPU load across multiple cores instead of bottlenecking on the main render thread.

### Synchronization and Pipeline State Caching

Unlike OpenGL, which relies on blocking fences such as `eglClientWaitSyncKHR`, Vulkan uses asynchronous `VkSemaphore` and `VkFence` primitives. These primitives coordinate directly with hardware VSYNC without stalling CPU threads.

Skia Vulkan also creates Pipeline State Objects (PSOs) and stores them in disk caches ahead of time. This avoids the run-time shader compilation pauses that can cause frame drops on OpenGL pipelines.

## SurfaceFlinger and RenderEngine

HWUI renders individual application windows, but SurfaceFlinger combines those windows into the final screen image. When hardware display overlays cannot handle all active layers, SurfaceFlinger falls back to GPU composition through RenderEngine.

### RenderEngine Configuration via `debug.renderengine.backend`

Setting `debug.renderengine.backend=skiavkthreaded` moves composition tasks to a dedicated background thread and matches the application HWUI pipeline. Using Vulkan for both applications and SurfaceFlinger minimizes graphics context switches.

*Note: RenderEngine Vulkan support varies by device and vendor driver quality. Faulty memory barriers or improper image layout transitions in the Vulkan driver can produce screen flickering, black frames, or GPU faults.*

## Software versus Hardware Renderers

Android includes software-based Vulkan implementations for emulators and automated test environments.

| Software Renderer | Implementation | Typical Environment |
| :--- | :--- | :--- |
| **SwiftShader** | CPU rasterizer built on LLVM. | Android Emulator, headless CI. |
| **Lavapipe (lvp)** | Mesa CPU rasterizer. | Linux graphics test environments. |
| **Pastel / Ranchu** | Virtualized GPU wrappers. | Cuttlefish and Goldfish virtual devices. |

### Interface Freezes on Software Renderers

Software renderers cannot sustain the 8 to 16 millisecond frame times required for 60 to 120 Hz displays. Forcing `skiavk` on a software driver makes the CPU rasterize all vector graphics in system memory. Frame render times can exceed several hundred milliseconds, which freezes the system UI and leads to Application Not Responding (ANR) errors.

## Bootloop Mechanics

When `skiavk` is enabled on hardware without compatible Vulkan drivers, `VulkanManager.cpp` encounters an initialization error or fails during `vkEnumeratePhysicalDevices`, triggering a fatal abort macro.

1. **System Server Crash**: The Android `system_server` process aborts with `SIGABRT` while trying to draw the boot animation or lock screen.
2. **Restart Loop**: The `init` process detects the crash and restarts `zygote`. Zygote launches a fresh `system_server`, which crashes again when reading the persistent property.
3. **Rescue Party Intervention**: Android triggers Rescue Party after five consecutive system server crashes. Levels 1 through 3 cannot resolve the issue because root properties persist outside the standard settings provider. The system eventually enters Rescue Level 4, which boots into recovery and prompts for a factory data reset. SkiaVK prevents this sequence by automatically disarming after three failed boot attempts.
