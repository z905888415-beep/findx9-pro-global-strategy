#!/system/bin/sh

SCRIPT_DIR=${0%/*}
PROFILE=${PROFILE:-stock}
. "$SCRIPT_DIR/common.sh"

ensure_root || exit 1

MODE=guided
case "$1" in
    --guided|"") MODE=guided ;;
    --stage) MODE=stage; STAGE_NAME="$2"; STAGE_SEC="$3" ;;
    *) echo "usage: $0 --guided | --stage NAME SECONDS" >&2; exit 2 ;;
esac

RUN_DIR="$RUN_DIR"
mkdir -p "$RUN_DIR/stages" "$RUN_DIR/logs" 2>/dev/null
echo "run_id=$RUN_ID" > "$RUN_DIR/metadata.txt"
echo "profile=$PROFILE" >> "$RUN_DIR/metadata.txt"
echo "start=$(ts)" >> "$RUN_DIR/metadata.txt"
echo "mode=$MODE" >> "$RUN_DIR/metadata.txt"

log_line "ANALYZER start mode=$MODE run_dir=$RUN_DIR"

sample_once() {
    stage="$1"
    {
        printf 'stage=%s ' "$stage"
        sh "$SCRIPT_DIR/memory_monitor.sh" --line
    } >> "$RUN_DIR/telemetry.log" 2>&1
    {
        printf 'stage=%s ' "$stage"
        sh "$SCRIPT_DIR/camera_monitor.sh" --line
    } >> "$RUN_DIR/camera.log" 2>&1
    {
        printf 'stage=%s ' "$stage"
        sh "$SCRIPT_DIR/cpu_monitor.sh" --line
    } >> "$RUN_DIR/cpu.log" 2>&1
    {
        printf 'stage=%s ' "$stage"
        sh "$SCRIPT_DIR/thermal_monitor.sh" --line
    } >> "$RUN_DIR/thermal.log" 2>&1
    {
        printf 'stage=%s ' "$stage"
        sh "$SCRIPT_DIR/metrics.sh" --line
    } >> "$RUN_DIR/resource.log" 2>&1
    {
        printf 'stage=%s ' "$stage"
        sh "$SCRIPT_DIR/frame_monitor.sh" --line
    } >> "$RUN_DIR/frame.log" 2>&1
}

launch_app() {
    pkg="$1"
    [ -n "$pkg" ] || return 0
    monkey -p "$pkg" 1 >> "$RUN_DIR/logs/monkey.log" 2>&1
    sleep 2
}

run_stage() {
    name="$1"
    seconds="$2"
    pkg="$3"
    dir="$RUN_DIR/stages/$name"
    mkdir -p "$dir" 2>/dev/null
    launch_app "$pkg"
    echo "stage=$name start=$(ts) seconds=$seconds package=${pkg:-none}" >> "$RUN_DIR/stages.log"
    start=$(date +%s)
    while :; do
        now=$(date +%s)
        elapsed=$((now - start))
        [ "$elapsed" -ge "$seconds" ] && break
        sample_once "$name"
        sleep "$SAMPLE_INTERVAL_SEC"
    done
    sample_once "$name"
    echo "stage=$name end=$(ts)" >> "$RUN_DIR/stages.log"
    sh "$SCRIPT_DIR/camera_monitor.sh" --snapshot "$dir" >> "$RUN_DIR/logs/snapshot.log" 2>&1
    sh "$SCRIPT_DIR/memory_monitor.sh" --snapshot "$dir" >> "$RUN_DIR/logs/snapshot.log" 2>&1
    sh "$SCRIPT_DIR/cpu_monitor.sh" --snapshot "$dir" >> "$RUN_DIR/logs/snapshot.log" 2>&1
    sh "$SCRIPT_DIR/thermal_monitor.sh" --snapshot "$dir" >> "$RUN_DIR/logs/snapshot.log" 2>&1
    sh "$SCRIPT_DIR/frame_monitor.sh" --snapshot "$dir" >> "$RUN_DIR/logs/snapshot.log" 2>&1
    sh "$SCRIPT_DIR/metrics.sh" --snapshot "$dir" >> "$RUN_DIR/logs/snapshot.log" 2>&1
    sh "$SCRIPT_DIR/stack_probe.sh" --probe "$dir/stack.txt" >> "$RUN_DIR/logs/snapshot.log" 2>&1
}

if [ "$MODE" = stage ]; then
    run_stage "$STAGE_NAME" "${STAGE_SEC:-30}" ""
else
    run_stage desktop "$DESKTOP_SEC" ""
    run_stage camera "$CAMERA_SEC" "$CAMERA_PACKAGE"
    run_stage after_camera "$AFTER_CAMERA_SEC" "$APP_A_PACKAGE"
    run_stage app_a "$APP_A_SEC" "$APP_A_PACKAGE"
    run_stage app_b "$APP_B_SEC" "$APP_B_PACKAGE"
fi

capture_logcat "$RUN_DIR/logs/logcat.txt"
echo "end=$(ts)" >> "$RUN_DIR/metadata.txt"
sh "$SCRIPT_DIR/report.sh" "$RUN_DIR" > "$RUN_DIR/report.txt" 2>&1
log_line "ANALYZER complete report=$RUN_DIR/report.txt"
rm -f "$DATA_DIR/run.pid" 2>/dev/null
echo "$RUN_DIR"
