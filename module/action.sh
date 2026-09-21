#!/system/bin/sh
# shellcheck disable=SC3043

MODDIR=${0%/*}
. "$MODDIR/util.sh"

print_line() {
    if command -v ui_print >/dev/null 2>&1; then
        ui_print "$1"
    else
        echo "$1"
    fi
}

print_line "========================================"
print_line " SkiaVK Diagnostics & Recovery"
print_line "========================================"

IS_TRIPPED=0
if [ -f "$TRIPPED_FILE" ]; then
    IS_TRIPPED=1
elif [ -f "$STATE_FILE" ]; then
    if grep -q "GUARD_STATUS=tripped" "$STATE_FILE" 2>/dev/null; then
        IS_TRIPPED=1
    fi
fi

if [ "$IS_TRIPPED" -eq 1 ]; then
    write_state 0 1 "normal"
    rm -f "$TRIPPED_FILE" "$MODDIR/disable"
    log_info "action.sh: bootloop guard reset by user."
    RE_BACKEND=$(get_renderengine_backend)
    if [ -n "$RE_BACKEND" ]; then
        update_description "status: active (skiavk+RE) | guard: reset"
    else
        update_description "status: active (skiavk) | guard: reset"
    fi
    print_line "- Bootloop Guard : TRIPPED -> RESET"
    print_line "- Module has been re-enabled. Please reboot."
else
    log_info "action.sh: diagnostic run by user."
    print_line "- Bootloop Guard : Normal (not tripped)"
fi

print_line " "
print_line "── Live Graphics Diagnostics ──"

# HWUI Renderer
HWUI_PROP=$(resetprop_cmd debug.hwui.renderer 2>/dev/null || getprop debug.hwui.renderer 2>/dev/null)
HWUI_PROP="${HWUI_PROP%%[[:cntrl:]]}"
[ -z "$HWUI_PROP" ] && HWUI_PROP="[unset / default OpenGL]"
print_line "  * HWUI Renderer   : $HWUI_PROP"

# RenderEngine Backend & Config
RE_PROP=$(resetprop_cmd debug.renderengine.backend 2>/dev/null || getprop debug.renderengine.backend 2>/dev/null)
RE_PROP="${RE_PROP%%[[:cntrl:]]}"
[ -z "$RE_PROP" ] && RE_PROP="[unset / default]"

RE_CFG=$(get_renderengine_backend)
if [ -n "$RE_CFG" ]; then
    print_line "  * RenderEngine    : $RE_PROP (config: $RE_CFG)"
else
    print_line "  * RenderEngine    : $RE_PROP (config: none)"
fi

# Vulkan HAL Driver
DETECTED_DRIVER=$(find_vulkan_driver)
DRIVER_PROP=$(getprop ro.hardware.vulkan 2>/dev/null)
DRIVER_PROP="${DRIVER_PROP%%[[:cntrl:]]}"
if [ -n "$DETECTED_DRIVER" ]; then
    print_line "  * Vulkan HAL      : ${DETECTED_DRIVER##*/} (ro.hardware.vulkan: ${DRIVER_PROP:-unset})"
elif has_vulkan_feature_xml; then
    print_line "  * Vulkan HAL      : Feature declared in XML (ro.hardware.vulkan: ${DRIVER_PROP:-unset})"
else
    print_line "  * Vulkan HAL      : No hardware driver detected (ro.hardware.vulkan: ${DRIVER_PROP:-none})"
fi

# SoC Platform
SOC_PLATFORM=$(getprop ro.board.platform 2>/dev/null)
[ -z "$SOC_PLATFORM" ] && SOC_PLATFORM=$(getprop ro.soc.model 2>/dev/null)
[ -z "$SOC_PLATFORM" ] && SOC_PLATFORM=$(getprop ro.hardware 2>/dev/null)
SOC_PLATFORM="${SOC_PLATFORM%%[[:cntrl:]]}"
[ -z "$SOC_PLATFORM" ] && SOC_PLATFORM="Unknown"
print_line "  * SoC Platform    : $SOC_PLATFORM"

# Android Version & API
OS_VER=$(getprop ro.build.version.release 2>/dev/null)
API_LVL=$(getprop ro.build.version.sdk 2>/dev/null)
OS_VER="${OS_VER%%[[:cntrl:]]}"
API_LVL="${API_LVL%%[[:cntrl:]]}"
print_line "  * Android Version : Android ${OS_VER:-?} (API ${API_LVL:-?})"

# Root Manager
ROOT_MGR="Unknown / Generic"
if [ "${APATCH:-}" = "true" ]; then
    ROOT_MGR="APatch"
elif [ "${KSU:-}" = "true" ]; then
    ROOT_MGR="KernelSU"
elif [ -n "${MAGISK_VER:-}" ]; then
    ROOT_MGR="Magisk ($MAGISK_VER)"
elif [ -f /data/adb/ksu/bin/ksud ]; then
    ROOT_MGR="KernelSU"
elif [ -f /data/adb/ap/bin/apd ]; then
    ROOT_MGR="APatch"
elif [ -d /data/adb/magisk ]; then
    ROOT_MGR="Magisk"
fi
print_line "  * Root Manager    : $ROOT_MGR"
print_line "========================================"

( log_info "action.sh: completed." ) >/dev/null 2>&1 &
