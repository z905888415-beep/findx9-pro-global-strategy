#!/system/bin/sh

SCRIPT_DIR=${0%/*}
. "$SCRIPT_DIR/common.sh"

snapshot() {
    dir="${1:-$RUN_DIR/cpu_snapshot}"
    mkdir -p "$dir" 2>/dev/null
    {
        echo "timestamp=$(ts)"
        echo "=== uname ==="
        uname -a
        echo "=== cpu properties ==="
        getprop | grep -Ei 'cpu|soc|hardware|sched|uclamp|cpuset|performance|fps'
        echo "=== cpufreq policies ==="
        for p in /sys/devices/system/cpu/cpufreq/policy*; do
            [ -d "$p" ] || continue
            echo "--- $p"
            for f in scaling_governor scaling_cur_freq cpuinfo_cur_freq scaling_min_freq scaling_max_freq; do
                printf '%s=' "$f"
                cat "$p/$f" 2>/dev/null
            done
        done
        echo "=== cpuset/uclamp ==="
        find /dev/cpuset /dev/cpuctl /sys/fs/cgroup -maxdepth 3 -type f \( -name cpus -o -name cpu\.uclamp\.min -o -name cpu\.uclamp\.max -o -name cpu\.shares \) -print -exec sh -c 'printf "VALUE="; cat "$1" 2>/dev/null' sh {} \; 2>/dev/null
        echo "=== schedstat ==="
        cat /proc/schedstat 2>/dev/null
        echo "=== cpuinfo dump ==="
        dumpsys cpuinfo 2>&1
    } > "$dir/cpu.txt" 2>&1
}

line() {
    printf 'ts=%s' "$(date +%s)"
    for p in /sys/devices/system/cpu/cpufreq/policy*; do
        [ -d "$p" ] || continue
        id=$(basename "$p")
        cur=$(cat "$p/scaling_cur_freq" 2>/dev/null)
        gov=$(cat "$p/scaling_governor" 2>/dev/null)
        printf ' %s_freq=%s %s_gov=%s' "$id" "${cur:-}" "$id" "${gov:-}"
    done
    printf '\n'
}

case "$1" in
    --line) line ;;
    --snapshot) snapshot "$2" ;;
    *) echo "usage: $0 --line | --snapshot DIR" >&2; exit 2 ;;
esac
