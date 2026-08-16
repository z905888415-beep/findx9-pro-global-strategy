#!/system/bin/sh

SCRIPT_DIR=${0%/*}
MODDIR=${MODDIR:-$(cd "$SCRIPT_DIR/.." 2>/dev/null && pwd)}
DATA_DIR=${DATA_DIR:-/data/adb/FindX9ProOptimizer}
OUT_DIR="$DATA_DIR/stack"
mkdir -p "$OUT_DIR" "$DATA_DIR/logs" 2>/dev/null

timestamp() { date '+%Y-%m-%dT%H:%M:%S%z'; }

probe() {
    out="${1:-$OUT_DIR/stack_$(date +%Y%m%d_%H%M%S).txt}"
    {
        echo "timestamp=$(timestamp)"
        echo "=== services ==="
        getprop | grep -E 'init\.svc\.(fpsgo|mtk-mbrain|mtkpower|mtkpower_applist|thermal_core|thermald|vendor\.oplus\.orms|vendor\.urcc|oplus\.performance|thermal-mediatek)' 2>/dev/null
        echo "=== power properties ==="
        getprop | grep -E 'vendor\.powerhal|vendor\.mb|vendor\.oplus\.urcc|sys\.oplus\.cpuctl|hybridswap|nandswap' 2>/dev/null
        echo "=== binder services ==="
        service list 2>/dev/null | grep -Ei 'power|orms|mbrain|urcc|thermal|fps' | head -n 120
        echo "=== node map ==="
        sh "$SCRIPT_DIR/node_map.sh" --discover 2>&1
        echo "=== fpsgo nodes ==="
        for p in \
            /sys/module/mtk_fpsgo_v8/parameters/exp_fps_raw_enable \
            /sys/module/mtk_fpsgo_v8/parameters/exp_fps_disp_enable \
            /sys/module/mtk_fpsgo_v8/parameters/rescue_enhance_f \
            /sys/module/mtk_fpsgo_v8/parameters/rescue_percent \
            /sys/kernel/fpsgo/common/fpsgo_enable \
            /sys/kernel/fpsgo/common/force_onoff \
            /sys/kernel/fpsgo/fbt/boost_ta \
            /sys/kernel/fpsgo/fbt/rescue_enable; do
            if [ -e "$p" ]; then echo "$p=$(cat "$p" 2>/dev/null)"; else echo "$p=MISSING"; fi
        done
        echo "=== gpu/ddr/ufs observation nodes ==="
        for p in \
            /sys/kernel/thermal/gpu_info \
            /sys/kernel/thermal/gpu_freq \
            /sys/kernel/thermal/gpu_atc \
            /sys/kernel/thermal/is_gpu_limit \
            /sys/kernel/thermal/dram_data_rate \
            /sys/devices/platform/soc/1c100000.dvfsrc/1c100000.dvfsrc:dvfsrc-helper/dvfsrc_dump \
            /sys/devices/platform/soc/1c100000.dvfsrc/1c100000.dvfsrc:dvfsrc-helper/dvfsrc_ddr_opp_table \
            /sys/devices/platform/soc/16810000.ufshci/monitor/monitor_enable \
            /sys/devices/platform/soc/16810000.ufshci/monitor/read_nr_requests \
            /sys/devices/platform/soc/16810000.ufshci/monitor/read_total_busy \
            /sys/devices/platform/soc/16810000.ufshci/monitor/read_req_latency_avg \
            /sys/devices/platform/soc/16810000.ufshci/monitor/write_nr_requests \
            /sys/devices/platform/soc/16810000.ufshci/monitor/write_total_busy \
            /sys/devices/platform/soc/16810000.ufshci/monitor/write_req_latency_avg; do
            if [ -e "$p" ]; then echo "--- $p"; cat "$p" 2>/dev/null; else echo "--- $p=MISSING"; fi
        done
        echo "=== cpu policies ==="
        for p in /sys/devices/system/cpu/cpufreq/policy*; do
            [ -d "$p" ] || continue
            echo "--- $p"
            for f in related_cpus scaling_governor scaling_min_freq scaling_max_freq scaling_cur_freq; do
                echo -n "$f="; cat "$p/$f" 2>/dev/null
            done
        done
        echo "=== key task placement (read-only) ==="
        for proc in surfaceflinger cameraserver camerahalserver com.oplus.camera system_server; do
            for pid in $(pidof "$proc" 2>/dev/null); do
                echo "--- process=$proc pid=$pid"
                awk '/^(Name|State|Cpus_allowed_list):/ {print}' "/proc/$pid/status" 2>/dev/null
                printf 'cpuset='; cat "/proc/$pid/cpuset" 2>/dev/null
                for task in /proc/$pid/task/*; do
                    [ -f "$task/comm" ] || continue
                    name=$(cat "$task/comm" 2>/dev/null)
                    case "$name" in
                        RenderThread|SurfaceFlinger|Binder:*|Camera*|cameraserver*)
                            tid=${task##*/}
                            printf 'thread=%s tid=%s cpuset=' "$name" "$tid"
                            cat "/proc/$pid/task/$tid/cpuset" 2>/dev/null
                            awk '/^Cpus_allowed_list:/ {print}' "/proc/$pid/task/$tid/status" 2>/dev/null
                            ;;
                    esac
                done
            done
        done
        echo "=== resource line ==="
        sh "$SCRIPT_DIR/metrics.sh" --line 2>&1
    } > "$out" 2>&1
    printf '%s\n' "$out"
}

case "$1" in
    --probe|--snapshot) probe "${2:-}" ;;
    *) echo "usage: $0 --probe [FILE]" >&2; exit 2 ;;
esac
