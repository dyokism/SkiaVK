#!/system/bin/sh
# shellcheck disable=SC3043

MODDIR=${0%/*}
. "$MODDIR/util.sh"

cleanup() {
    local exit_code=$?
    if [ "$exit_code" -ne 0 ]; then
        log_err "post-fs-data.sh failed with exit code $exit_code"
    fi
}
trap cleanup EXIT

# Wrap execution in a function because sourcing files in some root managers can cause premature exits.
run_post_fs_data() {
    [ -f "$MODDIR/disable" ] && return 0
    [ -f "$TRIPPED_FILE" ] && return 0

    ensure_dir
    echo "=== SkiaVK Boot Log ===" > "$LOG_FILE" 2>/dev/null
    log_info "early boot: post-fs-data.sh started."

    if ! has_resetprop; then
        log_err "resetprop binary not found in PATH or standard directories."
        update_description "status: error (resetprop missing)"
        return 1
    fi

    local BOOT_COUNTER=0
    local COMPLETED_FLAG=1
    if [ -f "$STATE_FILE" ]; then
        # Avoid subshell forks during early init phase where timing is critical.
        while IFS= read -r line; do
            case "$line" in
                BOOT_COUNTER=*) BOOT_COUNTER="${line#*=}" ;;
                COMPLETED_FLAG=*) COMPLETED_FLAG="${line#*=}" ;;
            esac
        done < "$STATE_FILE"
        
        case "$BOOT_COUNTER" in ''|*[!0-9]*) BOOT_COUNTER=0 ;; esac
        case "$COMPLETED_FLAG" in ''|*[!0-9]*) COMPLETED_FLAG=0 ;; esac
    fi

    if [ "$COMPLETED_FLAG" -ne 1 ]; then
        BOOT_COUNTER=$((BOOT_COUNTER + 1))
    else
        BOOT_COUNTER=0
    fi

    COMPLETED_FLAG=0
    write_state "$BOOT_COUNTER" "$COMPLETED_FLAG" "normal"
    log_info "boot counter: ${BOOT_COUNTER}/3"

    # Limit to 3 failed boots to prevent permanent soft-bricks.
    if [ "$BOOT_COUNTER" -ge 3 ]; then
        log_err "Bootloop detected! Disabling module."
        write_state 0 1 "tripped"
        touch "$TRIPPED_FILE" 2>/dev/null
        touch "$MODDIR/disable"
        update_description "status: disabled (bootloop guard triggered)"
        return 0
    fi

    log_info "applying debug.hwui.renderer=skiavk via resetprop_cmd -n"
    resetprop_cmd -n debug.hwui.renderer skiavk

    local RE_BACKEND
    RE_BACKEND=$(get_renderengine_backend)
    if [ -n "$RE_BACKEND" ]; then
        log_info "opt-in found, applying debug.renderengine.backend=$RE_BACKEND"
        resetprop_cmd -n debug.renderengine.backend "$RE_BACKEND"
    fi

    # getprop reads from property_service cache which can be stale during early boot.
    local VERIFIED_RENDERER
    VERIFIED_RENDERER=$(resetprop_cmd debug.hwui.renderer 2>/dev/null)
    VERIFIED_RENDERER="${VERIFIED_RENDERER%%[[:cntrl:]]}"
    
    if [ "$VERIFIED_RENDERER" = "skiavk" ]; then
        log_info "successfully applied skiavk (early boot)"
        if [ -n "$RE_BACKEND" ]; then
            update_description "status: active (skiavk+RE) | guard: armed (${BOOT_COUNTER}/3)"
        else
            update_description "status: active (skiavk) | guard: armed (${BOOT_COUNTER}/3)"
        fi
    else
        log_err "failed to apply skiavk (early boot)"
        update_description "status: failed to apply skiavk"
    fi
}

run_post_fs_data
