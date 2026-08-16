#!/system/bin/sh

SCRIPT_DIR=${0%/*}
MODDIR=${MODDIR:-$(cd "$SCRIPT_DIR/.." 2>/dev/null && pwd)}
DATA_DIR=${DATA_DIR:-/data/adb/FindX9ProOptimizer}
PROFILE_FILE=${PROFILE_FILE:-$MODDIR/config/global_strategy.conf}
APPS_FILE=${APPS_FILE:-$MODDIR/config/apps.conf}
[ -f "$PROFILE_FILE" ] && . "$PROFILE_FILE"
[ -f "$APPS_FILE" ] && . "$APPS_FILE"

STATE_DIR="$DATA_DIR/state"
LOG_FILE="$DATA_DIR/logs/global_controller.log"
ENGINE_PID_FILE="$STATE_DIR/global_controller.pid"
INPUT_PID_FILE="$STATE_DIR/input_probe.pid"
TOUCH_FILE="$STATE_DIR/touch.last"
mkdir -p "$STATE_DIR" "$DATA_DIR/logs" "$DATA_DIR/stack" 2>/dev/null

log() { printf '[%s] %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$*" >> "$LOG_FILE"; }
valid_num() { printf '%s' "$1" | grep -Eq '^[0-9]+([.][0-9]+)?$'; }

write_value() {
    path="$1"
    value="$2"
    [ -e "$path" ] || { log "SKIP absent path=$path"; return 0; }
    [ -w "$path" ] || { log "SKIP readonly path=$path"; return 0; }
    printf '%s' "$value" > "$path" 2>/dev/null
    rc=$?
    log "SCENE_WRITE path=$path value=$value rc=$rc"
    return "$rc"
}

focus() {
    dumpsys activity activities 2>/dev/null | grep -m 1 'mFocusedApp=' | sed -n 's/.* u0 \([^ ]*\).*/\1/p'
}

package_of() { printf '%s' "$1" | cut -d/ -f1; }

csv_has() {
    list="$1"
    want="$2"
    old_ifs="$IFS"
    IFS=','
    for item in $list; do
        [ "$item" = "$want" ] && { IFS="$old_ifs"; return 0; }
    done
    IFS="$old_ifs"
    return 1
}

is_game_package() {
    pkg="$1"
    [ -n "$pkg" ] || return 1
    if [ "${GAME_CACHE_PKG:-}" = "$pkg" ]; then
        [ "${GAME_CACHE_RESULT:-0}" = "1" ]
        return
    fi
    GAME_CACHE_PKG="$pkg"
    if csv_has "${GAME_PACKAGES:-}" "$pkg" || dumpsys package "$pkg" 2>/dev/null | grep -q 'android.intent.category.GAME'; then
        GAME_CACHE_RESULT=1
        return 0
    fi
    GAME_CACHE_RESULT=0
    return 1
}

classify_package() {
    pkg="$1"
    if csv_has "${LAUNCHER_PACKAGES:-}" "$pkg"; then echo desktop
    elif csv_has "${CAMERA_PACKAGES:-}" "$pkg"; then echo camera
    elif csv_has "${VIDEO_PACKAGES:-}" "$pkg"; then echo video
    elif is_game_package "$pkg"; then echo game
    elif [ -n "$pkg" ]; then echo app
    else echo desktop
    fi
}

touch_recent() {
    [ -f "$TOUCH_FILE" ] || return 1
    last=$(cat "$TOUCH_FILE" 2>/dev/null)
    now=$(date +%s)
    valid_num "$last" || return 1
    [ $((now - last)) -le "${TOUCH_HOLD_SEC:-1}" ]
}

