#!/system/bin/sh
# shellcheck disable=SC3043,SC1091

MODDIR="${0%/*}"
. "$MODDIR/scripts/common.sh"

run_post_fs_data() {
    [ -f "$MODDIR/disable" ] && return 0
    [ -f "$TRIPPED_FILE" ] && return 0

    ensure_storage
    rm -rf "$LOCK_DIR" "$AUDIT_LOCK" 2>/dev/null
    load_config
    load_state

    log_info "early boot: post-fs-data.sh started (hwui=${HWUI_MODE}, re=${RE_MODE})."

    if [ "$COMPLETED_FLAG" != "1" ]; then
        BOOT_COUNTER=$((BOOT_COUNTER + 1))
    else
        BOOT_COUNTER=0
    fi

    if [ "$BOOT_COUNTER" -ge 3 ]; then
        log_error "bootloop guard tripped (${BOOT_COUNTER}/3); disabling module."
        save_state "0" "1" "tripped" "$LAST_CRASH_SUMMARY"
        touch "$TRIPPED_FILE" "$MODDIR/disable" 2>/dev/null
        update_card_description "Disabled: bootloop guard tripped (3/3)"
        return 0
    fi

    save_state "$BOOT_COUNTER" "0" "armed" "$LAST_CRASH_SUMMARY"

    if ! resolve_resetprop; then
        log_error "resetprop binary missing during early boot."
        update_card_description "Error: resetprop missing"
        return 1
    fi

    # -n writes property memory directly without blocking on init property_service IPC
    case "$HWUI_MODE" in
        skiavk|skiagl)
            resetprop_cmd -n debug.hwui.renderer "$HWUI_MODE"
            ;;
        default)
            log_info "HWUI mode set to ROM default; skipping debug.hwui.renderer override."
            ;;
    esac

    local native_re
    native_re=$(strip_ctrl "$(resetprop_cmd debug.renderengine.backend 2>/dev/null || get_prop_clean debug.renderengine.backend)")
    if [ "$RE_MODE" = "off" ]; then
        [ "$native_re" = "graphite" ] && log_info "preserving native RenderEngine graphite backend."
    else
        resetprop_cmd -n debug.renderengine.backend "$RE_MODE"
        if [ "$SF_BACKPRESSURE" = "1" ]; then
            resetprop_cmd -n debug.sf.latch_unsignaled 0
            resetprop_cmd -n debug.sf.enable_gl_backpressure 1
            resetprop_cmd -n debug.sf.disable_backpressure 0
        fi
    fi

    save_applied "$HWUI_MODE" "$RE_MODE" "$SF_BACKPRESSURE"
    update_card_description
    log_info "early boot: properties injected (counter=${BOOT_COUNTER}/3)."
}

run_post_fs_data
