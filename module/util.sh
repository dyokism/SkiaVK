#!/system/bin/sh
# shellcheck disable=SC3043,SC2034

MODDIR="${MODDIR:-${0%/*}}"
MODID="skia_vulkan"

# Root managers isolate runtime data in modules_config; /data/adb/<id> collides with manager namespaces.
PERSISTENT="/data/adb/modules_config/${MODID}"
LEGACY_PERSISTENT="/data/adb/${MODID}"
STATE_FILE="${PERSISTENT}/boot_state"
LOG_FILE="${PERSISTENT}/${MODID}.log"
LOCK_DIR="${PERSISTENT}/state.lock"
TRIPPED_FILE="${PERSISTENT}/guard_tripped"
RE_CONFIG="${PERSISTENT}/renderengine"
LEGACY_RE_CONFIG="${PERSISTENT}/enable_renderengine"
RESETPROP_BIN=""

setup_persistent_storage() {
    [ -d "$PERSISTENT" ] || { mkdir -p "$PERSISTENT" && chmod 700 "$PERSISTENT"; } 2>/dev/null
    # Preserves user configuration across upgrades from legacy versions without manual reconfiguration.
    if [ -d "$LEGACY_PERSISTENT" ] && [ "$LEGACY_PERSISTENT" != "$PERSISTENT" ] && [ "$LEGACY_PERSISTENT" != "/data/adb" ]; then
        cp -af "${LEGACY_PERSISTENT}/." "$PERSISTENT/" 2>/dev/null
        rm -rf "$LEGACY_PERSISTENT" 2>/dev/null
    fi
    [ -f "$LOG_FILE" ] && chmod 600 "$LOG_FILE" 2>/dev/null
    [ -f "$STATE_FILE" ] && chmod 600 "$STATE_FILE" 2>/dev/null
}

get_uptime() {
    # RTC is unsynchronized during early boot; reading /proc/uptime prevents false 1970-01-01 timestamps.
    if [ -f /proc/uptime ]; then
        local uptime_sec rest
        read -r uptime_sec rest < /proc/uptime 2>/dev/null
        printf '%ss' "${uptime_sec%%.*}"
    else
        date "+%Y-%m-%d %H:%M:%S"
    fi
}

log_info() {
    setup_persistent_storage
    local ts
    ts=$(get_uptime)
    local msg="[${ts}][${MODID}][INFO]: $*"
    # Teeing to /dev/kmsg keeps log lines in the kernel ring buffer so crash forensics survive in dmesg.
    [ -w /dev/kmsg ] && printf '<6>%s\n' "$msg" > /dev/kmsg 2>/dev/null
    printf '%s\n' "$msg" >> "$LOG_FILE" 2>/dev/null
}

log_warn() {
    setup_persistent_storage
    local ts
    ts=$(get_uptime)
    local msg="[${ts}][${MODID}][WARN]: $*"
    [ -w /dev/kmsg ] && printf '<4>%s\n' "$msg" > /dev/kmsg 2>/dev/null
    printf '%s\n' "$msg" >> "$LOG_FILE" 2>/dev/null
}

log_error() {
    setup_persistent_storage
    local ts
    ts=$(get_uptime)
    local msg="[${ts}][${MODID}][ERROR]: $*"
    [ -w /dev/kmsg ] && printf '<3>%s\n' "$msg" > /dev/kmsg 2>/dev/null
    printf '%s\n' "$msg" >> "$LOG_FILE" 2>/dev/null
}

resolve_resetprop() {
    [ -n "$RESETPROP_BIN" ] && return 0
    # Search known binary locations because PATH differs across Magisk, KernelSU, and APatch rootfs hooks.
    if command -v resetprop >/dev/null 2>&1; then
        RESETPROP_BIN="$(command -v resetprop)"
        return 0
    fi
    for p in \
        /data/adb/ksu/bin/resetprop \
        /data/adb/magisk/resetprop \
        /data/adb/ap/bin/resetprop \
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
    for m in /data/adb/magisk/magisk /debug_ramdisk/magisk /sbin/magisk; do
        if [ -x "$m" ]; then
            RESETPROP_BIN="$m resetprop"
            return 0
        fi
    done
    return 1
}

resetprop_cmd() {
    resolve_resetprop || return 127
    $RESETPROP_BIN "$@"
}

acquire_lock() {
    local timeout="${1:-5}"
    local count=0
    setup_persistent_storage
    # Toybox/Busybox ash lacks flock; mkdir is an atomic VFS primitive across all Android filesystems.
    while ! mkdir "$LOCK_DIR" 2>/dev/null; do
        sleep 1
        count=$((count + 1))
        # Recovers from abandoned locks if the system suffered a sudden reboot mid-operation.
        if [ "$count" -ge "$timeout" ]; then
            rm -rf "$LOCK_DIR" 2>/dev/null
            mkdir "$LOCK_DIR" 2>/dev/null && return 0
            return 1
        fi
    done
    return 0
}

