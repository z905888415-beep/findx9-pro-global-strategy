#!/system/bin/sh

SCRIPT_DIR=${0%/*}
. "$SCRIPT_DIR/common.sh"

snapshot() {
    dir="${1:-$RUN_DIR/camera_snapshot}"
    mkdir -p "$dir" 2>/dev/null
    {
        echo "timestamp=$(ts)"
        echo "focus=$(get_focus)"
        echo "=== process ids ==="
        for name in "$CAMERA_PACKAGE" cameraserver camerahalserver; do
            echo "$name=$(pidof "$name" 2>/dev/null)"
        done
        echo "=== camera process status ==="
        pid=$(first_pid "$CAMERA_PACKAGE")
        if [ -n "$pid" ]; then
            cat "/proc/$pid/status" 2>/dev/null
            cat "/proc/$pid/smaps_rollup" 2>/dev/null
            echo "oom_score_adj=$(cat "/proc/$pid/oom_score_adj" 2>/dev/null)"
            echo "oom_score=$(cat "/proc/$pid/oom_score" 2>/dev/null)"
        fi
        echo "=== camera meminfo ==="
        dumpsys meminfo "$CAMERA_PACKAGE" -S 2>&1
        echo "=== camera service ==="
        dumpsys media.camera 2>&1
        echo "=== camera exit info ==="
        dumpsys activity exit-info "$CAMERA_PACKAGE" 2>&1
    } > "$dir/camera.txt" 2>&1
}

line() {
    pid=$(first_pid "$CAMERA_PACKAGE")
    pss=0
    swap_pss=0
    rss=0
    oom_adj=
    oom_score=
    if [ -n "$pid" ]; then
        pss=$(awk '/^Pss:/ {print $2; exit}' "/proc/$pid/smaps_rollup" 2>/dev/null)
        swap_pss=$(awk '/^SwapPss:/ {print $2; exit}' "/proc/$pid/smaps_rollup" 2>/dev/null)
        rss=$(awk '/^VmRSS:/ {print $2; exit}' "/proc/$pid/status" 2>/dev/null)
        oom_adj=$(cat "/proc/$pid/oom_score_adj" 2>/dev/null)
        oom_score=$(cat "/proc/$pid/oom_score" 2>/dev/null)
    fi
    printf 'ts=%s focus=%s camera_pid=%s camera_pss_kb=%s camera_swap_pss_kb=%s camera_rss_kb=%s camera_oom_adj=%s camera_oom_score=%s\n' \
        "$(date +%s)" "$(get_focus)" "${pid:-}" "${pss:-0}" "${swap_pss:-0}" "${rss:-0}" "${oom_adj:-}" "${oom_score:-}"
}

case "$1" in
    --line) line ;;
    --snapshot) snapshot "$2" ;;
    *) echo "usage: $0 --line | --snapshot DIR" >&2; exit 2 ;;
esac
