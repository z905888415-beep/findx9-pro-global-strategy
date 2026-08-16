#!/system/bin/sh

RUN_DIR="$1"
[ -d "$RUN_DIR" ] || { echo "usage: $0 RUN_DIR" >&2; exit 2; }
DATA_DIR=${DATA_DIR:-/data/adb/FindX9ProOptimizer}
OUT="$RUN_DIR/global_report.txt"
{
    echo "Find X9 Pro Global Strategy report"
    echo "run_dir=$RUN_DIR"
    echo "generated=$(date '+%Y-%m-%dT%H:%M:%S%z')"
    echo
    echo "=== stage timeline ==="
    cat "$RUN_DIR/stages.log" 2>/dev/null
    echo
    echo "=== launch validation ==="
    cat "$RUN_DIR/validation.log" 2>/dev/null
    echo
    echo "=== selected packages ==="
    grep -E '^(requested_app_|selected_app_|invalid_stages=)' "$RUN_DIR/metadata.txt" 2>/dev/null
    echo
    echo "=== controller events ==="
    grep -E 'SCENE|POST_CAMERA|MEM_STATE|ENGINE' "$DATA_DIR/logs/global_controller.log" 2>/dev/null | tail -n 160
    echo
    echo "=== memory/resource samples ==="
    cat "$RUN_DIR/resource.log" 2>/dev/null | tail -n 160
    echo
    echo "=== thermal samples ==="
    cat "$RUN_DIR/thermal.log" 2>/dev/null | tail -n 120
    echo
    echo "=== frame samples ==="
    cat "$RUN_DIR/frame.log" 2>/dev/null | tail -n 120
    echo
    echo "=== final nodes ==="
    find "$RUN_DIR" -name final_nodes.txt -o -name after_rollback.txt | while read -r f; do echo "--- $f"; cat "$f"; done
    echo
    echo "=== hardware observation samples ==="
    grep -h -E 'gpu_info_raw=|gpu_freq_raw=|gpu_limit=|ddr_data_rate_mbps=|dvfsrc_curr_|ufs_monitor_enable=|sdc=' "$RUN_DIR"/resource.log "$RUN_DIR"/resource.txt "$RUN_DIR"/stages/*/resource.txt 2>/dev/null | tail -n 120
} > "$OUT" 2>&1
cat "$OUT"
