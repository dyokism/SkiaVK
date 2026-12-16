#!/system/bin/sh
# shellcheck disable=SC3043,SC2034,SC1091

MODID="skia_vulkan"
MODDIR="${MODDIR:-${0%/*}}"

PERSISTENT_DIR="/data/adb/skia_vulkan"
LEGACY_CONFIG_DIR="/data/adb/modules_config/${MODID}"
CONFIG_FILE="${PERSISTENT_DIR}/config.env"
STATE_FILE="${PERSISTENT_DIR}/state.env"
APPLIED_FILE="${PERSISTENT_DIR}/applied.env"
LOG_FILE="${PERSISTENT_DIR}/skiavk.log"
DESC_CACHE_FILE="${PERSISTENT_DIR}/last_desc"
LOCK_DIR="${PERSISTENT_DIR}/state.lock"
AUDIT_LOCK="${PERSISTENT_DIR}/audit.lock"
TRIPPED_FILE="${PERSISTENT_DIR}/guard_tripped"

RESETPROP_BIN=""
STORAGE_READY="0"
CR_CHAR=$(printf '\r')

HWUI_MODE="skiavk"
RE_MODE="off"
SF_BACKPRESSURE="1"

BOOT_COUNTER="0"
COMPLETED_FLAG="1"
GUARD_STATUS="normal"
LAST_CRASH_SUMMARY="none"

APPLIED_BOOT_ID=""
APPLIED_HWUI=""
APPLIED_RE=""
APPLIED_BP=""

detect_manager() {
    if [ "${KSU:-}" = "true" ] || [ -x /data/adb/ksu/bin/ksud ]; then
        echo "KernelSU"
    elif [ "${APATCH:-}" = "true" ] || [ -x /data/adb/ap/bin/apd ]; then
        echo "APatch"
    elif [ -n "${MAGISK_VER_CODE:-}" ] || [ -n "${MAGISK_VER:-}" ] || [ -d /data/adb/magisk ]; then
        echo "Magisk"
    else
        echo "Unknown"
    fi
}

strip_ctrl() {
    local val="${1%"$CR_CHAR"}"
    case "$val" in
        *[[:cntrl:]]*) printf '%s' "$val" | tr -d '\r\n[:cntrl:]' ;;
        *) printf '%s' "$val" ;;
    esac
}

get_prop_clean() {
    local val
    val=$(getprop "$1" 2>/dev/null)
    val="${val%"$CR_CHAR"}"
    case "$val" in
        *[[:cntrl:]]*) printf '%s' "$val" | tr -d '\r\n[:cntrl:]' ;;
        *) echo "$val" ;;
    esac
}

resolve_resetprop() {
    [ -n "$RESETPROP_BIN" ] && return 0
    local p
    if command -v resetprop >/dev/null 2>&1; then
        RESETPROP_BIN="$(command -v resetprop)"
        return 0
    fi
    for p in \
        /data/adb/ksu/bin/resetprop \
        /data/adb/ap/bin/resetprop \
        /data/adb/magisk/resetprop \
        /sbin/resetprop \
        /debug_ramdisk/resetprop \
        /system/bin/resetprop; do
        if [ -x "$p" ]; then
            RESETPROP_BIN="$p"
            return 0
        fi
    done
    if command -v magisk >/dev/null 2>&1; then
        RESETPROP_BIN="magisk resetprop"
        return 0
    elif command -v ksud >/dev/null 2>&1; then
        RESETPROP_BIN="ksud resetprop"
        return 0
    fi
    return 1
}

resetprop_cmd() {
    resolve_resetprop || return 127
    # shellcheck disable=SC2086
    $RESETPROP_BIN "$@"
}

get_uptime() {
    if [ -f /proc/uptime ]; then
        local up rest
        read -r up rest < /proc/uptime 2>/dev/null
        echo "${up%%.*}s"
    else
        date "+%Y-%m-%d %H:%M:%S" 2>/dev/null || echo '0s'
    fi
}

get_boot_id() {
    local bid=""
    if [ -r /proc/sys/kernel/random/boot_id ]; then
        read -r bid < /proc/sys/kernel/random/boot_id 2>/dev/null
    fi
    bid="${bid%"$CR_CHAR"}"
    echo "$bid"
}

