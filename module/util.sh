#!/system/bin/sh
# shellcheck disable=SC3043,SC2034

MODDIR="${MODDIR:-${0%/*}}"
PERSISTENT="${PERSISTENT:-/data/adb/modules_config/skia_vulkan}"
LEGACY_PERSISTENT="${LEGACY_PERSISTENT:-/data/adb/skia_vulkan}"
STATE_FILE="$PERSISTENT/boot_state"
LOG_FILE="$PERSISTENT/skia_vulkan.log"
TRIPPED_FILE="$PERSISTENT/guard_tripped"
RE_CONFIG="$PERSISTENT/renderengine"
LEGACY_RE_CONFIG="$PERSISTENT/enable_renderengine"

ensure_dir() {
    [ -n "$PERSISTENT" ] || PERSISTENT="/data/adb/modules_config/skia_vulkan"
    [ -d "$PERSISTENT" ] || { mkdir -p "$PERSISTENT" && chmod 700 "$PERSISTENT"; } 2>/dev/null
}

get_timestamp() {
    if [ -f /proc/uptime ]; then
        local uptime
        read -r uptime _ < /proc/uptime
        echo "${uptime}s"
    else
        date "+%Y-%m-%d %H:%M:%S"
    fi
}

log_info() {
    ensure_dir
    echo "[$(get_timestamp)]: [INFO] $1" >> "$LOG_FILE" 2>/dev/null
    if [ -w /dev/kmsg ]; then
        echo "<6>skia_vulkan: $1" >> /dev/kmsg 2>/dev/null
    fi
}

log_warn() {
    ensure_dir
    echo "[$(get_timestamp)]: [WARN] $1" >> "$LOG_FILE" 2>/dev/null
    if [ -w /dev/kmsg ]; then
        echo "<4>skia_vulkan: $1" >> /dev/kmsg 2>/dev/null
    fi
}

log_err() {
    ensure_dir
    echo "[$(get_timestamp)]: [ERROR] $1" >> "$LOG_FILE" 2>/dev/null
    if [ -w /dev/kmsg ]; then
        echo "<3>skia_vulkan: $1" >> /dev/kmsg 2>/dev/null
    fi
}

has_resetprop() {
    command -v resetprop >/dev/null 2>&1 && return 0
    for p in \
        /data/adb/ksu/bin/resetprop \
        /data/adb/magisk/resetprop \
        /data/adb/ap/bin/resetprop \
        /sbin/resetprop \
        /debug_ramdisk/resetprop \
        /system/bin/resetprop; do
        [ -x "$p" ] && return 0
    done
    if command -v magisk >/dev/null 2>&1 || [ -x /data/adb/magisk/magisk ] || [ -x /debug_ramdisk/magisk ] || [ -x /sbin/magisk ]; then
        return 0
    fi
    return 1
}

resetprop_cmd() {
    if command -v resetprop >/dev/null 2>&1; then
        resetprop "$@"
        return $?
    fi
    for p in \
        /data/adb/ksu/bin/resetprop \
        /data/adb/magisk/resetprop \
        /data/adb/ap/bin/resetprop \
        /sbin/resetprop \
        /debug_ramdisk/resetprop \
        /system/bin/resetprop; do
        if [ -x "$p" ]; then
            "$p" "$@"
            return $?
        fi
    done
    if command -v magisk >/dev/null 2>&1; then
        magisk resetprop "$@"
        return $?
    fi
    for m in /data/adb/magisk/magisk /debug_ramdisk/magisk /sbin/magisk; do
        if [ -x "$m" ]; then
            "$m" resetprop "$@"
            return $?
        fi
    done
    return 127
}

RESETPROP="resetprop"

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
        /vendor/odm/lib64/hw/libvulkan_*.so \
        /vendor/odm/lib/hw/libvulkan_*.so \
        /vendor/lib64/egl/vulkan.*.so \
        /vendor/lib/egl/vulkan.*.so \
        /vendor/lib64/egl/libvulkan_*.so \
        /vendor/lib/egl/libvulkan_*.so \
        /vendor/lib64/vulkan.*.so \
        /vendor/lib/vulkan.*.so \
        /vendor/lib64/libvulkan_*.so \
        /vendor/lib/libvulkan_*.so \
        /system/lib64/hw/vulkan.*.so \
        /system/lib/hw/vulkan.*.so \
        /system/lib64/hw/libvulkan_*.so \
        /system/lib/hw/libvulkan_*.so; do
        if [ -f "$lib" ]; then
            local lib_lower
            lib_lower=$(printf '%s' "$lib" | tr '[:upper:]' '[:lower:]')
            case "$lib_lower" in
                *pastel*|*swiftshader*|*lvp*|*lavapipe*|*ranchu*|*goldfish*)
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
        if [ -f "$xml" ]; then
            return 0
        fi
    done
    return 1
}

# Atomic write-then-rename to prevent partial module.prop on hard crashes.
update_description() {
    local desc="$1"
    [ -f "$MODDIR/module.prop" ] || return 1
    local tmp="$MODDIR/module.prop.tmp.$$"

    if grep -v '^description=' "$MODDIR/module.prop" > "$tmp" && echo "description=$desc" >> "$tmp"; then
        chmod 644 "$tmp" 2>/dev/null
        chcon --reference="$MODDIR/module.prop" "$tmp" 2>/dev/null || true
        if mv -f "$tmp" "$MODDIR/module.prop" 2>/dev/null || { cp -f "$tmp" "$MODDIR/module.prop" && rm -f "$tmp"; }; then
            return 0
        fi
    fi

    log_err "prop update failed"
    rm -f "$tmp" 2>/dev/null
    return 1
}

# POSIX rename guarantees bootloop state isn't partially written if the device hard-crashes.
write_state() {
    local boot_counter="$1"
    local completed_flag="$2"
    local guard_status="${3:-normal}"
    ensure_dir
    local tmp="${STATE_FILE}.tmp.$$"
    if printf "BOOT_COUNTER=%s\nCOMPLETED_FLAG=%s\nGUARD_STATUS=%s\n" \
        "$boot_counter" "$completed_flag" "$guard_status" > "$tmp" 2>/dev/null; then
        if mv -f "$tmp" "$STATE_FILE" 2>/dev/null; then
            return 0
        fi
    fi
    rm -f "$tmp" 2>/dev/null
    return 1
}
