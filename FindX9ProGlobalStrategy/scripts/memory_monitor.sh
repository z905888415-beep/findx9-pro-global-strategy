#!/system/bin/sh

SCRIPT_DIR=${0%/*}
. "$SCRIPT_DIR/common.sh"

snapshot_dir="$RUN_DIR/memory_snapshot"

write_counters() {
    out="$1"
    {
    memavail=$(get_meminfo_value MemAvailable)
    swaptotal=$(get_meminfo_value SwapTotal)
    swapfree=$(get_meminfo_value SwapFree)
    printf 'mem_available_kb\t%s\n' "${memavail:-0}"
    printf 'swap_total_kb\t%s\n' "${swaptotal:-0}"
    printf 'swap_free_kb\t%s\n' "${swapfree:-0}"
    for k in pswpin pswpout pgfault pgmajfault pgscan_kswapd pgscan_direct pgsteal_kswapd pgsteal_direct allocstall_normal allocstall_movable oom_kill; do
        printf '%s\t%s\n' "$k" "$(get_vmstat_value "$k")"
    done
    printf 'psi_memory_some_avg10\t%s\n' "$(get_psi_avg10 some)"
    printf 'psi_memory_full_avg10\t%s\n' "$(get_psi_avg10 full)"
    if [ -f /sys/block/zram0/mm_stat ]; then
        awk '{printf "zram_orig_data_kb\t%d\nzram_compr_data_kb\t%d\nzram_mem_used_kb\t%d\n", $1/1024, $2/1024, $3/1024}' /sys/block/zram0/mm_stat
    fi
    } > "$out"
}

snapshot() {
    dir="${1:-$snapshot_dir}"
    mkdir -p "$dir" 2>/dev/null
    {
        echo "timestamp=$(ts)"
        echo "profile=$PROFILE"
        echo "=== /proc/meminfo ==="
        cat /proc/meminfo
        echo "=== /proc/vmstat selected ==="
        grep -E '^(pswp|pgfault|pgmajfault|pgscan|pgsteal|allocstall|oom_kill)' /proc/vmstat
        echo "=== pressure ==="
        cat /proc/pressure/memory 2>/dev/null
        cat /proc/pressure/cpu 2>/dev/null
        cat /proc/pressure/io 2>/dev/null
        echo "=== /proc/swaps ==="
        cat /proc/swaps
        echo "=== zram ==="
        cat /sys/block/zram0/mm_stat 2>/dev/null
        cat /sys/block/zram0/io_stat 2>/dev/null
        cat /sys/block/zram0/comp_algorithm 2>/dev/null
        echo "=== lmk properties ==="
        getprop | grep -Ei 'lmk|lowmem|swap|zram|nandswap|hybridswap'
        echo "=== meminfo summary ==="
        dumpsys meminfo -S --local 2>&1
        echo "=== camera exit info ==="
        dumpsys activity exit-info "$CAMERA_PACKAGE" 2>&1
    } > "$dir/memory.txt" 2>&1
    write_counters "$dir/counters.tsv"
}

line() {
    printf 'ts=%s mem_available_kb=%s swap_free_kb=%s pswpin=%s pswpout=%s pgscan_kswapd=%s pgscan_direct=%s pgsteal_kswapd=%s pgsteal_direct=%s oom_kill=%s psi_some_avg10=%s psi_full_avg10=%s\n' \
        "$(date +%s)" \
        "$(get_meminfo_value MemAvailable)" \
        "$(get_meminfo_value SwapFree)" \
        "$(get_vmstat_value pswpin)" \
        "$(get_vmstat_value pswpout)" \
        "$(get_vmstat_value pgscan_kswapd)" \
        "$(get_vmstat_value pgscan_direct)" \
        "$(get_vmstat_value pgsteal_kswapd)" \
        "$(get_vmstat_value pgsteal_direct)" \
        "$(get_vmstat_value oom_kill)" \
        "$(get_psi_avg10 some)" \
        "$(get_psi_avg10 full)"
}

case "$1" in
    --line) line ;;
    --snapshot) snapshot "$2" ;;
    *) echo "usage: $0 --line | --snapshot DIR" >&2; exit 2 ;;
esac