load_applied() {
    APPLIED_BOOT_ID=""
    APPLIED_HWUI=""
    APPLIED_RE=""
    APPLIED_BP=""
    [ -f "$APPLIED_FILE" ] || return 0
    local line
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%"$CR_CHAR"}"
        case "$line" in
            *[[:cntrl:]]*) line=$(printf '%s' "$line" | tr -d '\r\n[:cntrl:]') ;;
        esac
        case "$line" in
            APPLIED_BOOT_ID=*) APPLIED_BOOT_ID="${line#*=}" ;;
            APPLIED_HWUI=*) APPLIED_HWUI="${line#*=}" ;;
            APPLIED_RE=*) APPLIED_RE="${line#*=}" ;;
            APPLIED_BP=*) APPLIED_BP="${line#*=}" ;;
        esac
    done < "$APPLIED_FILE"
}

save_applied() {
    local bid
    bid=$(get_boot_id)
    local tmp_file="${APPLIED_FILE}.tmp.$$"
    if printf 'APPLIED_BOOT_ID=%s\nAPPLIED_HWUI=%s\nAPPLIED_RE=%s\nAPPLIED_BP=%s\n' \
        "$bid" "$1" "$2" "$3" > "$tmp_file" 2>/dev/null; then
        chmod 600 "$tmp_file" 2>/dev/null || true
        mv -f "$tmp_file" "$APPLIED_FILE" 2>/dev/null && return 0
    fi
    rm -f "$tmp_file" 2>/dev/null
    return 1
}

ensure_storage() {
    [ "$STORAGE_READY" = "1" ] && return 0
    if [ ! -d "$PERSISTENT_DIR" ]; then
        mkdir -p "$PERSISTENT_DIR" 2>/dev/null || true
        chmod 700 "$PERSISTENT_DIR" 2>/dev/null || true
    fi

    # Migrate legacy v3.0.0 storage from /data/adb/modules_config/skia_vulkan
    if [ -d "$LEGACY_CONFIG_DIR" ]; then
        if [ ! -f "$CONFIG_FILE" ]; then
            local re_src=""
            if [ -f "$LEGACY_CONFIG_DIR/renderengine" ]; then
                re_src="$LEGACY_CONFIG_DIR/renderengine"
            elif [ -f "$LEGACY_CONFIG_DIR/enable_renderengine" ]; then
                re_src="$LEGACY_CONFIG_DIR/enable_renderengine"
            fi
            if [ -n "$re_src" ]; then
                local raw_re=""
                [ -s "$re_src" ] && read -r raw_re < "$re_src" 2>/dev/null
                raw_re=$(printf '%s' "$raw_re" | tr -d '\r\n[:cntrl:] ' | tr '[:upper:]' '[:lower:]')
                case "$raw_re" in
                    ""|"1"|"true"|"on"|"enable"|"enabled"|"default"|"skiavkthreaded") RE_MODE="skiavkthreaded" ;;
                    "skiavk") RE_MODE="skiavk" ;;
                    *) RE_MODE="off" ;;
                esac
                save_config
            fi
        fi
        if [ -f "$LEGACY_CONFIG_DIR/guard_tripped" ] && [ ! -f "$TRIPPED_FILE" ]; then
            touch "$TRIPPED_FILE" 2>/dev/null || true
        fi
        rm -rf "$LEGACY_CONFIG_DIR" 2>/dev/null || true
    fi

    if [ ! -f "$CONFIG_FILE" ]; then
        save_config
    fi

    STORAGE_READY="1"
}

rotate_log_if_needed() {
    [ -f "$LOG_FILE" ] || return 0
    local sz
    sz=$(wc -c < "$LOG_FILE" 2>/dev/null)
    # shellcheck disable=SC2086
    set -- $sz
    sz="${1:-0}"
    case "$sz" in ''|*[!0-9]*) sz=0 ;; esac
    if [ "$sz" -gt 65536 ]; then
        local tmp_log="${LOG_FILE}.tmp.$$"
        tail -c 32768 "$LOG_FILE" > "$tmp_log" 2>/dev/null && mv -f "$tmp_log" "$LOG_FILE" 2>/dev/null
        rm -f "$tmp_log" 2>/dev/null
        chmod 600 "$LOG_FILE" 2>/dev/null || true
    fi
}

