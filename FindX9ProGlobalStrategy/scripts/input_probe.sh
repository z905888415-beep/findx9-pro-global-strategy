#!/system/bin/sh

SCRIPT_DIR=${0%/*}
DATA_DIR=${DATA_DIR:-/data/adb/FindX9ProOptimizer}
STATE_DIR="$DATA_DIR/state"
LAST_FILE="$STATE_DIR/touch.last"
LOG_FILE="$DATA_DIR/logs/input_probe.log"
mkdir -p "$STATE_DIR" "$DATA_DIR/logs" 2>/dev/null

case "$1" in
    --probe)
        if command -v getevent >/dev/null 2>&1; then
            getevent -lp 2>/dev/null | grep -E 'ABS_MT_POSITION|BTN_TOUCH|ABS_X|ABS_Y' | head -n 40
            exit 0
        fi
        echo 'getevent=MISSING'
        exit 0
        ;;
    --daemon)
        command -v getevent >/dev/null 2>&1 || exit 0
        trap 'exit 0' INT TERM HUP
        getevent -ql /dev/input/event* 2>/dev/null | while IFS= read -r line; do
            case "$line" in
                *ABS_MT_POSITION*|*ABS_MT_TRACKING_ID*|*BTN_TOUCH*|*ABS_X*|*ABS_Y*)
                    date +%s > "$LAST_FILE"
                    printf '[%s] %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$line" >> "$LOG_FILE"
                    ;;
            esac
        done
        ;;
    *)
        echo "usage: $0 --probe | --daemon" >&2
        exit 2
        ;;
esac
