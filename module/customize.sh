#!/system/bin/sh
# shellcheck disable=SC3043

MODDIR="${MODPATH:-${0%/*}}"
if [ -f "$MODDIR/util.sh" ]; then
    . "$MODDIR/util.sh"
fi

API="${API:-0}"
[ "$API" -eq 0 ] && API=$(getprop ro.build.version.sdk 2>/dev/null)
API="${API:-0}"

if [ "$API" -lt 29 ]; then
    abort "[!] Error: Android 10+ (API 29) is required for Skia Vulkan!"
fi

if [ "${APATCH:-}" = "true" ]; then ui_print "- Root Manager: APatch"
elif [ "${KSU:-}" = "true" ]; then ui_print "- Root Manager: KernelSU"
elif [ -n "${MAGISK_VER:-}" ]; then ui_print "- Root Manager: Magisk ($MAGISK_VER)"
else ui_print "- Root Manager: Unknown / Generic"; fi

# Reset persistent state on upgrade to prevent outdated bootloop guard triggers.
rm -f "$PERSISTENT/boot_state" "$PERSISTENT/skia_vulkan.log" "$PERSISTENT/guard_tripped" \
      "$LEGACY_PERSISTENT/boot_state" "$LEGACY_PERSISTENT/skia_vulkan.log" "$LEGACY_PERSISTENT/guard_tripped" 2>/dev/null

# Migrate RenderEngine configuration from legacy storage if present.
if [ -d "$LEGACY_PERSISTENT" ] || [ -d "/data/adb/skia_vulkan" ]; then
    if [ ! -f "$PERSISTENT/renderengine" ]; then
        if [ -f "$LEGACY_PERSISTENT/renderengine" ]; then
            ensure_dir
            cp -f "$LEGACY_PERSISTENT/renderengine" "$PERSISTENT/renderengine" 2>/dev/null
            chmod 600 "$PERSISTENT/renderengine" 2>/dev/null
            ui_print "- Migrated RenderEngine configuration from legacy storage."
        elif [ -f "$LEGACY_PERSISTENT/enable_renderengine" ]; then
            ensure_dir
            cp -f "$LEGACY_PERSISTENT/enable_renderengine" "$PERSISTENT/renderengine" 2>/dev/null
            chmod 600 "$PERSISTENT/renderengine" 2>/dev/null
            ui_print "- Migrated RenderEngine configuration from legacy storage."
        elif [ -f "/data/adb/skia_vulkan/renderengine" ]; then
            ensure_dir
            cp -f "/data/adb/skia_vulkan/renderengine" "$PERSISTENT/renderengine" 2>/dev/null
            chmod 600 "$PERSISTENT/renderengine" 2>/dev/null
            ui_print "- Migrated RenderEngine configuration from legacy storage."
        elif [ -f "/data/adb/skia_vulkan/enable_renderengine" ]; then
            ensure_dir
            cp -f "/data/adb/skia_vulkan/enable_renderengine" "$PERSISTENT/renderengine" 2>/dev/null
            chmod 600 "$PERSISTENT/renderengine" 2>/dev/null
            ui_print "- Migrated RenderEngine configuration from legacy storage."
        fi
    fi
fi

ui_print "- Installing SkiaVK..."

VULKAN_PROP=$(getprop ro.hardware.vulkan 2>/dev/null)
VULKAN_PROP="${VULKAN_PROP%%[[:cntrl:]]}"
VULKAN_PROP_LOWER=$(printf '%s' "$VULKAN_PROP" | tr '[:upper:]' '[:lower:]')
case "$VULKAN_PROP_LOWER" in
    *pastel*|*swiftshader*|*lvp*|*lavapipe*|*ranchu*|*goldfish*)
        ui_print "[!] Error: Software Vulkan renderer ($VULKAN_PROP) is active!"
        abort "  Software Vulkan is not supported by SkiaVK!"
        ;;
esac

DETECTED_DRIVER=""
if command -v find_vulkan_driver >/dev/null 2>&1; then
    DETECTED_DRIVER=$(find_vulkan_driver)
fi

if [ -n "$DETECTED_DRIVER" ]; then
    ui_print "- Vulkan hardware driver detected: ${DETECTED_DRIVER##*/}"
elif command -v has_vulkan_feature_xml >/dev/null 2>&1 && has_vulkan_feature_xml; then
    ui_print "- Vulkan hardware feature declared in system permissions."
else
    ui_print " "
    ui_print "[!] Error:"
    ui_print "  Vulkan hardware driver was not detected on your device."
    ui_print "  Aborting installation to keep your device safe."
    ui_print " "
    abort "  Vulkan is not supported by this device!"
fi

ui_print "- Bootloop guard configured."
ui_print "- Installation complete! Please reboot."