log_msg() {
    local level="$1"
    local prio="$2"
    shift 2
    ensure_storage
    rotate_log_if_needed
    local ts msg
    ts=$(get_uptime)
    msg="[${ts}][${MODID}][${level}]: $*"
    [ -w /dev/kmsg ] && printf '<%s>%s\n' "$prio" "$msg" > /dev/kmsg 2>/dev/null || true
    if [ ! -f "$LOG_FILE" ]; then
        : > "$LOG_FILE" 2>/dev/null || true
        chmod 600 "$LOG_FILE" 2>/dev/null || true
    fi
    printf '%s\n' "$msg" >> "$LOG_FILE" 2>/dev/null || true
}

log_info()  { log_msg "INFO" "6" "$@"; }
log_warn()  { log_msg "WARN" "4" "$@"; }
log_error() { log_msg "ERROR" "3" "$@"; }

acquire_lock() {
    local timeout="${1:-5}"
    local count=0
    while ! mkdir "$LOCK_DIR" 2>/dev/null; do
        sleep 1
        count=$((count + 1))
        if [ "$count" -ge "$timeout" ]; then
            rm -rf "$LOCK_DIR" 2>/dev/null
            mkdir "$LOCK_DIR" 2>/dev/null && return 0
            return 1
        fi
    done
    return 0
}

release_lock() {
    rm -rf "$LOCK_DIR" 2>/dev/null || true
}

load_config() {
    HWUI_MODE="skiavk"
    RE_MODE="off"
    SF_BACKPRESSURE="1"
    [ -f "$CONFIG_FILE" ] || return 0
    local line
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%"$CR_CHAR"}"
        case "$line" in
            *[[:cntrl:]]*) line=$(printf '%s' "$line" | tr -d '\r\n[:cntrl:]') ;;
        esac
        case "$line" in
            HWUI_MODE=*) HWUI_MODE="${line#*=}" ;;
            RE_MODE=*) RE_MODE="${line#*=}" ;;
            SF_BACKPRESSURE=*) SF_BACKPRESSURE="${line#*=}" ;;
        esac
    done < "$CONFIG_FILE"
    case "$HWUI_MODE" in skiavk|skiagl|default) ;; *) HWUI_MODE="skiavk" ;; esac
    case "$RE_MODE" in off|skiavkthreaded|skiavk) ;; *) RE_MODE="off" ;; esac
    case "$SF_BACKPRESSURE" in 0|1) ;; *) SF_BACKPRESSURE="1" ;; esac
}

save_config() {
    local tmp_file="${CONFIG_FILE}.tmp.$$"
    if printf 'HWUI_MODE=%s\nRE_MODE=%s\nSF_BACKPRESSURE=%s\n' \
        "$HWUI_MODE" "$RE_MODE" "$SF_BACKPRESSURE" > "$tmp_file" 2>/dev/null; then
        chmod 600 "$tmp_file" 2>/dev/null || true
        mv -f "$tmp_file" "$CONFIG_FILE" 2>/dev/null && return 0
    fi
    rm -f "$tmp_file" 2>/dev/null
    return 1
}

load_state() {
    BOOT_COUNTER="0"
    COMPLETED_FLAG="1"
    GUARD_STATUS="normal"
    LAST_CRASH_SUMMARY="none"
    [ -f "$STATE_FILE" ] || return 0
    local line
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%"$CR_CHAR"}"
        case "$line" in
            *[[:cntrl:]]*) line=$(printf '%s' "$line" | tr -d '\r\n[:cntrl:]') ;;
        esac
        case "$line" in
            BOOT_COUNTER=*) BOOT_COUNTER="${line#*=}" ;;
            COMPLETED_FLAG=*) COMPLETED_FLAG="${line#*=}" ;;
            GUARD_STATUS=*) GUARD_STATUS="${line#*=}" ;;
            LAST_CRASH_SUMMARY=*) LAST_CRASH_SUMMARY="${line#*=}" ;;
        esac
    done < "$STATE_FILE"
    case "$BOOT_COUNTER" in ''|*[!0-9]*) BOOT_COUNTER="0" ;; esac
    case "$COMPLETED_FLAG" in ''|*[!0-9]*) COMPLETED_FLAG="1" ;; esac
    [ -z "$GUARD_STATUS" ] && GUARD_STATUS="normal"
    [ -z "$LAST_CRASH_SUMMARY" ] && LAST_CRASH_SUMMARY="none"
}

