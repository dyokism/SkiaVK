#!/system/bin/sh
# shellcheck disable=SC3043,SC1091

SCRIPT_DIR="${0%/*}"
MODDIR="${SCRIPT_DIR%/*}"
. "$SCRIPT_DIR/common.sh"

json_escape() {
    printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/	/\\t/g'
}

read_prop_field() {
    local key="$1"
    local file="${MODDIR}/module.prop"
    local line=""
    [ -f "$file" ] || return 0
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            "${key}="*)
                strip_ctrl "${line#*=}"
                return 0
                ;;
        esac
    done < "$file"
}

emit_status_json() {
    ensure_storage
    load_config
    load_state
    load_applied

    local ver vc mgr model soc sdk android_rel
    ver=$(read_prop_field "version")
    vc=$(read_prop_field "versionCode")
    [ -z "$ver" ] && ver="v4.0.0"
    case "$vc" in ''|*[!0-9]*) vc="400" ;; esac
    mgr=$(detect_manager)

    model=$(get_prop_clean ro.product.model)
    soc=$(get_prop_clean ro.board.platform)
    [ -z "$soc" ] && soc=$(get_prop_clean ro.soc.model)
    [ -z "$soc" ] && soc=$(get_prop_clean ro.hardware)
    [ -z "$soc" ] && soc="unknown"
    sdk=$(get_prop_clean ro.build.version.sdk)
    android_rel=$(get_prop_clean ro.build.version.release)

    local driver_path driver_name ro_vk ro_hwui_vk
    driver_path=$(find_vulkan_driver 2>/dev/null)
    if [ -n "$driver_path" ]; then
        driver_name="${driver_path##*/}"
    elif has_vulkan_feature_xml 2>/dev/null; then
        driver_name="XML feature declared"
    else
        driver_name="not detected"
    fi
    ro_vk=$(get_prop_clean ro.hardware.vulkan)
    ro_hwui_vk=$(get_prop_clean ro.hwui.use_vulkan)

    local live_hwui live_re graphite_prop is_graphite="false"
    live_hwui=$(strip_ctrl "$(resetprop_cmd debug.hwui.renderer 2>/dev/null || get_prop_clean debug.hwui.renderer)")
    live_re=$(strip_ctrl "$(resetprop_cmd debug.renderengine.backend 2>/dev/null || get_prop_clean debug.renderengine.backend)")
    graphite_prop=$(get_prop_clean debug.renderengine.graphite)
    if [ "$live_re" = "graphite" ] || [ "$graphite_prop" = "true" ] || [ "$graphite_prop" = "1" ]; then
        is_graphite="true"
    fi

    local guard_tripped="false" mod_disabled="false" needs_reboot="false" applied_on_boot="false"
    [ -f "$TRIPPED_FILE" ] && guard_tripped="true"
    [ -f "$MODDIR/disable" ] && mod_disabled="true"

    local cur_bid
    cur_bid=$(get_boot_id)
    if [ -n "$cur_bid" ] && [ "$APPLIED_BOOT_ID" = "$cur_bid" ]; then
        applied_on_boot="true"
        [ "$HWUI_MODE" != "$APPLIED_HWUI" ] && needs_reboot="true"
        [ "$RE_MODE" != "$APPLIED_RE" ] && needs_reboot="true"
        if [ "$RE_MODE" != "off" ] && [ "$SF_BACKPRESSURE" != "$APPLIED_BP" ]; then
            needs_reboot="true"
        fi
        if { [ "$HWUI_MODE" = "skiavk" ] || [ "$HWUI_MODE" = "skiagl" ]; } && [ "$live_hwui" != "$HWUI_MODE" ]; then
            needs_reboot="true"
        fi
    else
        if [ "$HWUI_MODE" = "skiavk" ] && [ "$live_hwui" != "skiavk" ]; then
            needs_reboot="true"
        elif [ "$HWUI_MODE" = "skiagl" ] && [ "$live_hwui" != "skiagl" ]; then
            needs_reboot="true"
        elif [ "$HWUI_MODE" = "default" ] && [ -n "$live_hwui" ]; then
            needs_reboot="true"
        fi

        if [ "$RE_MODE" = "skiavkthreaded" ] && [ "$live_re" != "skiavkthreaded" ]; then
            needs_reboot="true"
        elif [ "$RE_MODE" = "skiavk" ] && [ "$live_re" != "skiavk" ]; then
            needs_reboot="true"
        elif [ "$RE_MODE" = "off" ] && { [ "$live_re" = "skiavkthreaded" ] || [ "$live_re" = "skiavk" ]; }; then
            needs_reboot="true"
        fi
    fi

    local app_bp="${APPLIED_BP:-1}"
    case "$app_bp" in 0|1) ;; *) app_bp="1" ;; esac

    printf '{'
    printf '"version":"%s",' "$(json_escape "$ver")"
    printf '"versionCode":%s,' "$vc"
    printf '"manager":"%s",' "$(json_escape "$mgr")"
    printf '"deviceModel":"%s",' "$(json_escape "$model")"
    printf '"soc":"%s",' "$(json_escape "$soc")"
    printf '"sdk":"%s",' "$(json_escape "$sdk")"
    printf '"androidRelease":"%s",' "$(json_escape "$android_rel")"
    printf '"driverPath":"%s",' "$(json_escape "${driver_path:-none}")"
    printf '"driverName":"%s",' "$(json_escape "$driver_name")"
    printf '"roHardwareVulkan":"%s",' "$(json_escape "${ro_vk:-unset}")"
    printf '"roHwuiUseVulkan":"%s",' "$(json_escape "${ro_hwui_vk:-unset}")"
    printf '"liveHwui":"%s",' "$(json_escape "${live_hwui:-default}")"
    printf '"liveRenderEngine":"%s",' "$(json_escape "${live_re:-default}")"
    printf '"isGraphiteNative":%s,' "$is_graphite"
    printf '"cfgHwuiMode":"%s",' "$(json_escape "$HWUI_MODE")"
    printf '"cfgReMode":"%s",' "$(json_escape "$RE_MODE")"
    printf '"cfgSfBackpressure":%s,' "$SF_BACKPRESSURE"
    printf '"appliedOnBoot":%s,' "$applied_on_boot"
    printf '"appliedHwui":"%s",' "$(json_escape "${APPLIED_HWUI:-}")"
    printf '"appliedRe":"%s",' "$(json_escape "${APPLIED_RE:-}")"
    printf '"appliedBp":%s,' "$app_bp"
    printf '"needsReboot":%s,' "$needs_reboot"
    printf '"guardStatus":"%s",' "$(json_escape "$GUARD_STATUS")"
    printf '"guardTripped":%s,' "$guard_tripped"
    printf '"moduleDisabled":%s,' "$mod_disabled"
    printf '"bootCounter":%s,' "$BOOT_COUNTER"
    printf '"lastCrashSummary":"%s"' "$(json_escape "$LAST_CRASH_SUMMARY")"
    printf '}\n'
}

