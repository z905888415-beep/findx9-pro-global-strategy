#!/system/bin/sh

SCRIPT_DIR=${0%/*}
MODDIR=${MODDIR:-$(cd "$SCRIPT_DIR/.." 2>/dev/null && pwd)}
DATA_DIR=${DATA_DIR:-/data/adb/FindX9ProOptimizer}
PROFILE_FILE=${PROFILE_FILE:-$MODDIR/config/global_strategy.conf}
[ -f "$PROFILE_FILE" ] && . "$PROFILE_FILE"
STATE_DIR="$DATA_DIR/state"
STATE_FILE="$STATE_DIR/fpsgo_original.tsv"
LOG_FILE="$DATA_DIR/logs/fpsgo_bridge.log"
mkdir -p "$STATE_DIR" "$DATA_DIR/logs" 2>/dev/null

log() { printf '[%s] %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$*" >> "$LOG_FILE"; }

save_original() {
    path="$1"
    [ -e "$path" ] || return 0
    [ -r "$path" ] || return 0
    [ -w "$path" ] || return 0
    grep -Fq "$path	" "$STATE_FILE" 2>/dev/null && return 0
    printf '%s\t%s\n' "$path" "$(cat "$path" 2>/dev/null)" >> "$STATE_FILE"
}

write_node() {
    path="$1"
    value="$2"
    [ -e "$path" ] || { log "SKIP absent path=$path"; return 0; }
    [ -w "$path" ] || { log "SKIP readonly path=$path"; return 0; }
    save_original "$path"
    printf '%s' "$value" > "$path" 2>/dev/null
    rc=$?
    log "WRITE path=$path value=$value rc=$rc"
    return "$rc"
}

probe() {
    echo "FPSGO_BRIDGE_ENABLED=${FPSGO_BRIDGE_ENABLED:-0}"
    echo "FPSGO_SERVICE=$(getprop init.svc.fpsgo 2>/dev/null)"
    echo "MBRAIN_SERVICE=$(getprop init.svc.mtk-mbrain 2>/dev/null)"
    echo "ORMS_SERVICE=$(getprop init.svc.vendor.oplus.orms 2>/dev/null)"
    echo "URCC_SERVICE=$(getprop init.svc.vendor.urcc 2>/dev/null)"
    for p in /sys/module/mtk_fpsgo_v8/parameters/exp_fps_raw_enable /sys/module/mtk_fpsgo_v8/parameters/exp_fps_disp_enable /sys/kernel/fpsgo/common/fpsgo_enable; do
        if [ -e "$p" ]; then echo "$p=$(cat "$p" 2>/dev/null)"; else echo "$p=MISSING"; fi
    done
}

apply_scene() {
    scene="$1"
    [ "${FPSGO_BRIDGE_ENABLED:-0}" = "1" ] || { log "DISABLED scene=$scene"; return 0; }
    case "$scene" in
        touch_scroll|scroll|launch|switch|camera|video|game)
            write_node /sys/module/mtk_fpsgo_v8/parameters/exp_fps_raw_enable "${FPSGO_RAW_ENABLE:-1}"
            write_node /sys/module/mtk_fpsgo_v8/parameters/exp_fps_disp_enable "${FPSGO_DISPLAY_ENABLE:-1}"
            ;;
        *)
            log "OBSERVE_ONLY scene=$scene"
            ;;
    esac
    log "STACK_HINT scene=$scene fpsgo=$(getprop init.svc.fpsgo 2>/dev/null) mbrain=$(getprop init.svc.mtk-mbrain 2>/dev/null) orms=$(getprop init.svc.vendor.oplus.orms 2>/dev/null) urcc=$(getprop init.svc.vendor.urcc 2>/dev/null)"
}

restore() {
    [ -f "$STATE_FILE" ] || return 0
    while IFS="	" read -r path value; do
        [ -n "$path" ] || continue
        [ -e "$path" ] || continue
        [ -w "$path" ] || continue
        printf '%s' "$value" > "$path" 2>/dev/null
        log "RESTORE path=$path value=$value rc=$?"
    done < "$STATE_FILE"
    : > "$STATE_FILE"
}

case "$1" in
    --probe) probe ;;
    --apply) apply_scene "${2:-switch}" ;;
    --restore) restore ;;
    *) echo "usage: $0 --probe | --apply SCENE | --restore" >&2; exit 2 ;;
esac
