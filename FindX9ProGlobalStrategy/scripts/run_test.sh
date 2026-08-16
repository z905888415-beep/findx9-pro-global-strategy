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

is_disabled() {
    pkg="$1"
    pm list packages -d 2>/dev/null | grep -Fqx "package:$pkg"
}

resolve_activity() {
    pkg="$1"
    cmd package resolve-activity --brief "$pkg" 2>/dev/null \
        | awk -v p="$pkg" '$0 ~ ("^" p "/") {print; exit}'
}

select_launchable() {
    requested="$1"
    exclude="$2"
    for candidate in "$requested" "$APP_A_PACKAGE" "$APP_B_PACKAGE" com.tencent.mm com.android.settings com.android.contacts; do
        [ -n "$candidate" ] || continue
        [ "$candidate" = "$exclude" ] && continue
        [ "$candidate" = "$CAMERA_PACKAGE" ] && continue
        is_disabled "$candidate" && continue
        activity=$(resolve_activity "$candidate")
        [ -n "$activity" ] || continue
        printf '%s' "$candidate"
        return 0
    done
    return 1
}

LAST_LAUNCH_RC=0
LAST_LAUNCH_PACKAGE=''
LAST_LAUNCH_FOCUS=''
INVALID_STAGES=''

launch_app() {
    pkg="$1"
    LAST_LAUNCH_RC=0
    LAST_LAUNCH_PACKAGE="$pkg"
    LAST_LAUNCH_FOCUS=''
    [ -n "$pkg" ] || return 0
    input keyevent 3 >> "$RUN_DIR/logs/launch.log" 2>&1
    sleep 1
    am force-stop "$pkg" >> "$RUN_DIR/logs/launch.log" 2>&1
    monkey -p "$pkg" 1 >> "$RUN_DIR/logs/monkey.log" 2>&1
    monkey_rc=$?
    sleep 2
    LAST_LAUNCH_FOCUS=$(get_focus)
    focus_pkg=$(printf '%s' "$LAST_LAUNCH_FOCUS" | cut -d/ -f1)
    if [ "$monkey_rc" -ne 0 ] || [ "$focus_pkg" != "$pkg" ]; then
        LAST_LAUNCH_RC=2
    fi
    echo "requested=$pkg monkey_rc=$monkey_rc focus=$LAST_LAUNCH_FOCUS focus_pkg=$focus_pkg valid=$([ "$LAST_LAUNCH_RC" -eq 0 ] && echo 1 || echo 0)" >> "$RUN_DIR/logs/launch.log"
    return "$LAST_LAUNCH_RC"
}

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

run_stage() {
    name="$1"
    seconds="$2"
    pkg="$3"
    dir="$RUN_DIR/stages/$name"
    mkdir -p "$dir" 2>/dev/null
    if [ -n "$pkg" ]; then
        launch_app "$pkg"
        launch_rc=$LAST_LAUNCH_RC
        stage_package=$LAST_LAUNCH_PACKAGE
        stage_focus=$LAST_LAUNCH_FOCUS
    else
        input keyevent 3 >> "$RUN_DIR/logs/launch.log" 2>&1
        sleep 1
        launch_rc=0
        stage_package='none'
        stage_focus=$(get_focus)
    fi
    echo "stage=$name start=$(ts) seconds=$seconds requested_package=${pkg:-none} resolved_package=${stage_package:-none} launch_rc=$launch_rc focus=$stage_focus" >> "$RUN_DIR/stages.log"
    if [ "$launch_rc" -ne 0 ]; then
        if [ -n "$INVALID_STAGES" ]; then INVALID_STAGES="$INVALID_STAGES,$name"; else INVALID_STAGES="$name"; fi
        echo "stage=$name validation=FAIL requested_package=${pkg:-none} resolved_package=${stage_package:-none} focus=$stage_focus launch_rc=$launch_rc" >> "$RUN_DIR/validation.log"
    else
        echo "stage=$name validation=PASS requested_package=${pkg:-none} resolved_package=${stage_package:-none} focus=$stage_focus" >> "$RUN_DIR/validation.log"
    fi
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
    APP_A_RUN_PACKAGE=$(select_launchable "$APP_A_PACKAGE" "" 2>/dev/null)
    APP_B_RUN_PACKAGE=$(select_launchable "$APP_B_PACKAGE" "$APP_A_RUN_PACKAGE" 2>/dev/null)
    echo "requested_app_a=$APP_A_PACKAGE" >> "$RUN_DIR/metadata.txt"
    echo "selected_app_a=${APP_A_RUN_PACKAGE:-none}" >> "$RUN_DIR/metadata.txt"
    echo "requested_app_b=$APP_B_PACKAGE" >> "$RUN_DIR/metadata.txt"
    echo "selected_app_b=${APP_B_RUN_PACKAGE:-none}" >> "$RUN_DIR/metadata.txt"
    run_stage desktop "$DESKTOP_SEC" ""
    run_stage camera "$CAMERA_SEC" "$CAMERA_PACKAGE"
    run_stage after_camera "$AFTER_CAMERA_SEC" "$APP_A_RUN_PACKAGE"
    run_stage app_a "$APP_A_SEC" "$APP_A_RUN_PACKAGE"
    run_stage app_b "$APP_B_SEC" "$APP_B_RUN_PACKAGE"
fi

capture_logcat "$RUN_DIR/logs/logcat.txt"
echo "invalid_stages=${INVALID_STAGES:-none}" >> "$RUN_DIR/metadata.txt"
echo "end=$(ts)" >> "$RUN_DIR/metadata.txt"
sh "$SCRIPT_DIR/report.sh" "$RUN_DIR" > "$RUN_DIR/report.txt" 2>&1
log_line "ANALYZER complete report=$RUN_DIR/report.txt"
rm -f "$DATA_DIR/run.pid" 2>/dev/null
echo "$RUN_DIR"
[ -z "$INVALID_STAGES" ] || exit 3
