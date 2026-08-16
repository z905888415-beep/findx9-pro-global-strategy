#!/system/bin/sh

SCRIPT_DIR=${0%/*}
. "$SCRIPT_DIR/common.sh"

snapshot() {
    dir="${1:-$RUN_DIR/frame_snapshot}"
    mkdir -p "$dir" 2>/dev/null
    {
        echo "timestamp=$(ts)"
        echo "focus=$(get_focus)"
        echo "=== process list ==="
        ps -A 2>/dev/null | grep -E 'RenderThread|surfaceflinger|com.android.systemui|com.android.launcher|com.oplus.camera'
        echo "=== camera gfxinfo ==="
        dumpsys gfxinfo "$CAMERA_PACKAGE" 2>&1
        echo "=== app A gfxinfo ==="
        dumpsys gfxinfo "$APP_A_PACKAGE" 2>&1
        echo "=== app B gfxinfo ==="
        dumpsys gfxinfo "$APP_B_PACKAGE" 2>&1
        echo "=== launcher gfxinfo ==="
        dumpsys gfxinfo com.android.launcher 2>&1
        echo "=== SurfaceFlinger summary ==="
        dumpsys SurfaceFlinger 2>&1 | grep -E 'refresh info|active mode|fps=|Janky|FrameTimeline|Display .*active|RenderEngine|present' | head -n 240
    } > "$dir/frame.txt" 2>&1
}

line() {
    printf 'ts=%s focus=%s\n' "$(date +%s)" "$(get_focus)"
}

case "$1" in
    --line) line ;;
    --snapshot) snapshot "$2" ;;
    *) echo "usage: $0 --line | --snapshot DIR" >&2; exit 2 ;;
esac
