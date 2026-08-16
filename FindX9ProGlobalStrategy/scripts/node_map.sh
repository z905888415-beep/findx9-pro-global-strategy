#!/system/bin/sh

SCRIPT_DIR=${0%/*}
MODDIR=${MODDIR:-$(cd "$SCRIPT_DIR/.." 2>/dev/null && pwd)}
DATA_DIR=${DATA_DIR:-/data/adb/FindX9ProOptimizer}
PROFILE_FILE=${PROFILE_FILE:-$MODDIR/config/global_strategy.conf}
[ -f "$PROFILE_FILE" ] && . "$PROFILE_FILE"
STATE_DIR="$DATA_DIR/state"
MAP_DIR="$DATA_DIR/node_map"
MAP_FILE="$MAP_DIR/policy_map.tsv"
RATE_STATE="$STATE_DIR/rate_original.tsv"
LOG_FILE="$DATA_DIR/logs/node_map.log"
mkdir -p "$MAP_DIR" "$STATE_DIR" "$DATA_DIR/logs" 2>/dev/null

log() { printf '[%s] %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$*" >> "$LOG_FILE"; }

policy_dir() {
    n="$1"
    p="/sys/devices/system/cpu/cpufreq/policy$n"
    [ -d "$p" ] && { printf '%s\n' "$p"; return; }
    printf '%s\n' ""
}

discover_actual() {
    POLICY_A=$(policy_dir 0)
    POLICY_B=$(policy_dir 4)
    POLICY_C=$(policy_dir 7)
    [ -n "$POLICY_A" ] || for p in /sys/devices/system/cpu/cpufreq/policy*; do
        [ -d "$p" ] || continue
        POLICY_A="$p"
        break
    done
    [ -n "$POLICY_B" ] || for p in /sys/devices/system/cpu/cpufreq/policy*; do
        [ -d "$p" ] || continue
        [ "$p" = "$POLICY_A" ] && continue
        POLICY_B="$p"
        break
    done
    [ -n "$POLICY_C" ] || for p in /sys/devices/system/cpu/cpufreq/policy*; do
        [ -d "$p" ] || continue
        [ "$p" = "$POLICY_A" ] && continue
        [ "$p" = "$POLICY_B" ] && continue
        POLICY_C="$p"
        break
    done
}

resolve_declared() {
    case "$1" in
        0|1) printf '%s\n' "${POLICY_A:-}" ;;
        2|4|5|6) printf '%s\n' "${POLICY_B:-${POLICY_A:-}}" ;;
        3|7) printf '%s\n' "${POLICY_C:-${POLICY_B:-${POLICY_A:-}}}" ;;
        *) printf '%s\n' "${POLICY_C:-${POLICY_B:-${POLICY_A:-}}}" ;;
    esac
}

discover() {
    discover_actual
    : > "$MAP_FILE"
    printf 'actual_policy_a\t%s\n' "${POLICY_A:-MISSING}" >> "$MAP_FILE"
    printf 'actual_policy_b\t%s\n' "${POLICY_B:-MISSING}" >> "$MAP_FILE"
    printf 'actual_policy_c\t%s\n' "${POLICY_C:-MISSING}" >> "$MAP_FILE"
    for n in 0 1 2 3 4 5 6 7; do
        p=$(resolve_declared "$n")
        printf 'declared_policy%s\t%s\n' "$n" "${p:-MISSING}" >> "$MAP_FILE"
    done
    for n in 0 1 2 3 4 5 6 7; do
        p=$(resolve_declared "$n")
        [ -n "$p" ] || continue
        for f in up_rate_limit_us down_rate_limit_us; do
            node="$p/sugov_ext/$f"
            if [ -e "$node" ]; then
                printf 'node\t%s\tpresent\t%s\tvalue\t%s\n' "$n" "$node" "$(cat "$node" 2>/dev/null)" >> "$MAP_FILE"
            else
                printf 'node\t%s\tmissing\t%s\n' "$n" "$node" >> "$MAP_FILE"
            fi
        done
    done
    log "DISCOVER actual_a=${POLICY_A:-missing} actual_b=${POLICY_B:-missing} actual_c=${POLICY_C:-missing} map=$MAP_FILE"
}

save_rate() {
    path="$1"
    [ -e "$path" ] || return 0
    [ -r "$path" ] || return 0
    [ -w "$path" ] || return 0
    grep -Fq "$path	" "$RATE_STATE" 2>/dev/null && return 0
    printf '%s\t%s\n' "$path" "$(cat "$path" 2>/dev/null)" >> "$RATE_STATE"
}

write_rate() {
    path="$1"
    value="$2"
    [ -e "$path" ] || { log "SKIP absent $path"; return 0; }
    [ -w "$path" ] || { log "SKIP readonly $path"; return 0; }
    save_rate "$path"
    printf '%s' "$value" > "$path" 2>/dev/null
    rc=$?
    log "RATE_WRITE path=$path value=$value rc=$rc"
    return "$rc"
}

boost() {
    scene="$1"
    [ "${RATE_BRIDGE_ENABLED:-0}" = "1" ] || { log "RATE_BRIDGE disabled scene=$scene"; return 0; }
    discover_actual
    case "$scene" in
        touch_scroll|launch|switch) up="${POLICY_UP_LAUNCH_US:-10}"; down="${POLICY_DOWN_LAUNCH_US:-10}" ;;
        *) up="${POLICY_UP_TOUCH_US:-10}"; down="${POLICY_DOWN_TOUCH_US:-10}" ;;
    esac
    for p in "$POLICY_A" "$POLICY_B" "$POLICY_C"; do
        [ -n "$p" ] || continue
        write_rate "$p/sugov_ext/up_rate_limit_us" "$up"
        write_rate "$p/sugov_ext/down_rate_limit_us" "$down"
    done
}

restore() {
    [ -f "$RATE_STATE" ] || return 0
    while IFS="	" read -r path value; do
        [ -n "$path" ] || continue
        [ -e "$path" ] || continue
        [ -w "$path" ] || continue
        printf '%s' "$value" > "$path" 2>/dev/null
        log "RATE_RESTORE path=$path value=$value rc=$?"
    done < "$RATE_STATE"
    : > "$RATE_STATE"
}

case "$1" in
    --discover|--probe)
        discover
        cat "$MAP_FILE"
        ;;
    --boost)
        [ -f "$MAP_FILE" ] || discover
        boost "${2:-touch_scroll}"
        ;;
    --restore)
        restore
        ;;
    *)
        echo "usage: $0 --discover | --boost SCENE | --restore" >&2
        exit 2
        ;;
esac
