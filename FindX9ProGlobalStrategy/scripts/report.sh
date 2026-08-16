#!/system/bin/sh

RUN_DIR="$1"
[ -d "$RUN_DIR" ] || { echo "usage: $0 RUN_DIR" >&2; exit 2; }

range() {
    file="$1"
    field="$2"
    awk -v field="$field" '
        { for (i=1;i<=NF;i++) { split($i,a,"="); if (a[1]==field && a[2] ~ /^[0-9]+([.][0-9]+)?$/) { v=a[2]+0; if (!n || v<min) min=v; if (!n || v>max) max=v; n++ } } }
        END { if (n) printf "min=%s max=%s samples=%d\n", min, max, n; else print "no numeric samples" }
    ' "$file" 2>/dev/null
}

echo "Find X9 Pro Performance Kit report"
echo "run_dir=$RUN_DIR"
cat "$RUN_DIR/metadata.txt" 2>/dev/null
echo
echo "[memory / reclaim]"
echo "MemAvailable KB: $(range "$RUN_DIR/telemetry.log" mem_available_kb)"
echo "SwapFree KB: $(range "$RUN_DIR/telemetry.log" swap_free_kb)"
echo "pswpout: $(range "$RUN_DIR/telemetry.log" pswpout)"
echo "pgscan_kswapd: $(range "$RUN_DIR/telemetry.log" pgscan_kswapd)"
echo "pgscan_direct: $(range "$RUN_DIR/telemetry.log" pgscan_direct)"
echo "oom_kill: $(range "$RUN_DIR/telemetry.log" oom_kill)"
echo "PSI memory some avg10: $(range "$RUN_DIR/telemetry.log" psi_memory_some_avg10)"
echo
echo "[camera]"
echo "camera PSS KB: $(range "$RUN_DIR/camera.log" camera_pss_kb)"
echo "camera SwapPSS KB: $(range "$RUN_DIR/camera.log" camera_swap_pss_kb)"
echo "camera oom_adj: $(range "$RUN_DIR/camera.log" camera_oom_adj)"
echo
echo "[thermal]"
echo "thermal samples: $(wc -l < "$RUN_DIR/thermal.log" 2>/dev/null)"
echo "(The optimizer does not write thermal controls.)"
echo
echo "[frame snapshots]"
grep -h -E 'Total frames rendered:|Janky frames:|50th percentile:|90th percentile:|99th percentile:' \
    "$RUN_DIR"/stages/*/frame.txt 2>/dev/null | tail -n 40
echo
echo "[interpretation]"
echo "Compare this report with the same guided run after applying only the smooth profile."
echo "Keep the profile only if post-camera frame/jank and reclaim counters improve without thermal escalation."
