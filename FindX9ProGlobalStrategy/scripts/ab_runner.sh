#!/system/bin/sh

SCRIPT_DIR=${0%/*}
MODDIR=${MODDIR:-$(cd "$SCRIPT_DIR/.." 2>/dev/null && pwd)}
DATA_DIR=${DATA_DIR:-/data/adb/FindX9ProOptimizer}
PROFILE=${PROFILE:-global_strategy}
AB_ROOT="$DATA_DIR/ab"
RUN_ID=${RUN_ID:-$(date '+%Y%m%d_%H%M%S')}
RUN_DIR="$AB_ROOT/$RUN_ID"
mkdir -p "$RUN_DIR" "$DATA_DIR/logs" 2>/dev/null

log() { printf '[%s] %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$*" | tee -a "$RUN_DIR/ab.log"; }

snapshot_nodes() {
    out="$1"
    {
        echo "timestamp=$(date '+%Y-%m-%dT%H:%M:%S%z')"
        for p in \
            /proc/sys/vm/swappiness \
            /dev/cpuctl/top-app/cpu.uclamp.min \
            /dev/cpuctl/top-app/cpu.uclamp.latency_sensitive \
            /dev/cpuctl/foreground/cpu.uclamp.min \
            /dev/cpuctl/foreground/cpu.uclamp.latency_sensitive \
            /dev/cpuctl/camera/cpu.uclamp.min \
            /dev/cpuctl/camera-daemon/cpu.uclamp.min; do
            if [ -e "$p" ]; then echo "$p=$(cat "$p" 2>/dev/null)"; else echo "$p=MISSING"; fi
        done
        getprop | grep -E 'init\.svc\.(fpsgo|mtk-mbrain|thermal_core|thermald|vendor\.oplus\.orms|vendor\.urcc)' 2>/dev/null
        sh "$SCRIPT_DIR/node_map.sh" --discover 2>&1
        sh "$SCRIPT_DIR/metrics.sh" --line 2>&1
    } > "$out" 2>&1
}

run_sequence() {
    label="$1"
    dir="$RUN_DIR/$label"
    mkdir -p "$dir" 2>/dev/null
    log "SEQUENCE start label=$label profile=$PROFILE"
    RUN_ID="${RUN_ID}_${label}" RUN_DIR="$dir" PROFILE="$PROFILE" sh "$SCRIPT_DIR/run_test.sh" --guided > "$dir/runner.out" 2>&1
    rc=$?
    echo "exit_status=$rc" >> "$dir/runner.out"
    snapshot_nodes "$dir/final_nodes.txt"
    sh "$SCRIPT_DIR/global_report.sh" "$dir" > "$dir/global_report.out" 2>&1
    log "SEQUENCE end label=$label rc=$rc dir=$dir"
    return "$rc"
}

baseline() {
    snapshot_nodes "$RUN_DIR/baseline_before.txt"
    run_sequence baseline
}

candidate() {
    sh "$SCRIPT_DIR/optimizer.sh" --apply "$PROFILE" >> "$RUN_DIR/candidate_apply.log" 2>&1
    apply_rc=$?
    echo "apply_exit_status=$apply_rc" >> "$RUN_DIR/candidate_apply.log"
    if [ "$apply_rc" -ne 0 ]; then
        sh "$SCRIPT_DIR/rollback.sh" >> "$RUN_DIR/candidate_rollback.log" 2>&1
        echo "rollback_after_apply_failure=1" >> "$RUN_DIR/candidate_rollback.log"
        snapshot_nodes "$RUN_DIR/after_apply_failure_rollback.txt"
        return "$apply_rc"
    fi
    run_sequence candidate
    run_rc=$?
    sh "$SCRIPT_DIR/rollback.sh" >> "$RUN_DIR/candidate_rollback.log" 2>&1
    restore_rc=$?
    echo "rollback_exit_status=$restore_rc" >> "$RUN_DIR/candidate_rollback.log"
    snapshot_nodes "$RUN_DIR/after_rollback.txt"
    [ "$run_rc" -eq 0 ] || return "$run_rc"
    return "$restore_rc"
}

case "$1" in
    --baseline) baseline ;;
    --candidate) candidate ;;
    --both)
        baseline_rc=0
        candidate_rc=0
        baseline || baseline_rc=$?
        candidate || candidate_rc=$?
        echo "baseline_exit_status=$baseline_rc" | tee -a "$RUN_DIR/ab.log"
        echo "candidate_exit_status=$candidate_rc" | tee -a "$RUN_DIR/ab.log"
        [ "$baseline_rc" -eq 0 ] && [ "$candidate_rc" -eq 0 ]
        ;;
    *) echo "usage: $0 --baseline | --candidate | --both" >&2; exit 2 ;;
esac
