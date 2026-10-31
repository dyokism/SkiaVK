#!/system/bin/sh
# shellcheck disable=SC3043,SC1091

MODDIR="${0%/*}"
. "$MODDIR/util.sh"

setup_persistent_storage

print_line() {
    if command -v ui_print >/dev/null 2>&1; then
        ui_print "$1"
    else
        printf '%s\n' "$1"
    fi
}

is_tripped=0
if [ -f "$TRIPPED_FILE" ]; then
    is_tripped=1
elif [ -f "$STATE_FILE" ]; then
    if grep -q "GUARD_STATUS=tripped" "$STATE_FILE" 2>/dev/null; then
        is_tripped=1
    fi
fi

# Dynamically parse version from module.prop to avoid stale hardcoded values
mod_version=""
if [ -f "$MODDIR/module.prop" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            version=*) mod_version="${line#*=}" ; break ;;
        esac
    done < "$MODDIR/module.prop"
fi
mod_version="${mod_version%%[[:cntrl:]]}"
[ -z "$mod_version" ] && mod_version="unknown"

hwui_val=$(resetprop_cmd debug.hwui.renderer 2>/dev/null || getprop debug.hwui.renderer 2>/dev/null)
hwui_val="${hwui_val%%[[:cntrl:]]}"
[ -z "$hwui_val" ] && hwui_val="default (OpenGL)"

re_val=$(resetprop_cmd debug.renderengine.backend 2>/dev/null || getprop debug.renderengine.backend 2>/dev/null)
re_val="${re_val%%[[:cntrl:]]}"
[ -z "$re_val" ] && re_val="default"

detected_driver=$(find_vulkan_driver 2>/dev/null)
driver_val=""
if [ -n "$detected_driver" ]; then
    driver_val="${detected_driver##*/}"
elif has_vulkan_feature_xml 2>/dev/null; then
    driver_val="XML feature declared"
else
    driver_val="not detected"
fi

soc_platform=$(getprop ro.board.platform 2>/dev/null)
[ -z "$soc_platform" ] && soc_platform=$(getprop ro.soc.model 2>/dev/null)
[ -z "$soc_platform" ] && soc_platform=$(getprop ro.hardware 2>/dev/null)
soc_platform="${soc_platform%%[[:cntrl:]]}"
[ -z "$soc_platform" ] && soc_platform="Unknown"

api_lvl=$(getprop ro.build.version.sdk 2>/dev/null)
api_lvl="${api_lvl%%[[:cntrl:]]}"
platform_val="${soc_platform} (API ${api_lvl:-?})"

root_mgr="Unknown"
if [ "${APATCH:-}" = "true" ] || [ -f /data/adb/ap/bin/apd ]; then
    root_mgr="APatch"
elif [ "${KSU:-}" = "true" ] || [ -f /data/adb/ksu/bin/ksud ]; then
    root_mgr="KernelSU"
elif [ -n "${MAGISK_VER:-}" ] || [ -d /data/adb/magisk ]; then
    root_mgr="Magisk"
fi

boot_counter=$(read_state "BOOT_COUNTER" "0")

if [ "$is_tripped" -eq 1 ]; then
    guard_disp="tripped (disabled)"
else
    guard_disp="normal (${boot_counter:-0}/3)"
fi

# The Linux kernel pipe buffer is 64KB; unbounded stdout deadlocks manager UI readers in pipe_write().
diag_file="${PERSISTENT}/diagnostics.txt"
{
    printf '=== SkiaVK Diagnostics Dump ===\n'
    printf 'Timestamp       : %s\n' "$(date "+%Y-%m-%d %H:%M:%S" 2>/dev/null || get_uptime)"
    printf 'Version         : %s\n' "$mod_version"
    printf 'HWUI Renderer   : %s\n' "$hwui_val"
    printf 'RenderEngine    : %s\n' "$re_val"
    printf 'Vulkan Driver   : %s\n' "${detected_driver:-none}"
    printf 'ro.hardware.vk  : %s\n' "$(getprop ro.hardware.vulkan 2>/dev/null)"
    printf 'SoC Platform    : %s\n' "$soc_platform"
    printf 'Android SDK     : %s\n' "${api_lvl:-?}"
    printf 'Root Manager    : %s\n' "$root_mgr"
    printf 'Guard Tripped   : %s\n' "$is_tripped"
    printf 'Boot Counter    : %s\n' "$boot_counter"
    printf 'State File:\n'
    [ -f "$STATE_FILE" ] && cat "$STATE_FILE" 2>/dev/null
} > "$diag_file" 2>/dev/null
chmod 600 "$diag_file" 2>/dev/null

# Terminal webviews in root managers misalign Unicode box glyphs; plain key-values format consistently.
print_line "SkiaVK"
print_line "version      : $mod_version"
print_line "renderer     : $hwui_val"
print_line "renderengine : $re_val"
print_line "driver       : $driver_val"
print_line "platform     : $platform_val"
print_line "manager      : $root_mgr"
print_line "guard        : $guard_disp"

if [ "$is_tripped" -eq 1 ]; then
    write_state 0 1 "normal"
    rm -f "$TRIPPED_FILE" "$MODDIR/disable" 2>/dev/null
    log_info "action.sh: bootloop guard reset by user."
    re_backend=$(get_renderengine_backend)
    if [ -n "$re_backend" ]; then
        update_description "status: active (skiavk+RE) | guard: reset"
    else
        update_description "status: active (skiavk) | guard: reset"
    fi
    print_line "[!] Bootloop guard reset: module re-enabled. Please reboot."
fi

# Forked completion log is detached to allow the manager action runner thread to terminate immediately.
( log_info "action.sh completed." ) >/dev/null 2>&1 &
