#!/system/bin/sh

# Global Strategy R6 controller for the MTK three-cluster target.
# It maps actual policy nodes, classifies scenes, observes FPSGO/MBrain/ORMS,
# protects memory under reclaim pressure, and restores every touched node.

SCRIPT_DIR=${0%/*}
MODDIR=${MODDIR:-$(cd "$SCRIPT_DIR/.." 2>/dev/null && pwd)}
DATA_DIR=${DATA_DIR:-/data/adb/FindX9ProOptimizer}
STATE_DIR="$DATA_DIR/state"
STATE_FILE="$STATE_DIR/global_original.tsv"
ACTIVE_FILE="$DATA_DIR/active_profile"
PID_FILE="$STATE_DIR/global_controller.pid"
LOG_FILE="$DATA_DIR/logs/optimizer.log"
mkdir -p "$STATE_DIR" "$DATA_DIR/logs" 2>/dev/null

log() { printf '[%s] %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$*" >> "$LOG_FILE"; }
die() { echo "optimizer: $*" >&2; log "ERROR $*"; exit 1; }
root_required() { [ "$(id -u 2>/dev/null)" = "0" ] || die 'root is required'; }
valid_number() { printf '%s' "$1" | grep -Eq '^[0-9]+([.][0-9]+)?$'; }
normalize_profile() {
    case "$1" in
        global) printf '%s' 'global_strategy' ;;
        *) printf '%s' "$1" ;;
    esac
}

save_original() {
    path="$1"
    tab=$(printf '\t')
    [ -e "$path" ] || return 0
    [ -r "$path" ] || return 0
    [ -w "$path" ] || return 0
    grep -Fq "${path}${tab}" "$STATE_FILE" 2>/dev/null && return 0
    printf '%s\t%s\n' "$path" "$(cat "$path" 2>/dev/null)" >> "$STATE_FILE"
}

write_value() {
    path="$1"
    value="$2"
    [ -e "$path" ] || { log "SKIP absent path=$path"; return 0; }
    [ -w "$path" ] || { log "SKIP readonly path=$path"; return 0; }
    printf '%s' "$value" > "$path" 2>/dev/null
    rc=$?
    log "SET path=$path value=$value rc=$rc"
    return "$rc"
}

save_targets() {
    [ -f "$STATE_FILE" ] && return 0
    : > "$STATE_FILE" || die 'state file create failed'
    save_original /proc/sys/vm/swappiness
    save_original /dev/cpuctl/top-app/cpu.uclamp.min
    save_original /dev/cpuctl/top-app/cpu.uclamp.latency_sensitive
    save_original /dev/cpuctl/foreground/cpu.uclamp.min
    save_original /dev/cpuctl/foreground/cpu.uclamp.latency_sensitive
    save_original /dev/cpuctl/camera/cpu.uclamp.min
    save_original /dev/cpuctl/camera-daemon/cpu.uclamp.min
    chmod 0600 "$STATE_FILE" 2>/dev/null
}

load_profile() {
    profile=$(normalize_profile "$1")
    PROFILE_FILE="$MODDIR/config/$profile.conf"
    [ -f "$PROFILE_FILE" ] || die "unknown profile=$profile"
    . "$PROFILE_FILE"
    APPS_FILE="$MODDIR/config/apps.conf"
    [ -f "$APPS_FILE" ] && . "$APPS_FILE"
    [ "${OPTIMIZER_ENABLED:-0}" = "1" ] || die "profile analyzer-only=$profile"
    valid_number "${BASE_SWAPPINESS:-}" || die 'invalid BASE_SWAPPINESS'
    valid_number "${SCENE_DESKTOP_TOP:-}" || die 'invalid SCENE_DESKTOP_TOP'
    valid_number "${SCENE_TOUCH_TOP:-}" || die 'invalid SCENE_TOUCH_TOP'
}

apply_base() {
    write_value /proc/sys/vm/swappiness "${BASE_SWAPPINESS:-60}"
    write_value /dev/cpuctl/top-app/cpu.uclamp.min "${SCENE_DESKTOP_TOP:-5.00}"
    write_value /dev/cpuctl/top-app/cpu.uclamp.latency_sensitive "${SCENE_LATENCY:-0}"
    write_value /dev/cpuctl/foreground/cpu.uclamp.min "${SCENE_FOREGROUND_IDLE:-0.00}"
    write_value /dev/cpuctl/foreground/cpu.uclamp.latency_sensitive "${SCENE_LATENCY:-0}"
    write_value /dev/cpuctl/camera/cpu.uclamp.min "${CAMERA_UCLAMP_MIN:-5.00}"
    write_value /dev/cpuctl/camera-daemon/cpu.uclamp.min "${CAMERA_DAEMON_UCLAMP_MIN:-2.00}"
}

restore_original() {
    [ -f "$STATE_FILE" ] || return 0
    tab=$(printf '\t')
    while IFS="$tab" read -r path value; do
        [ -n "$path" ] || continue
        write_value "$path" "$value"
    done < "$STATE_FILE"
}

stop_controller() {
    if [ -f "$PID_FILE" ]; then
        pid=$(cat "$PID_FILE" 2>/dev/null)
        case "$pid" in ''|*[!0-9]*) ;; *) kill "$pid" 2>/dev/null || true; sleep 1 ;; esac
        rm -f "$PID_FILE" 2>/dev/null
    fi
}

apply_profile() {
    profile="$1"
    load_profile "$profile"
    root_required
    stop_controller
    save_targets
    sh "$SCRIPT_DIR/node_map.sh" --discover >> "$LOG_FILE" 2>&1
    apply_base
    printf '%s\n' "$profile" > "$ACTIVE_FILE"
    chmod 0600 "$ACTIVE_FILE" 2>/dev/null
    log "APPLY profile=$profile"
    if [ "${NO_DAEMON:-}" != '--no-daemon' ] && [ "${ENGINE_ENABLED:-0}" = "1" ]; then
        nohup setsid sh "$SCRIPT_DIR/global_controller.sh" --daemon "$profile" \
            </dev/null >> "$DATA_DIR/logs/global_controller.log" 2>&1 &
        log 'ENGINE launch requested'
    fi
}

restore_all() {
    root_required
    stop_controller
    rm -f "$ACTIVE_FILE" 2>/dev/null
    sh "$SCRIPT_DIR/fpsgo_bridge.sh" --restore >> "$LOG_FILE" 2>&1
    sh "$SCRIPT_DIR/node_map.sh" --restore >> "$LOG_FILE" 2>&1
    restore_original
    log 'RESTORE complete'
    echo 'global strategy restored to saved baseline'
}

case "$1" in
    --apply)
        NO_DAEMON="${3:-}"
        profile_arg=$(normalize_profile "${2:-global_strategy}")
        apply_profile "$profile_arg"
        echo "global strategy applied: $profile_arg"
        ;;
    --restore)
        restore_all
        ;;
    --daemon)
        profile_arg=$(normalize_profile "${2:-global_strategy}")
        load_profile "$profile_arg"
        exec sh "$SCRIPT_DIR/global_controller.sh" --daemon "$profile_arg"
        ;;
    *)
        echo "usage: $0 --apply global_strategy [--no-daemon] | --restore | --daemon global_strategy" >&2
        exit 2
        ;;
 esac
