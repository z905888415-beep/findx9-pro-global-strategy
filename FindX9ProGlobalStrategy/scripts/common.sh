#!/system/bin/sh

SCRIPT_DIR=${0%/*}
MODDIR=${MODDIR:-$(cd "$SCRIPT_DIR/.." 2>/dev/null && pwd)}
DATA_DIR=${DATA_DIR:-/data/adb/FindX9ProOptimizer}
PROFILE=${PROFILE:-stock}
PROFILE_FILE=${PROFILE_FILE:-$MODDIR/config/$PROFILE.conf}

if [ -f "$PROFILE_FILE" ]; then
    . "$PROFILE_FILE"
fi

CAMERA_PACKAGE=${CAMERA_PACKAGE:-com.oplus.camera}
APP_A_PACKAGE=${APP_A_PACKAGE:-com.ss.android.ugc.aweme}
APP_B_PACKAGE=${APP_B_PACKAGE:-com.tencent.mm}
SAMPLE_INTERVAL_SEC=${SAMPLE_INTERVAL_SEC:-2}
DESKTOP_SEC=${DESKTOP_SEC:-30}
CAMERA_SEC=${CAMERA_SEC:-30}
AFTER_CAMERA_SEC=${AFTER_CAMERA_SEC:-10}
APP_A_SEC=${APP_A_SEC:-20}
APP_B_SEC=${APP_B_SEC:-20}

RUN_ID=${RUN_ID:-$(date '+%Y%m%d_%H%M%S')}
RUN_DIR=${RUN_DIR:-$DATA_DIR/runs/$RUN_ID}
mkdir -p "$RUN_DIR" "$RUN_DIR/stages" 2>/dev/null

ts() {
    date '+%Y-%m-%dT%H:%M:%S%z'
}

log_line() {
    printf '[%s] %s\n' "$(ts)" "$*" >> "$RUN_DIR/run.log"
}

first_pid() {
    pidof "$1" 2>/dev/null | cut -d ' ' -f 1
}

get_focus() {
    dumpsys activity activities 2>/dev/null \
        | grep -m 1 'mFocusedApp=' \
        | sed -n 's/.* u0 \([^ ]*\).*/\1/p'
}

get_meminfo_value() {
    awk -v key="$1" '$1 == key ":" {print $2; exit}' /proc/meminfo 2>/dev/null
}

get_vmstat_value() {
    awk -v key="$1" '$1 == key {print $2; exit}' /proc/vmstat 2>/dev/null
}

get_psi_avg10() {
    awk -v kind="$1" '$1 == kind {for (i=2;i<=NF;i++) if ($i ~ /^avg10=/) {sub("avg10=", "", $i); print $i; exit}}' \
        /proc/pressure/memory 2>/dev/null
}

zone_temp() {
    wanted="$1"
    for z in /sys/class/thermal/thermal_zone*; do
        [ -f "$z/type" ] || continue
        [ "$(cat "$z/type" 2>/dev/null)" = "$wanted" ] || continue
        cat "$z/temp" 2>/dev/null
    done | tail -n 1
}

capture_logcat() {
    target="$1"
    logcat -d -b all -v threadtime -t 5000 > "$target" 2>&1
    grep -iE 'camera|cameraserver|camerahalserver|lmkd|lowmemory|oom|anr|jank|SurfaceFlinger|RenderThread|OsenseKillAction' \
        "$target" > "${target%.txt}_filtered.txt" 2>/dev/null
}

ensure_root() {
    [ "$(id -u 2>/dev/null)" = "0" ] || {
        log_line "ERROR: root is required; uid=$(id -u 2>/dev/null)"
        return 1
    }
    return 0
}