save_state() {
    BOOT_COUNTER="${1:-$BOOT_COUNTER}"
    COMPLETED_FLAG="${2:-$COMPLETED_FLAG}"
    GUARD_STATUS="${3:-$GUARD_STATUS}"
    LAST_CRASH_SUMMARY="${4:-$LAST_CRASH_SUMMARY}"
    acquire_lock 5 || return 1
    local tmp_file="${STATE_FILE}.tmp.$$"
    if printf 'BOOT_COUNTER=%s\nCOMPLETED_FLAG=%s\nGUARD_STATUS=%s\nLAST_CRASH_SUMMARY=%s\n' \
        "$BOOT_COUNTER" "$COMPLETED_FLAG" "$GUARD_STATUS" "$LAST_CRASH_SUMMARY" > "$tmp_file" 2>/dev/null; then
        chmod 600 "$tmp_file" 2>/dev/null || true
        if mv -f "$tmp_file" "$STATE_FILE" 2>/dev/null; then
            release_lock
            return 0
        fi
    fi
    rm -f "$tmp_file" 2>/dev/null
    release_lock
    return 1
}

update_card_description() {
    local custom_desc="${1:-}"
    local desc="$custom_desc"
    if [ -z "$desc" ]; then
        load_config
        load_state
        if [ -f "$TRIPPED_FILE" ] || [ -f "$MODDIR/disable" ]; then
            desc="Disabled: bootloop guard tripped (${BOOT_COUNTER}/3)"
        else
            local re_label="default"
            [ "$RE_MODE" != "off" ] && re_label="$RE_MODE"
            desc="Active: ${HWUI_MODE} | RE: ${re_label} | Guard: ${BOOT_COUNTER}/3"
        fi
    fi

    local prev=""
    if [ -r "$DESC_CACHE_FILE" ]; then
        IFS= read -r prev < "$DESC_CACHE_FILE" 2>/dev/null || true
    fi
    [ "$prev" = "$desc" ] && return 0

    # KernelSU native card override (requires KSU_MODULE when called outside ksud)
    local ksu_bin=""
    if [ -x /data/adb/ksu/bin/ksud ]; then
        ksu_bin="/data/adb/ksu/bin/ksud"
    elif command -v ksud >/dev/null 2>&1; then
        ksu_bin="$(command -v ksud)"
    fi
    if [ -n "$ksu_bin" ]; then
        if KSU_MODULE="$MODID" "$ksu_bin" module config set override.description "$desc" >/dev/null 2>&1; then
            printf '%s\n' "$desc" > "$DESC_CACHE_FILE" 2>/dev/null || true
            chmod 600 "$DESC_CACHE_FILE" 2>/dev/null || true
            return 0
        fi
    fi

    # Atomic module.prop update for Magisk / APatch / MMRL fallback
    local prop_file="${MODDIR}/module.prop"
    if [ -f "$prop_file" ]; then
        local tmp_file="${prop_file}.tmp.$$"
        if grep -v '^description=' "$prop_file" > "$tmp_file" 2>/dev/null; then
            printf 'description=%s\n' "$desc" >> "$tmp_file"
            chmod 644 "$tmp_file" 2>/dev/null || true
            chcon --reference="$prop_file" "$tmp_file" 2>/dev/null || true
            mv -f "$tmp_file" "$prop_file" 2>/dev/null || { cp -f "$tmp_file" "$prop_file" && rm -f "$tmp_file"; }
        fi
        rm -f "$tmp_file" 2>/dev/null
    fi

    printf '%s\n' "$desc" > "$DESC_CACHE_FILE" 2>/dev/null || true
    chmod 600 "$DESC_CACHE_FILE" 2>/dev/null || true
}

find_vulkan_driver() {
    local lib lib_lower
    for lib in \
        /vendor/lib64/hw/vulkan.*.so \
        /vendor/lib/hw/vulkan.*.so \
        /vendor/lib64/hw/libvulkan_*.so \
        /vendor/lib/hw/libvulkan_*.so \
        /odm/lib64/hw/vulkan.*.so \
        /odm/lib/hw/vulkan.*.so \
        /odm/lib64/hw/libvulkan_*.so \
        /odm/lib/hw/libvulkan_*.so \
        /vendor/odm/lib64/hw/vulkan.*.so \
        /vendor/odm/lib/hw/vulkan.*.so \
        /vendor/lib64/egl/vulkan.*.so \
        /vendor/lib/egl/vulkan.*.so; do
        if [ -f "$lib" ]; then
            case "$lib" in
                *[Pp][Aa][Ss][Tt][Ee][Ll]*|*[Ss][Ww][Ii][Ff][Tt][Ss][Hh][Aa][Dd][Ee][Rr]*|*[Ll][Vv][Pp]*|*[Ll][Aa][Vv][Aa][Pp][Ii][Pp][Ee]*|*[Rr][Aa][Nn][Cc][Hh][Uu]*|*[Gg][Oo][Ll][Dd][Ff][Ii][Ss][Hh]*)
                    continue
                    ;;
            esac
            echo "$lib"
            return 0
        fi
    done
    return 1
}

