#!/system/bin/sh

SCRIPT_DIR=${0%/*}
MODDIR=${MODDIR:-$(cd "$SCRIPT_DIR/.." 2>/dev/null && pwd)}
DATA_DIR=${DATA_DIR:-/data/adb/FindX9ProOptimizer}
PROFILE_FILE=${PROFILE_FILE:-$MODDIR/config/global_strategy.conf}
[ -f "$PROFILE_FILE" ] && . "$PROFILE_FILE"
CAMERA_PACKAGE=${CAMERA_PACKAGE:-com.oplus.camera}

meminfo() { awk -v k="$1" '$1 == k ":" {print $2; exit}' /proc/meminfo 2>/dev/null; }
vmstat() { awk -v k="$1" '$1 == k {print $2; exit}' /proc/vmstat 2>/dev/null; }
psi() { awk -v k="$1" '$1 == k {for (i=2;i<=NF;i++) if ($i ~ /^avg10=/) {sub("avg10=", "", $i); print $i; exit}}' "$2" 2>/dev/null; }

focus() {
    dumpsys activity activities 2>/dev/null | grep -m 1 'mFocusedApp=' | sed -n 's/.* u0 \([^ ]*\).*/\1/p'
}

pss_for() {
    pidof "$1" 2>/dev/null | awk '{print $1}' | while read -r pid; do
        [ -r "/proc/$pid/smaps_rollup" ] || continue
        awk '/^Pss:/ {print $2; exit}' "/proc/$pid/smaps_rollup"
        break
    done
}

first_value() {
    for path in "$@"; do
        case "$path" in *\**)
            for expanded in $path; do
                [ -f "$expanded" ] || continue
                cat "$expanded" 2>/dev/null
                return 0
            done
            ;;
        *)
            [ -f "$path" ] || continue
            cat "$path" 2>/dev/null
            return 0
            ;;
        esac
    done
}

gpu_busy() {
    first_value \
        /sys/class/kgsl/kgsl-3d0/gpu_busy_percentage \
        /sys/class/devfreq/*gpu*/load \
        /sys/class/devfreq/*mali*/load \
        /sys/kernel/gpu/gpu_busy
}

gpu_freq() {
    first_value \
        /sys/class/kgsl/kgsl-3d0/gpuclk \
        /sys/class/devfreq/*gpu*/cur_freq \
        /sys/class/devfreq/*mali*/cur_freq
}

ddr_busy() {
    first_value \
        /sys/class/devfreq/*ddr*/load \
        /sys/class/devfreq/*dram*/load \
        /sys/class/devfreq/*emi*/load
}

ufs_io_ticks() {
    for path in /sys/block/*/stat; do
        [ -f "$path" ] || continue
        name=$(basename "$(dirname "$path")")
        case "$name" in mmcblk*|sda|sdb|ufs*)
            awk -v n="$name" '{print n "=" $10}' "$path" 2>/dev/null
            ;;
        esac
    done
}

zram_stats() {
    if [ -f /sys/block/zram0/mm_stat ]; then
        set -- $(cat /sys/block/zram0/mm_stat 2>/dev/null)
        disk=$(cat /sys/block/zram0/disksize 2>/dev/null)
        used_pct=$(awk -v used="${3:-0}" -v total="${disk:-0}" 'BEGIN {if (total > 0) printf "%.2f", used * 100 / total; else print 0}')
        echo "zram_orig_bytes=${1:-0} zram_compr_bytes=${2:-0} zram_used_bytes=${3:-0} zram_disksize_bytes=${disk:-0} zram_used_pct=$used_pct"
    else
        echo "zram_orig_bytes=0 zram_compr_bytes=0 zram_used_bytes=0 zram_disksize_bytes=0 zram_used_pct=0"
    fi
}

line() {
    focus_value=$(focus)
    focus_pkg=$(printf '%s' "$focus_value" | cut -d/ -f1)
    echo "ts=$(date +%s) focus=$focus_value focus_pss_kb=$(pss_for "$focus_pkg") mem_available_kb=$(meminfo MemAvailable) swap_free_kb=$(meminfo SwapFree) swap_total_kb=$(meminfo SwapTotal) pgscan_kswapd=$(vmstat pgscan_kswapd) pgscan_direct=$(vmstat pgscan_direct) pgsteal_kswapd=$(vmstat pgsteal_kswapd) pgsteal_direct=$(vmstat pgsteal_direct) pswpin=$(vmstat pswpin) pswpout=$(vmstat pswpout) oom_kill=$(vmstat oom_kill) psi_mem_some=$(psi some /proc/pressure/memory) psi_mem_full=$(psi full /proc/pressure/memory) psi_io_some=$(psi some /proc/pressure/io) psi_cpu_some=$(psi some /proc/pressure/cpu) gpu_busy=$(gpu_busy) gpu_freq=$(gpu_freq) ddr_busy=$(ddr_busy) camera_pss_kb=$(pss_for "$CAMERA_PACKAGE") $(zram_stats)"
    ufs_io_ticks
}

snapshot() {
    dir="$1"
    mkdir -p "$dir" 2>/dev/null
    {
        echo "timestamp=$(date '+%Y-%m-%dT%H:%M:%S%z')"
        echo "=== metrics line ==="
        line
        echo "=== meminfo ==="
        cat /proc/meminfo
        echo "=== vmstat ==="
        grep -E '^(pswp|pgscan|pgsteal|pgfault|pgmajfault|allocstall|oom_kill)' /proc/vmstat
        echo "=== pressure ==="
        cat /proc/pressure/memory /proc/pressure/cpu /proc/pressure/io 2>/dev/null
        echo "=== zram ==="
        cat /sys/block/zram0/mm_stat /sys/block/zram0/io_stat /sys/block/zram0/disksize 2>/dev/null
        echo "=== ufs stat ==="
        ufs_io_ticks
    } > "$dir/resource.txt" 2>&1
}

case "$1" in
    --line) line ;;
    --snapshot) snapshot "${2:-$DATA_DIR/runs/resource_snapshot}" ;;
    *) echo "usage: $0 --line | --snapshot DIR" >&2; exit 2 ;;
esac