target_for_scene() {
    case "$1" in
        desktop) echo "${SCENE_DESKTOP_TOP:-5.00}" ;;
        app) echo "${SCENE_APP_TOP:-6.00}" ;;
        touch_scroll) echo "${SCENE_TOUCH_TOP:-8.00}" ;;
        scroll) echo "${SCENE_SCROLL_TOP:-8.00}" ;;
        launch) echo "${SCENE_LAUNCH_TOP:-9.00}" ;;
        switch) echo "${SCENE_SWITCH_TOP:-8.00}" ;;
        camera) echo "${SCENE_CAMERA_TOP:-8.00}" ;;
        video) echo "${SCENE_VIDEO_TOP:-8.00}" ;;
        game) echo "${SCENE_GAME_TOP:-10.00}" ;;
        return|post_camera) echo "${SCENE_RETURN_TOP:-8.00}" ;;
        *) echo "${SCENE_APP_TOP:-6.00}" ;;
    esac
}

apply_scene() {
    scene="$1"
    resource_state="$2"
    top=$(target_for_scene "$scene")
    fg="${SCENE_FOREGROUND_IDLE:-0.00}"
    [ "$scene" = touch_scroll ] && fg="${SCENE_FOREGROUND_TOUCH:-2.00}"
    swappiness="${BASE_SWAPPINESS:-60}"
    [ "$MEM_STATE" = RECLAIM_STORM ] && swappiness="${RECLAIM_SWAPPINESS:-40}"

    write_value /proc/sys/vm/swappiness "$swappiness"
    write_value /dev/cpuctl/top-app/cpu.uclamp.min "$top"
    write_value /dev/cpuctl/top-app/cpu.uclamp.latency_sensitive "${SCENE_LATENCY:-0}"
    write_value /dev/cpuctl/foreground/cpu.uclamp.min "$fg"
    write_value /dev/cpuctl/foreground/cpu.uclamp.latency_sensitive "${SCENE_LATENCY:-0}"
    write_value /dev/cpuctl/camera/cpu.uclamp.min "${CAMERA_UCLAMP_MIN:-5.00}"
    write_value /dev/cpuctl/camera-daemon/cpu.uclamp.min "${CAMERA_DAEMON_UCLAMP_MIN:-2.00}"

    sh "$SCRIPT_DIR/fpsgo_bridge.sh" --restore >> "$LOG_FILE" 2>&1
    sh "$SCRIPT_DIR/fpsgo_bridge.sh" --apply "$scene" >> "$LOG_FILE" 2>&1
    case "$scene:$resource_state" in
        touch_scroll:*|launch:*|switch:*)
            case "$resource_state" in GPU_BOUND|IO_BOUND) sh "$SCRIPT_DIR/node_map.sh" --restore >> "$LOG_FILE" 2>&1 ;; *) sh "$SCRIPT_DIR/node_map.sh" --boost "$scene" >> "$LOG_FILE" 2>&1 ;; esac
            ;;
        *) sh "$SCRIPT_DIR/node_map.sh" --restore >> "$LOG_FILE" 2>&1 ;;
    esac
    log "SCENE scene=$scene top=$top foreground=$fg swappiness=$swappiness resource=$resource_state memory=$MEM_STATE"
}

start_input_probe() {
    [ "${ENABLE_INPUT_PROBE:-0}" = "1" ] || return 0
    command -v getevent >/dev/null 2>&1 || { log 'INPUT_PROBE getevent_missing'; return 0; }
    nohup setsid sh "$SCRIPT_DIR/input_probe.sh" --daemon \
        >> "$DATA_DIR/logs/input_probe.log" 2>&1 &
    INPUT_PID=$!
    echo "$INPUT_PID" > "$INPUT_PID_FILE"
    log "INPUT_PROBE start pid=$INPUT_PID"
}

stop_input_probe() {
    [ -f "$INPUT_PID_FILE" ] || return 0
    pid=$(cat "$INPUT_PID_FILE" 2>/dev/null)
    case "$pid" in ''|*[!0-9]*) ;; *) kill "$pid" 2>/dev/null || true ;; esac
    rm -f "$INPUT_PID_FILE"
}

cleanup() {
    stop_input_probe
    sh "$SCRIPT_DIR/fpsgo_bridge.sh" --restore >> "$LOG_FILE" 2>&1
    sh "$SCRIPT_DIR/node_map.sh" --restore >> "$LOG_FILE" 2>&1
    rm -f "$ENGINE_PID_FILE"
    log 'ENGINE stop'
    exit 0
}

