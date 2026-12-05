#!/system/bin/sh
# shellcheck disable=SC3043,SC1091

MODDIR="${0%/*}"
. "$MODDIR/scripts/common.sh"

NO_WAIT=0
[ "${1:-}" = "--no-wait" ] && NO_WAIT=1

# Launch standalone WebUI viewer when available (ideal for Magisk)
if [ "$NO_WAIT" -eq 0 ]; then
    if pm path io.github.a13e300.ksuwebui >/dev/null 2>&1; then
        am start -n "io.github.a13e300.ksuwebui/.WebUIActivity" -e id "$MODID" >/dev/null 2>&1 && exit 0
    fi
    if pm path com.dergoogler.mmrl.wx >/dev/null 2>&1; then
        am start -n "com.dergoogler.mmrl.wx/.ui.activity.webui.WebUIActivity" -e MOD_ID "$MODID" >/dev/null 2>&1 && exit 0
    fi
fi

print_line() {
    if command -v ui_print >/dev/null 2>&1; then
        ui_print "$1"
    else
        printf '%s\n' "$1"
    fi
}

ensure_storage
load_config
load_state

live_hwui=$(strip_ctrl "$(resetprop_cmd debug.hwui.renderer 2>/dev/null || get_prop_clean debug.hwui.renderer)")
live_re=$(strip_ctrl "$(resetprop_cmd debug.renderengine.backend 2>/dev/null || get_prop_clean debug.renderengine.backend)")
driver=$(find_vulkan_driver 2>/dev/null)
driver_disp="not detected"
if [ -n "$driver" ]; then
    driver_disp="${driver##*/}"
elif has_vulkan_feature_xml 2>/dev/null; then
    driver_disp="XML feature declared"
fi
mgr=$(detect_manager)
ver=$(grep -m1 '^version=' "$MODDIR/module.prop" 2>/dev/null | cut -d= -f2- | tr -d '\r\n')
[ -z "$ver" ] && ver="v4.0.0"

print_line "SkiaVK ${ver}"
print_line "hwui         : ${live_hwui:-default} (cfg: ${HWUI_MODE})"
print_line "renderengine : ${live_re:-default} (cfg: ${RE_MODE})"
print_line "driver       : ${driver_disp}"
print_line "manager      : ${mgr}"
print_line "guard        : ${GUARD_STATUS} (${BOOT_COUNTER}/3)"

if [ -f "$TRIPPED_FILE" ] || [ -f "$MODDIR/disable" ]; then
    rm -f "$TRIPPED_FILE" "$MODDIR/disable" 2>/dev/null
    save_state "0" "1" "normal" "$LAST_CRASH_SUMMARY"
    update_card_description
    log_info "action.sh: bootloop guard reset by user."
    print_line "[!] Bootloop guard reset. Reboot to re-apply."
else
    print_line "Tip: Open the SkiaVK WebUI button for full controls."
    log_info "action.sh: displayed status card."
fi

# Prevent root manager Action sheet from auto-closing before output is read
if [ "$NO_WAIT" -eq 0 ]; then
    sleep 4
fi
