#!/system/bin/sh
# shellcheck disable=SC3043,SC1091

MODDIR="${MODPATH:-${0%/*}}"
if [ -f "$MODDIR/scripts/common.sh" ]; then
    . "$MODDIR/scripts/common.sh"
else
    abort "! Corrupted package: scripts/common.sh missing."
fi

run_customize() {
    local api="${API:-0}"
    [ "$api" -eq 0 ] 2>/dev/null && api=$(get_prop_clean ro.build.version.sdk)
    case "$api" in ''|*[!0-9]*) api=0 ;; esac

    if [ "$api" -lt 29 ]; then
        abort "! Requires Android 10 (API 29) or higher (detected API $api)."
    fi

    local mgr
    mgr=$(detect_manager)
    ui_print "- Root Manager: $mgr"

    local vk_prop vk_lower
    vk_prop=$(get_prop_clean ro.hardware.vulkan)
    vk_lower=$(printf '%s' "$vk_prop" | tr '[:upper:]' '[:lower:]')
    case "$vk_lower" in
        *pastel*|*swiftshader*|*lvp*|*lavapipe*|*ranchu*|*goldfish*)
            abort "! Software Vulkan emulator ($vk_prop) is not supported."
            ;;
    esac

    local driver
    driver=$(find_vulkan_driver 2>/dev/null)
    if [ -n "$driver" ]; then
        ui_print "- Vulkan HAL: ${driver##*/}"
    elif has_vulkan_feature_xml 2>/dev/null; then
        ui_print "- Vulkan HAL: XML feature declared"
    else
        abort "! Hardware Vulkan driver not detected."
    fi

    ensure_storage
    rm -f "$TRIPPED_FILE" 2>/dev/null
    save_state "0" "1" "normal" "none"

    # Mountless module: skip overlayfs/Magic Mount overhead
    touch "$MODPATH/skip_mount"

    if [ "${BOOTMODE:-false}" = "true" ] && [ "$(get_prop_clean sys.boot_completed)" = "1" ]; then
        local purged
        purged=$(purge_shader_caches)
        ui_print "- Purged ${purged:-0} stale shader/pipeline cache file(s)."
    fi

    set_perm_recursive "$MODPATH" 0 0 0755 0644
    set_perm_recursive "$MODPATH/scripts" 0 0 0755 0755
    for s in post-fs-data.sh service.sh boot-completed.sh action.sh uninstall.sh hotinstall.sh; do
        [ -f "$MODPATH/$s" ] && set_perm "$MODPATH/$s" 0 0 0755
    done

    if [ "${KSU:-}" = "true" ]; then
        export MODULE_HOT_INSTALL_REQUEST=true
        export MODULE_HOT_RUN_SCRIPT=hotinstall.sh
    fi

    local ver
    ver=$(grep -m1 '^version=' "$MODPATH/module.prop" 2>/dev/null | cut -d= -f2- | tr -d '\r\n')
    ui_print "- SkiaVK ${ver:-v4.0.1} ready. Open WebUI or reboot to apply."
}

run_customize
