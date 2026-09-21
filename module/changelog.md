## 2.4.0
- Standardized persistent configuration path to `/data/adb/modules_config/skia_vulkan` with automatic migration from legacy `/data/adb/skia_vulkan`.
- Default RenderEngine backend upgraded to `skiavkthreaded`, with support for custom backends.
- Action button evolved into a live graphics diagnostic tool and bootloop recovery utility.
- Refined Vulkan hardware driver detection across vendor/odm/egl/system HALs and filtered software renderers.
- Enhanced boot timeout handling to cleanly disarm bootloop guard.
- Resolved ShellCheck SC2155/SC2046 and optimized Ash parameter expansions.