release_lock() {
    rm -rf "$LOCK_DIR" 2>/dev/null
}

write_state() {
    local boot_counter="$1"
    local completed_flag="$2"
    local guard_status="${3:-normal}"
    setup_persistent_storage
    acquire_lock 5 || return 1
    local tmp_file="${STATE_FILE}.tmp.$$"
    # Staging to a PID-tagged file before renaming guarantees zero-byte truncation never occurs on power-cut.
    if printf "BOOT_COUNTER=%s\nCOMPLETED_FLAG=%s\nGUARD_STATUS=%s\n" \
        "$boot_counter" "$completed_flag" "$guard_status" > "$tmp_file" 2>/dev/null; then
        chmod 600 "$tmp_file" 2>/dev/null
        if mv -f "$tmp_file" "$STATE_FILE" 2>/dev/null; then
            release_lock
            return 0
        fi
    fi
    rm -f "$tmp_file" 2>/dev/null
    release_lock
    return 1
}

read_state() {
    local key="$1"
    local default_val="${2:-}"
    [ -f "$STATE_FILE" ] || { printf '%s\n' "$default_val"; return 1; }
    local val
    val=$(grep "^${key}=" "$STATE_FILE" 2>/dev/null | head -n 1 | cut -d= -f2-)
    if [ -n "$val" ]; then
        printf '%s\n' "$val"
        return 0
    fi
    printf '%s\n' "$default_val"
    return 1
}

update_description() {
    local new_desc="$1"
    local prop_file="${MODDIR}/module.prop"
    [ -f "$prop_file" ] || return 1
    local tmp_file="${prop_file}.tmp.$$"

    # In-place sed -i truncates module.prop if interrupted; atomic replacement preserves file integrity.
    if grep -v '^description=' "$prop_file" > "$tmp_file" 2>/dev/null; then
        printf 'description=%s\n' "$new_desc" >> "$tmp_file"
        chmod 644 "$tmp_file" 2>/dev/null
        # Inherits the security context so root manager background daemons do not hit SELinux avc denials.
        chcon --reference="$prop_file" "$tmp_file" 2>/dev/null || true
        if mv -f "$tmp_file" "$prop_file" 2>/dev/null || { cp -f "$tmp_file" "$prop_file" && rm -f "$tmp_file"; }; then
            return 0
        fi
    fi
    rm -f "$tmp_file" 2>/dev/null
    return 1
}

get_renderengine_backend() {
    local cfg_file=""
    if [ -f "$RE_CONFIG" ]; then
        cfg_file="$RE_CONFIG"
    elif [ -f "$LEGACY_RE_CONFIG" ]; then
        cfg_file="$LEGACY_RE_CONFIG"
    elif [ -f "$LEGACY_PERSISTENT/enable_renderengine" ]; then
        cfg_file="$LEGACY_PERSISTENT/enable_renderengine"
    elif [ -f "$LEGACY_PERSISTENT/renderengine" ]; then
        cfg_file="$LEGACY_PERSISTENT/renderengine"
    else
        return 1
    fi

    local raw_val=""
    [ -s "$cfg_file" ] && read -r raw_val < "$cfg_file" 2>/dev/null
    raw_val=$(printf '%s' "$raw_val" | tr -d '\r\n[:cntrl:]')
    raw_val="${raw_val#"${raw_val%%[! ]*}"}"
    raw_val="${raw_val%"${raw_val##*[! ]}"}"

    local val_lower
    val_lower=$(printf '%s' "$raw_val" | tr '[:upper:]' '[:lower:]')

    case "$val_lower" in
        0|"false"|"off"|"disable"|"disabled"|"no"|"none")
            return 1
            ;;
        ""|"1"|"true"|"on"|"enable"|"enabled"|"default")
            echo "skiavkthreaded"
            return 0
            ;;
        *)
            local sanitized
            sanitized=$(printf '%s' "$raw_val" | tr -cd 'a-zA-Z0-9_-')
            if [ -n "$sanitized" ]; then
                echo "$sanitized"
                return 0
            fi
            return 1
            ;;
    esac
}

find_vulkan_driver() {
    local lib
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
        /vendor/lib/egl/vulkan.*.so \
        /vendor/lib64/vulkan.*.so \
        /vendor/lib/vulkan.*.so; do
        if [ -f "$lib" ]; then
            local lib_lower
            lib_lower=$(printf '%s' "$lib" | tr '[:upper:]' '[:lower:]')
            # CPU-based software emulators cause extreme latency and trigger framework watchdogs if used for HWUI.
            case "$lib_lower" in
                *pastel*|*swiftshader*|*lvp*|*lavapipe*|*ranchu*|*goldfish*)
                    continue
                    ;;
            esac
            printf '%s\n' "$lib"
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
        if [ -f "$xml" ]; then
            return 0
        fi
    done
    return 1
}
