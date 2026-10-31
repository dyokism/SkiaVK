#!/system/bin/sh
# shellcheck disable=SC3043,SC1091

MODDIR="${0%/*}"
. "$MODDIR/util.sh"

cleanup() {
    local exit_code=$?
    if [ "$exit_code" -ne 0 ]; then
        log_error "service.sh failed with exit code $exit_code"
    fi
}
trap cleanup EXIT

run_service() {
    if [ -f "$MODDIR/disable" ] || [ -f "$TRIPPED_FILE" ]; then
        log_info "late boot: module disabled or tripped, exiting."
        return 0
    fi

    log_info "late boot: waiting for boot completion..."

    local timeout=120
    local elapsed=0
    local boot_val=""

    # Periodic polling avoids resetprop -w which hangs indefinitely if the property_service socket stalls.
    while true; do
        boot_val=$(getprop sys.boot_completed 2>/dev/null)
        boot_val="${boot_val%%[[:cntrl:]]}"
        [ "$boot_val" = "1" ] && break

        boot_val=$(resetprop_cmd sys.boot_completed 2>/dev/null)
        boot_val="${boot_val%%[[:cntrl:]]}"
        [ "$boot_val" = "1" ] && break

        # Disarm on timeout so slow ROM boots or broken sys.boot_completed broadcasts do not trigger a false trip.
        if [ "$elapsed" -ge "$timeout" ]; then
            log_warn "boot completion timeout reached (${elapsed}s)."
            write_state 0 1 "timeout"
            update_description "status: boot timeout (120s) | guard: disarmed"
            return 0
        fi
        sleep 2
        elapsed=$((elapsed + 2))
    done

    # Preserves modern Android 15/16 Skia Graphite without forcing legacy Ganesh downgrade.
    if [ "$(getprop debug.hwui.renderer 2>/dev/null)" = "skiagraphite" ]; then
        write_state 0 1 "normal"
        update_description "status: active (Skia Graphite) | boot: normal"
        log_info "late boot: Skia Graphite confirmed active."
        return 0
    fi

    if ! resolve_resetprop; then
        log_error "resetprop not found during late boot."
        write_state 0 1 "normal"
        update_description "status: error (resetprop missing)"
        return 1
    fi

    # Allows proprietary OEM post-boot scripts (Xiaomi HyperOS / Samsung) to finish before auditing.
    sleep 5

    log_info "late boot: boot completed, verifying renderer state..."

    # Re-apply properties in case OEM late-stage vendor services forcefully reverted HWUI to OpenGL.
    local active_renderer
    active_renderer=$(resetprop_cmd debug.hwui.renderer 2>/dev/null)
    active_renderer="${active_renderer%%[[:cntrl:]]}"
    if [ "$active_renderer" != "skiavk" ]; then
        log_warn "late boot: override detected ($active_renderer), re-applying skiavk"
        resetprop_cmd -n debug.hwui.renderer skiavk
    fi

    local re_backend
    re_backend=$(get_renderengine_backend)
    if [ -n "$re_backend" ]; then
        local active_re
        active_re=$(resetprop_cmd debug.renderengine.backend 2>/dev/null)
        active_re="${active_re%%[[:cntrl:]]}"
        if [ "$active_re" != "$re_backend" ]; then
            log_warn "late boot: RE override detected ($active_re), re-applying $re_backend"
            resetprop_cmd -n debug.renderengine.backend "$re_backend"
            resetprop_cmd -n debug.sf.latch_unsignaled 0
            resetprop_cmd -n debug.sf.enable_gl_backpressure 1
            resetprop_cmd -n debug.sf.disable_backpressure 0
        fi
    fi

    # Immediately rolls back if a fatal GPU driver crash occurred during boot initialization.
    if logcat -b crash -d 2>/dev/null | grep -qE "VK_ERROR_DEVICE_LOST|CreateQGLCProgram|vkCreatePipelineCache"; then
        log_error "Fatal GPU driver crash detected in logcat; rolling back to skiagl."
        resetprop_cmd -n debug.hwui.renderer skiagl
        [ -n "$re_backend" ] && resetprop_cmd -n debug.renderengine.backend skiaglthreaded
        write_state 0 1 "tripped"
        touch "$TRIPPED_FILE" "$MODDIR/disable" 2>/dev/null
        update_description "status: disabled (driver crash detected)"
        return 0
    fi

    write_state 0 1 "normal"
    log_info "late boot: bootloop guard disarmed."

    local final_renderer
    final_renderer=$(resetprop_cmd debug.hwui.renderer 2>/dev/null)
    final_renderer="${final_renderer%%[[:cntrl:]]}"
    local final_re=""
    if [ -n "$re_backend" ]; then
        final_re=$(resetprop_cmd debug.renderengine.backend 2>/dev/null)
        final_re="${final_re%%[[:cntrl:]]}"
    fi

    if [ "$final_renderer" = "skiavk" ]; then
        if [ -n "$re_backend" ] && [ "$final_re" = "$re_backend" ]; then
            update_description "status: active (skiavk+RE) | boot: normal"
            log_info "successfully enforced skiavk+RE renderer (late boot)"
        else
            update_description "status: active (skiavk) | boot: normal"
            log_info "successfully enforced skiavk renderer (late boot)"
        fi
    else
        update_description "status: failed to apply skiavk | boot: normal"
        log_error "failed to enforce skiavk renderer (late boot)"
    fi
}

run_service
