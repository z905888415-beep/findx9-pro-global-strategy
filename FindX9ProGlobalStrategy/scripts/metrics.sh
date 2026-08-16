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

compact_value() {
    path="$1"
    [ -f "$path" ] || return 1
    awk '{gsub(/[ \t\r]/, "_"); if (NR > 1) printf "_"; printf "%s", $0}' "$path" 2>/dev/null
}

value_or_na() {
    value="$1"
    [ -n "$value" ] && printf '%s' "$value" || printf 'NA'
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
        /sys/kernel/thermal/gpu_freq \
        /sys/class/kgsl/kgsl-3d0/gpuclk \
        /sys/class/devfreq/*gpu*/cur_freq \
        /sys/class/devfreq/*mali*/cur_freq
}

gpu_info_raw() { compact_value /sys/kernel/thermal/gpu_info; }
gpu_freq_raw() { compact_value /sys/kernel/thermal/gpu_freq; }
gpu_atc_raw() { compact_value /sys/kernel/thermal/gpu_atc; }
gpu_limit() { compact_value /sys/kernel/thermal/is_gpu_limit; }
ddr_data_rate() { compact_value /sys/kernel/thermal/dram_data_rate; }

dvfsrc_dump_value() {
    key="$1"
    awk -v k="$key" '$1 == k {print $3; exit}' \
        /sys/devices/platform/soc/1c100000.dvfsrc/1c100000.dvfsrc:dvfsrc-helper/dvfsrc_dump 2>/dev/null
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
        case "$name" in mmcblk*|sda|sdb|sdc|ufs*)
            awk -v n="$name" '{print n "=" $10}' "$path" 2>/dev/null
            ;;
        esac
    done
}

ufs_monitor_line() {
    base=/sys/devices/platform/soc/16810000.ufshci/monitor
    for name in monitor_enable read_nr_requests read_total_busy read_req_latency_min read_req_latency_avg read_req_latency_max write_nr_requests write_total_busy write_req_latency_min write_req_latency_avg write_req_latency_max; do
        value=$(compact_value "$base/$name")
        printf 'ufs_%s=%s ' "$name" "$(value_or_na "$value")"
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
    gpu_busy_value=$(gpu_busy)
    gpu_freq_value=$(gpu_freq)
    ddr_busy_value=$(ddr_busy)
    echo "ts=$(date +%s) focus=$focus_value focus_pss_kb=$(value_or_na "$(pss_for "$focus_pkg")") mem_available_kb=$(value_or_na "$(meminfo MemAvailable)") swap_free_kb=$(value_or_na "$(meminfo SwapFree)") swap_total_kb=$(value_or_na "$(meminfo SwapTotal)") pgscan_kswapd=$(value_or_na "$(vmstat pgscan_kswapd)") pgscan_direct=$(value_or_na "$(vmstat pgscan_direct)") pgsteal_kswapd=$(value_or_na "$(vmstat pgsteal_kswapd)") pgsteal_direct=$(value_or_na "$(vmstat pgsteal_direct)") pswpin=$(value_or_na "$(vmstat pswpin)") pswpout=$(value_or_na "$(vmstat pswpout)") oom_kill=$(value_or_na "$(vmstat oom_kill)") psi_mem_some=$(value_or_na "$(psi some /proc/pressure/memory)") psi_mem_full=$(value_or_na "$(psi full /proc/pressure/memory)") psi_io_some=$(value_or_na "$(psi some /proc/pressure/io)") psi_cpu_some=$(value_or_na "$(psi some /proc/pressure/cpu)") gpu_busy=$(value_or_na "$gpu_busy_value") gpu_freq=$(value_or_na "$gpu_freq_value") ddr_busy=$(value_or_na "$ddr_busy_value") camera_pss_kb=$(value_or_na "$(pss_for "$CAMERA_PACKAGE")") gpu_info_raw=$(value_or_na "$(gpu_info_raw)") gpu_freq_raw=$(value_or_na "$(gpu_freq_raw)") gpu_atc_raw=$(value_or_na "$(gpu_atc_raw)") gpu_limit=$(value_or_na "$(gpu_limit)") ddr_data_rate_mbps=$(value_or_na "$(ddr_data_rate)") dvfsrc_curr_dvfs_opp=$(value_or_na "$(dvfsrc_dump_value CURR_DVFS_OPP)") dvfsrc_curr_dram_opp=$(value_or_na "$(dvfsrc_dump_value CURR_DRAM_OPP)") dvfsrc_curr_emi_opp=$(value_or_na "$(dvfsrc_dump_value CURR_EMI_OPP)") $(zram_stats) $(ufs_monitor_line)"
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
        echo "=== gpu/ddr/ufs nodes ==="
        for p in \
            /sys/kernel/thermal/gpu_info \
            /sys/kernel/thermal/gpu_freq \
            /sys/kernel/thermal/gpu_atc \
            /sys/kernel/thermal/is_gpu_limit \
            /sys/kernel/thermal/dram_data_rate \
            /sys/devices/platform/soc/1c100000.dvfsrc/1c100000.dvfsrc:dvfsrc-helper/dvfsrc_dump \
            /sys/devices/platform/soc/16810000.ufshci/monitor/monitor_enable \
            /sys/devices/platform/soc/16810000.ufshci/monitor/read_total_busy \
            /sys/devices/platform/soc/16810000.ufshci/monitor/read_req_latency_avg \
            /sys/devices/platform/soc/16810000.ufshci/monitor/write_total_busy \
            /sys/devices/platform/soc/16810000.ufshci/monitor/write_req_latency_avg; do
            if [ -f "$p" ]; then echo "--- $p"; cat "$p" 2>/dev/null; else echo "--- $p=MISSING"; fi
        done
    } > "$dir/resource.txt" 2>&1
}

case "$1" in
    --line) line ;;
    --snapshot) snapshot "${2:-$DATA_DIR/runs/resource_snapshot}" ;;
    *) echo "usage: $0 --line | --snapshot DIR" >&2; exit 2 ;;
esac
