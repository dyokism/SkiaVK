#!/system/bin/sh

if [ -x /data/adb/ksu/bin/ksud ]; then
    KSU_MODULE="skia_vulkan" /data/adb/ksu/bin/ksud module config clear >/dev/null 2>&1 || true
elif command -v ksud >/dev/null 2>&1; then
    KSU_MODULE="skia_vulkan" ksud module config clear >/dev/null 2>&1 || true
fi
rm -rf /data/adb/skia_vulkan /data/adb/modules_config/skia_vulkan
