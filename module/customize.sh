#!/system/bin/sh
# shellcheck disable=SC3043,SC1091

MODDIR="${MODPATH:-${0%/*}}"
if [ -f "$MODDIR/util.sh" ]; then
    . "$MODDIR/util.sh"
else
    abort "! Corrupted module package: util.sh is missing."
fi

run_customize() {
    local api="${API:-0}"
    [ "$api" -eq 0 ] && api=$(getprop ro.build.version.sdk 2>/dev/null)
    api="${api:-0}"

    # Android builds prior to API 29 (10) lack the Skia Vulkan pipeline in libhwui.
    if [ "$api" -lt 29 ]; then
        abort "! Unsupported Android version: API $api detected (Requires Android 10+ / API 29+)."
    fi

    # Android 15/16 Skia Graphite check: avoids downgrading modern Graphite builds to legacy Ganesh.
    local cur_hwui cur_re
    cur_hwui=$(getprop debug.hwui.renderer 2>/dev/null)
    cur_re=$(getprop debug.renderengine.backend 2>/dev/null)
    if [ "$cur_hwui" = "skiagraphite" ] || [ "$cur_re" = "graphite" ]; then
        ui_print "! Skia Graphite is already active."
        ui_print "- Device runs modern Graphite pipeline; skipping legacy skiavk override."
        return 0
    fi

    if [ "${APATCH:-}" = "true" ]; then
        ui_print "- Root Manager: APatch"
    elif [ "${KSU:-}" = "true" ]; then
        ui_print "- Root Manager: KernelSU"
    elif [ -n "${MAGISK_VER:-}" ]; then
        ui_print "- Root Manager: Magisk ($MAGISK_VER)"
    else
        ui_print "- Root Manager: Unknown / Generic"
    fi

    setup_persistent_storage

    # Reset boot counter on install so remnants from previous bootloop investigations do not immediately trip.
    rm -f "$PERSISTENT/boot_state" "$PERSISTENT/skia_vulkan.log" "$PERSISTENT/guard_tripped" 2>/dev/null

    # Preserves opt-in SurfaceFlinger preferences from older module versions without manual user re-entry.
    if [ ! -f "$PERSISTENT/renderengine" ] && [ -f "$PERSISTENT/enable_renderengine" ]; then
        mv -f "$PERSISTENT/enable_renderengine" "$PERSISTENT/renderengine" 2>/dev/null
        chmod 600 "$PERSISTENT/renderengine" 2>/dev/null
        ui_print "- Migrated RenderEngine configuration from legacy storage."
    fi

    ui_print "- Inspecting graphics subsystem..."

    local vulkan_prop
    vulkan_prop=$(getprop ro.hardware.vulkan 2>/dev/null)
    vulkan_prop="${vulkan_prop%%[[:cntrl:]]}"
    local vulkan_prop_lower
    vulkan_prop_lower=$(printf '%s' "$vulkan_prop" | tr '[:upper:]' '[:lower:]')
    case "$vulkan_prop_lower" in
        *pastel*|*swiftshader*|*lvp*|*lavapipe*|*ranchu*|*goldfish*)
            ui_print "[!] Error: Software Vulkan renderer ($vulkan_prop) is active."
            abort "Software Vulkan is not supported by SkiaVK."
            ;;
    esac

    local detected_driver=""
    if command -v find_vulkan_driver >/dev/null 2>&1; then
        detected_driver=$(find_vulkan_driver)
    fi

    if [ -n "$detected_driver" ]; then
        ui_print "- Vulkan driver: ${detected_driver##*/}"
    elif command -v has_vulkan_feature_xml >/dev/null 2>&1 && has_vulkan_feature_xml; then
        ui_print "- Vulkan hardware feature declared in system permissions."
    else
        ui_print " "
        ui_print "[!] Error: Vulkan hardware driver was not detected on this device."
        abort "Aborting installation to prevent system instability."
    fi

    # Purging stale OpenGL shader and pipeline disk caches prevents Adreno vkCreatePipelineCache SEGV_ACCERR crashes.
    find /data/user_de /data/data -type f \( -path "*/cache/*" -o -path "*/code_cache/*" \) \( -name "*shader*" -o -name "*pipeline*" \) ! -name "*.so" ! -name "*.pb" ! -name "*.apk" -delete >/dev/null 2>&1
    touch "$PERSISTENT/.cache_purged" 2>/dev/null
    ui_print "- Purged stale shader/pipeline caches for clean Vulkan initialization."

    # Managers unpack archives using ambient umask settings; explicit chmod guarantees lifecycle scripts stay executable.
    set_perm_recursive "$MODPATH" 0 0 0755 0644
    [ -f "$MODPATH/service.sh" ] && set_perm "$MODPATH/service.sh" 0 0 0755
    [ -f "$MODPATH/post-fs-data.sh" ] && set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
    [ -f "$MODPATH/action.sh" ] && set_perm "$MODPATH/action.sh" 0 0 0755
    [ -f "$MODPATH/uninstall.sh" ] && set_perm "$MODPATH/uninstall.sh" 0 0 0755

    ui_print "- Bootloop guard configured."
    ui_print "- Installation complete! Please reboot."
}

run_customize