cmd="${1:-status}"
case "$cmd" in
    status|--json)
        emit_status_json
        ;;
    set-config)
        new_hwui="${2:-}"
        new_re="${3:-}"
        new_bp="${4:-}"
        case "$new_hwui" in skiavk|skiagl|default) ;; *) printf '{"ok":false,"error":"invalid hwui mode"}\n'; exit 1 ;; esac
        case "$new_re" in off|skiavkthreaded|skiavk) ;; *) printf '{"ok":false,"error":"invalid renderengine mode"}\n'; exit 1 ;; esac
        case "$new_bp" in 0|1) ;; *) printf '{"ok":false,"error":"invalid backpressure flag"}\n'; exit 1 ;; esac
        ensure_storage
        HWUI_MODE="$new_hwui"
        RE_MODE="$new_re"
        SF_BACKPRESSURE="$new_bp"
        save_config
        log_info "config updated via ctl: hwui=${HWUI_MODE}, re=${RE_MODE}, bp=${SF_BACKPRESSURE}"
        update_card_description
        emit_status_json
        ;;
    purge-cache)
        ensure_storage
        purged=$(purge_shader_caches)
        rc=$?
        if [ "$rc" -ne 0 ]; then
            printf '{"ok":false,"error":"system not booted"}\n'
            exit 1
        fi
        log_info "purged ${purged} shader/pipeline cache file(s) via ctl."
        printf '{"ok":true,"purged":%s}\n' "${purged:-0}"
        ;;
    reset-guard)
        ensure_storage
        rm -f "$TRIPPED_FILE" "$MODDIR/disable" 2>/dev/null
        save_state "0" "1" "normal" "none"
        log_info "bootloop guard reset via ctl."
        update_card_description
        emit_status_json
        ;;
    logs)
        ensure_storage
        if [ -s "$LOG_FILE" ]; then
            tail -n 150 "$LOG_FILE"
        else
            printf 'No runtime logs recorded yet.\n'
        fi
        ;;
    clear-logs)
        ensure_storage
        : > "$LOG_FILE" 2>/dev/null
        chmod 600 "$LOG_FILE" 2>/dev/null || true
        log_info "runtime log cleared by user."
        printf '{"ok":true}\n'
        ;;
    monet)
        raw=$(settings get secure theme_customization_overlay_packages 2>/dev/null)
        seed=$(printf '%s' "$raw" | sed -n 's/.*"android.theme.customization.system_palette":"\([0-9a-fA-F]\{6,8\}\)".*/\1/p')
        if [ -z "$seed" ]; then
            seed=$(printf '%s' "$raw" | sed -n 's/.*"android.theme.customization.accent_color":"\([0-9a-fA-F]\{6,8\}\)".*/\1/p')
        fi
        case "${#seed}" in
            8) seed="${seed#??}" ;;
        esac
        style=$(printf '%s' "$raw" | sed -n 's/.*"android.theme.customization.theme_style":"\([A-Z_]*\)".*/\1/p')
        [ -z "$style" ] && style="TONAL_SPOT"
        printf '{"seed":"%s","style":"%s"}\n' "$(json_escape "$seed")" "$(json_escape "$style")"
        ;;
    reboot)
        log_info "reboot requested via ctl."
        /system/bin/svc power reboot >/dev/null 2>&1 || /system/bin/reboot >/dev/null 2>&1
        ;;
    *)
        printf '{"ok":false,"error":"unknown command"}\n'
        exit 1
        ;;
esac
