#!/system/bin/sh
# shellcheck disable=SC3043,SC1091

MODDIR="${0%/*}"
. "$MODDIR/scripts/common.sh"

ensure_storage
update_card_description
log_info "hotinstall.sh: SkiaVK v4.0.0 activated rebootlessly."
