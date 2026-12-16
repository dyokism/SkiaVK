#!/system/bin/sh
# shellcheck disable=SC3043,SC1091

SCRIPT_DIR="${0%/*}"
MODDIR="${SCRIPT_DIR%/*}"
. "$SCRIPT_DIR/common.sh"

je_set() {
    JE="$1"
    case "$JE" in
        *\"*|*\\*|*'	'*) JE=$(printf '%s' "$JE" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/	/\\t/g') ;;
    esac
}

read_prop_fields() {
    PROP_VER="v4.0.1"
    PROP_VC="401"
    local file="${MODDIR}/module.prop"
    local line=""
    [ -f "$file" ] || return 0
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%"$CR_CHAR"}"
        case "$line" in
            version=*) PROP_VER="${line#*=}" ;;
            versionCode=*) PROP_VC="${line#*=}" ;;
        esac
    done < "$file"
    [ -z "$PROP_VER" ] && PROP_VER="v4.0.1"
    case "$PROP_VC" in ''|*[!0-9]*) PROP_VC="401" ;; esac
}

emit_status_json() {
    ensure_storage
    load_config
    load_state
    load_applied
    resolve_resetprop 2>/dev/null || true

    local ver vc mgr model soc sdk android_rel
    read_prop_fields
    ver="$PROP_VER"
    vc="$PROP_VC"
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
    live_hwui=$(resetprop_cmd debug.hwui.renderer 2>/dev/null || getprop debug.hwui.renderer 2>/dev/null)
    live_hwui="${live_hwui%"$CR_CHAR"}"
    live_re=$(resetprop_cmd debug.renderengine.backend 2>/dev/null || getprop debug.renderengine.backend 2>/dev/null)
    live_re="${live_re%"$CR_CHAR"}"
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

    local JE="" e_ver e_mgr e_model e_soc e_sdk e_rel e_dpath e_dname e_rovk e_rohwui e_lhwui e_lre e_chwui e_cre e_ahwui e_are e_guard e_crash
    je_set "$ver"; e_ver="$JE"
    je_set "$mgr"; e_mgr="$JE"
    je_set "$model"; e_model="$JE"
    je_set "$soc"; e_soc="$JE"
    je_set "$sdk"; e_sdk="$JE"
    je_set "$android_rel"; e_rel="$JE"
    je_set "${driver_path:-none}"; e_dpath="$JE"
    je_set "$driver_name"; e_dname="$JE"
    je_set "${ro_vk:-unset}"; e_rovk="$JE"
    je_set "${ro_hwui_vk:-unset}"; e_rohwui="$JE"
    je_set "${live_hwui:-default}"; e_lhwui="$JE"
    je_set "${live_re:-default}"; e_lre="$JE"
    je_set "$HWUI_MODE"; e_chwui="$JE"
    je_set "$RE_MODE"; e_cre="$JE"
    je_set "${APPLIED_HWUI:-}"; e_ahwui="$JE"
    je_set "${APPLIED_RE:-}"; e_are="$JE"
    je_set "$GUARD_STATUS"; e_guard="$JE"
    je_set "$LAST_CRASH_SUMMARY"; e_crash="$JE"

    printf '{"version":"%s","versionCode":%s,"manager":"%s","deviceModel":"%s","soc":"%s","sdk":"%s","androidRelease":"%s","driverPath":"%s","driverName":"%s","roHardwareVulkan":"%s","roHwuiUseVulkan":"%s","liveHwui":"%s","liveRenderEngine":"%s","isGraphiteNative":%s,"cfgHwuiMode":"%s","cfgReMode":"%s","cfgSfBackpressure":%s,"appliedOnBoot":%s,"appliedHwui":"%s","appliedRe":"%s","appliedBp":%s,"needsReboot":%s,"guardStatus":"%s","guardTripped":%s,"moduleDisabled":%s,"bootCounter":%s,"lastCrashSummary":"%s"}\n' \
        "$e_ver" "$vc" "$e_mgr" "$e_model" "$e_soc" "$e_sdk" "$e_rel" \
        "$e_dpath" "$e_dname" "$e_rovk" "$e_rohwui" "$e_lhwui" "$e_lre" \
        "$is_graphite" "$e_chwui" "$e_cre" "$SF_BACKPRESSURE" "$applied_on_boot" \
        "$e_ahwui" "$e_are" "$app_bp" "$needs_reboot" "$e_guard" \
        "$guard_tripped" "$mod_disabled" "$BOOT_COUNTER" "$e_crash"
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
        printf '{"ok":true,"cfgHwuiMode":"%s","cfgReMode":"%s","cfgSfBackpressure":%s}\n' \
            "$HWUI_MODE" "$RE_MODE" "$SF_BACKPRESSURE"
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
        raw=$(settings get secure theme_customization_overlay_packages 2>/dev/null || true)
        seed=""
        style="TONAL_SPOT"
        if [ -n "$raw" ] && [ "$raw" != "null" ]; then
            seed=$(printf '%s' "$raw" | sed -n 's/.*"android\.theme\.customization\.system_palette":"\([^"]*\)".*/\1/p')
            [ -z "$seed" ] && seed=$(printf '%s' "$raw" | sed -n 's/.*"android\.theme\.customization\.accent_color":"\([^"]*\)".*/\1/p')
            parsed_style=$(printf '%s' "$raw" | sed -n 's/.*"android\.theme\.customization\.theme_style":"\([^"]*\)".*/\1/p')
            [ -n "$parsed_style" ] && style="$parsed_style"
        fi
        seed="${seed#\#}"
        case "${#seed}" in
            8) seed="${seed#??}" ;;
        esac
        case "$seed" in
            [0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]) ;;
            *) seed="" ;;
        esac
        JE=""
        je_set "$seed"; esc_seed="$JE"
        je_set "$style"; esc_style="$JE"
        printf '{"seed":"%s","style":"%s"}\n' "$esc_seed" "$esc_style"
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