has_vulkan_feature_xml() {
    local xml
    for xml in \
        /vendor/etc/permissions/android.hardware.vulkan*.xml \
        /system/etc/permissions/android.hardware.vulkan*.xml \
        /odm/etc/permissions/android.hardware.vulkan*.xml \
        /vendor/odm/etc/permissions/android.hardware.vulkan*.xml \
        /product/etc/permissions/android.hardware.vulkan*.xml \
        /system_ext/etc/permissions/android.hardware.vulkan*.xml; do
        [ -f "$xml" ] && return 0
    done
    return 1
}

purge_shader_caches() {
    local count=0
    local list_file="${PERSISTENT_DIR}/purge.$$"
    if [ "$(get_prop_clean sys.boot_completed)" != "1" ]; then
        printf '0\n'
        return 1
    fi
    find /data/user_de /data/data -type f \
        \( -path "*/cache/*" -o -path "*/code_cache/*" \) \
        \( -name "*shader*" -o -name "*pipeline*" \) \
        ! -name "*.so" ! -name "*.pb" ! -name "*.apk" \
        -print -exec rm -f {} + > "$list_file" 2>/dev/null || true
    if [ -s "$list_file" ]; then
        count=$(wc -l < "$list_file" 2>/dev/null | tr -d ' ')
    fi
    rm -f "$list_file" 2>/dev/null
    case "$count" in ''|*[!0-9]*) count=0 ;; esac
    printf '%s\n' "$count"
    return 0
}

scan_gpu_crashes() {
    local match
    match=$(logcat -b crash -d -t 200 2>/dev/null | grep -E "VK_ERROR_DEVICE_LOST|CreateQGLCProgram|vkCreatePipelineCache" | tail -n 1)
    match=$(strip_ctrl "$match")
    if [ -n "$match" ]; then
        printf '%.120s\n' "$match"
    else
        printf 'none\n'
    fi
}

complete_boot_audit() {
    [ -f "$MODDIR/disable" ] && return 0
    [ -f "$TRIPPED_FILE" ] && return 0

    ensure_storage

    # Serialize concurrent service.sh + boot-completed.sh audit runs on KSU/APatch
    local wait_c=0
    while ! mkdir "$AUDIT_LOCK" 2>/dev/null; do
        sleep 1
        wait_c=$((wait_c + 1))
        if [ "$wait_c" -ge 5 ]; then
            rm -rf "$AUDIT_LOCK" 2>/dev/null
            mkdir "$AUDIT_LOCK" 2>/dev/null || return 0
            break
        fi
    done

    load_config
    load_state

    if [ "$COMPLETED_FLAG" = "1" ] && [ "$GUARD_STATUS" = "normal" ]; then
        rm -rf "$AUDIT_LOCK" 2>/dev/null || true
        return 0
    fi

    if resolve_resetprop; then
        if [ "$HWUI_MODE" = "skiavk" ] || [ "$HWUI_MODE" = "skiagl" ]; then
            local live_hwui
            live_hwui=$(strip_ctrl "$(resetprop_cmd debug.hwui.renderer 2>/dev/null)")
            if [ "$live_hwui" != "$HWUI_MODE" ]; then
                log_warn "late boot: OEM override detected (${live_hwui:-empty}); re-applying ${HWUI_MODE}"
                resetprop_cmd -n debug.hwui.renderer "$HWUI_MODE"
            fi
        fi
    else
        log_error "late boot: resetprop missing"
    fi

    local crash_info
    crash_info=$(scan_gpu_crashes)
    if [ "$crash_info" != "none" ]; then
        log_warn "late boot: passive crash buffer notice: ${crash_info}"
    fi

    save_state "0" "1" "normal" "$crash_info"
    update_card_description
    log_info "late boot: boot completed, guard disarmed (hwui=${HWUI_MODE}, re=${RE_MODE})."
    rm -rf "$AUDIT_LOCK" 2>/dev/null || true
}
