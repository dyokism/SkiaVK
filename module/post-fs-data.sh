#!/system/bin/sh
# shellcheck disable=SC3043,SC1091

MODDIR="${0%/*}"
. "$MODDIR/util.sh"

cleanup() {
    local exit_code=$?
    if [ "$exit_code" -ne 0 ]; then
        log_error "post-fs-data.sh failed with exit code $exit_code"
    fi
}
trap cleanup EXIT

run_post_fs_data() {
    [ -f "$MODDIR/disable" ] && return 0
    [ -f "$TRIPPED_FILE" ] && return 0

    setup_persistent_storage
    # Clears orphaned lock directories left behind if an earlier session suffered an ungraceful hardware panic.
    rm -rf "$LOCK_DIR" 2>/dev/null
    log_info "early boot: post-fs-data.sh started."

    # Preserves modern Android 15/16 Skia Graphite without forcing legacy Ganesh downgrade.
    if [ "$(getprop debug.hwui.renderer 2>/dev/null)" = "skiagraphite" ]; then
        log_info "Skia Graphite active; skipping legacy skiavk injection."
        update_description "status: active (Skia Graphite)"
        return 0
    fi

    if ! resolve_resetprop; then
        log_error "resetprop binary not found in PATH or standard root directories."
        update_description "status: error (resetprop missing)"
        return 1
    fi

    local boot_counter=0
    local completed_flag=1

    if [ -f "$STATE_FILE" ]; then
        # Subshell forks are avoided here to minimize process overhead during early init.
        while IFS= read -r line || [ -n "$line" ]; do
            case "$line" in
                BOOT_COUNTER=*) boot_counter="${line#*=}" ;;
                COMPLETED_FLAG=*) completed_flag="${line#*=}" ;;
            esac
        done < "$STATE_FILE"

        case "$boot_counter" in ''|*[!0-9]*) boot_counter=0 ;; esac
        case "$completed_flag" in ''|*[!0-9]*) completed_flag=0 ;; esac
    fi

    if [ "$completed_flag" -ne 1 ]; then
        boot_counter=$((boot_counter + 1))
    else
        boot_counter=0
    fi

    write_state "$boot_counter" 0 "normal"
    log_info "boot counter: ${boot_counter}/3"

    # Caps failed boots at 3 strikes so users recover without manual fastboot/recovery intervention.
    if [ "$boot_counter" -ge 3 ]; then
        log_error "Bootloop detected! Guard triggered. Disabling module."
        write_state 0 1 "tripped"
        touch "$TRIPPED_FILE" 2>/dev/null
        touch "$MODDIR/disable" 2>/dev/null
        update_description "status: disabled (bootloop guard triggered)"
        return 0
    fi

    # Purges stale OpenGL pipeline caches once on install to prevent Adreno vkCreatePipelineCache SEGV_ACCERR.
    if [ ! -f "$PERSISTENT/.cache_purged" ]; then
        find /data/user_de /data/data -type f \( -path "*/cache/*" -o -path "*/code_cache/*" \) \( -name "*shader*" -o -name "*pipeline*" \) ! -name "*.so" ! -name "*.pb" ! -name "*.apk" -delete >/dev/null 2>&1
        touch "$PERSISTENT/.cache_purged" 2>/dev/null
        log_info "purged stale shader/pipeline caches for clean Vulkan transition."
    fi

    # -n bypasses init property_service IPC socket to prevent circular deadlocks during early boot.
    log_info "applying debug.hwui.renderer=skiavk via resetprop_cmd -n"
    resetprop_cmd -n debug.hwui.renderer skiavk

    local re_backend
    re_backend=$(get_renderengine_backend)
    if [ -n "$re_backend" ]; then
        log_info "opt-in detected, applying debug.renderengine.backend=$re_backend via resetprop_cmd -n"
        resetprop_cmd -n debug.renderengine.backend "$re_backend"
        # Enforces GPU backpressure to prevent latch-unsignaled buffer race conditions and screen flickering.
        resetprop_cmd -n debug.sf.latch_unsignaled 0
        resetprop_cmd -n debug.sf.enable_gl_backpressure 1
        resetprop_cmd -n debug.sf.disable_backpressure 0
    fi

    # getprop reads from property_service cache which can be stale before init signals boot milestones.
    local verified_renderer
    verified_renderer=$(resetprop_cmd debug.hwui.renderer 2>/dev/null)
    verified_renderer="${verified_renderer%%[[:cntrl:]]}"

    if [ "$verified_renderer" = "skiavk" ]; then
        log_info "successfully applied skiavk (early boot)"
        if [ -n "$re_backend" ]; then
            update_description "status: active (skiavk+RE) | guard: armed (${boot_counter}/3)"
        else
            update_description "status: active (skiavk) | guard: armed (${boot_counter}/3)"
        fi
    else
        log_error "failed to apply skiavk (early boot)"
        update_description "status: failed to apply skiavk"
    fi
}

run_post_fs_data
