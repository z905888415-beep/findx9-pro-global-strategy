#!/system/bin/sh

MODDIR=${0%/*}
DATA_DIR=/data/adb/FindX9ProOptimizer
mkdir -p "$DATA_DIR/logs" 2>/dev/null

case "$1" in
    --apply)
        exec sh "$MODDIR/scripts/optimizer.sh" --apply "${2:-smooth}"
        ;;
    --restore)
        exec sh "$MODDIR/scripts/optimizer.sh" --restore
        ;;
    --ab)
        exec sh "$MODDIR/scripts/ab_runner.sh" "${2:---both}"
        ;;
esac

if [ -f "$DATA_DIR/run.pid" ] && kill -0 "$(cat "$DATA_DIR/run.pid" 2>/dev/null)" 2>/dev/null; then
    echo "Analyzer is already running; see $DATA_DIR/runs"
    exit 0
fi

nohup sh "$MODDIR/scripts/run_test.sh" --guided \
    > "$DATA_DIR/logs/action.log" 2>&1 &
echo $! > "$DATA_DIR/run.pid"
echo "Analyzer started: $DATA_DIR/runs"
exit 0
