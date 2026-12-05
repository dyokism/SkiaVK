#!/system/bin/sh
# shellcheck disable=SC3043,SC1091

MODDIR="${0%/*}"
. "$MODDIR/scripts/common.sh"

run_service() {
    [ -f "$MODDIR/disable" ] && return 0
    [ -f "$TRIPPED_FILE" ] && return 0

    ensure_storage
    local timeout=120
    local elapsed=0

    while [ "$(get_prop_clean sys.boot_completed)" != "1" ]; do
        if [ "$elapsed" -ge "$timeout" ]; then
            log_warn "late boot: sys.boot_completed timeout (${timeout}s); disarming guard."
            save_state "0" "1" "timeout" "$LAST_CRASH_SUMMARY"
            update_card_description "Timeout: boot wait exceeded 120s | Guard disarmed"
            return 0
        fi
        sleep 2
        elapsed=$((elapsed + 2))
    done

    # Allow OEM late-boot vendor services to settle before auditing HWUI
    sleep 3
    complete_boot_audit
}

run_service