daemon_loop() {
    trap cleanup INT TERM HUP
    echo "$$" > "$ENGINE_PID_FILE"
    start_input_probe
    previous_focus=''
    active_scene=''
    scene_until=0
    post_camera_until=0
    last_memory_check=0
    last_stack_check=0
    MEM_STATE=NORMAL
    log "ENGINE start profile=${PROFILE_NAME:-global_strategy}"
    sh "$SCRIPT_DIR/node_map.sh" --discover >> "$LOG_FILE" 2>&1

    while [ -f "$DATA_DIR/active_profile" ]; do
        now=$(date +%s)
        current_focus=$(focus)
        current_pkg=$(package_of "$current_focus")
        focus_scene=$(classify_package "$current_pkg")
        resource_state=$(sh "$SCRIPT_DIR/resource_guard.sh" --classify 2>/dev/null | sed -n 's/^RESOURCE_STATE=\([^ ]*\).*/\1/p')
        [ -n "$resource_state" ] || resource_state=BALANCED

        if [ "$now" -ge "$last_memory_check" ]; then
            memory_line=$(sh "$SCRIPT_DIR/resource_guard.sh" --step 2>/dev/null)
            new_memory=$(printf '%s' "$memory_line" | sed -n 's/^MEM_STATE=\([^ ]*\).*/\1/p')
            [ -n "$new_memory" ] && MEM_STATE="$new_memory"
            last_memory_check=$((now + ${MEM_SAMPLE_SEC:-2}))
        fi

        if [ "$current_focus" != "$previous_focus" ]; then
            if [ -n "$previous_focus" ] && [ "$previous_focus" != "$current_focus" ] \
                && [ "$(classify_package "$(package_of "$previous_focus")")" = camera ]; then
                post_camera_until=$((now + ${POST_CAMERA_SEC:-20}))
                log "POST_CAMERA start from=$previous_focus to=$current_focus until=$post_camera_until"
            fi
            if [ -n "$previous_focus" ] && [ -n "$current_focus" ]; then
                active_scene=switch
            else
                active_scene=launch
            fi
            scene_until=$((now + ${SCENE_HOLD_SEC:-4}))
            apply_scene "$active_scene" "$resource_state"
            previous_focus="$current_focus"
        elif touch_recent; then
            if [ "$active_scene" != touch_scroll ]; then
                active_scene=touch_scroll
                apply_scene touch_scroll "$resource_state"
            fi
        elif [ "$now" -lt "$post_camera_until" ]; then
            if [ "$active_scene" != post_camera ]; then
                active_scene=post_camera
                apply_scene post_camera "$resource_state"
            fi
        elif [ "$now" -lt "$scene_until" ]; then
            :
        else
            target_scene="$focus_scene"
            [ "$target_scene" = desktop ] && [ -n "$current_pkg" ] && target_scene=return
            if [ "$active_scene" != "$target_scene" ] || [ "$MEM_STATE" != "${OLD_MEM_STATE:-}" ]; then
                active_scene="$target_scene"
                apply_scene "$active_scene" "$resource_state"
            fi
        fi
        OLD_MEM_STATE="$MEM_STATE"

        if [ "$now" -ge "$last_stack_check" ]; then
            sh "$SCRIPT_DIR/stack_probe.sh" --probe "$DATA_DIR/stack/stack_$(date +%Y%m%d_%H%M%S).txt" >/dev/null 2>&1
            last_stack_check=$((now + ${STACK_PROBE_SEC:-5}))
        fi
        sleep "${POLL_SEC:-1}"
    done
    cleanup
}

case "$1" in
    --daemon) daemon_loop "${2:-global_strategy}" ;;
    --once)
        MEM_STATE=NORMAL
        resource_state=$(sh "$SCRIPT_DIR/resource_guard.sh" --classify 2>/dev/null | sed -n 's/^RESOURCE_STATE=\([^ ]*\).*/\1/p')
        apply_scene "${2:-switch}" "${resource_state:-BALANCED}"
        ;;
    *) echo "usage: $0 --daemon PROFILE | --once SCENE" >&2; exit 2 ;;
esac
