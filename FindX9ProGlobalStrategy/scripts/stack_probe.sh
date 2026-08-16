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
        echo "=== cpu policies ==="
        for p in /sys/devices/system/cpu/cpufreq/policy*; do
            [ -d "$p" ] || continue
            echo "--- $p"
            for f in related_cpus scaling_governor scaling_min_freq scaling_max_freq scaling_cur_freq; do
                echo -n "$f="; cat "$p/$f" 2>/dev/null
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
