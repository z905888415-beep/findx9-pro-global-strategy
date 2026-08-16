#!/system/bin/sh

SCRIPT_DIR=${0%/*}
. "$SCRIPT_DIR/common.sh"

snapshot() {
    dir="${1:-$RUN_DIR/thermal_snapshot}"
    mkdir -p "$dir" 2>/dev/null
    {
        echo "timestamp=$(ts)"
        echo "=== thermal service ==="
        dumpsys thermalservice 2>&1
        echo "=== thermal properties ==="
        getprop | grep -Ei 'thermal|throttle|horae|powerhal|performance'
        echo "=== thermal zones ==="
        for z in /sys/class/thermal/thermal_zone*; do
            [ -f "$z/type" ] || continue
            printf '%s type=' "$z"
            cat "$z/type" 2>/dev/null
            printf ' temp='
            cat "$z/temp" 2>/dev/null
        done
    } > "$dir/thermal.txt" 2>&1
}

line() {
    printf 'ts=%s cpu_mc=%s soc_mc=%s skin_mc=%s gpu_mc=%s camera_mc=%s battery_mc=%s\n' \
        "$(date +%s)" \
        "$(zone_temp master_cp_temp)" \
        "$(zone_temp soc_max)" \
        "$(zone_temp vtskin-max)" \
        "$(zone_temp gpu0)" \
        "$(zone_temp camera0)" \
        "$(zone_temp battery)"
}

case "$1" in
    --line) line ;;
    --snapshot) snapshot "$2" ;;
    *) echo "usage: $0 --line | --snapshot DIR" >&2; exit 2 ;;
esac
