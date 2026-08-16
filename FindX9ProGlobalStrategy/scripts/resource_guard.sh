#!/system/bin/sh

SCRIPT_DIR=${0%/*}
MODDIR=${MODDIR:-$(cd "$SCRIPT_DIR/.." 2>/dev/null && pwd)}
DATA_DIR=${DATA_DIR:-/data/adb/FindX9ProOptimizer}
PROFILE_FILE=${PROFILE_FILE:-$MODDIR/config/global_strategy.conf}
[ -f "$PROFILE_FILE" ] && . "$PROFILE_FILE"
STATE_DIR="$DATA_DIR/state"
GUARD_STATE="$STATE_DIR/resource_guard.tsv"
mkdir -p "$STATE_DIR" "$DATA_DIR/logs" 2>/dev/null

field() { printf '%s\n' "$METRIC_LINE" | awk -v k="$1" '{for (i=1;i<=NF;i++) if ($i ~ ("^" k "=")) {sub("^" k "=", "", $i); print $i; exit}}'; }
gt() { awk -v a="$1" -v b="$2" 'BEGIN {if (a == "" || b == "") exit 1; exit !(a > b)}'; }
lt() { awk -v a="$1" -v b="$2" 'BEGIN {if (a == "" || b == "") exit 1; exit !(a < b)}'; }
num() { printf '%s' "$1" | grep -Eq '^[0-9]+([.][0-9]+)?$'; }

load_state() {
    HIGH_COUNT=0
    RECOVER_COUNT=0
    MEM_STATE=NORMAL
    PREV_PGSCAN=0
    [ -f "$GUARD_STATE" ] || return 0
    while IFS="=" read -r k v; do
        case "$k" in
            high_count) HIGH_COUNT="$v" ;;
            recover_count) RECOVER_COUNT="$v" ;;
            mem_state) MEM_STATE="$v" ;;
            prev_pgscan) PREV_PGSCAN="$v" ;;
        esac
    done < "$GUARD_STATE"
}

save_state() {
    {
        echo "high_count=$HIGH_COUNT"
        echo "recover_count=$RECOVER_COUNT"
        echo "mem_state=$MEM_STATE"
        echo "prev_pgscan=$PREV_PGSCAN"
    } > "$GUARD_STATE"
}

metric_line() {
    METRIC_LINE=$(sh "$SCRIPT_DIR/metrics.sh" --line 2>/dev/null | head -n 1)
}

resource_class() {
    gpu=$(field gpu_busy)
    io=$(field psi_io_some)
    cpu=$(field psi_cpu_some)
    if num "$gpu" && gt "$gpu" "${GPU_BUSY_HIGH:-80}"; then
        echo GPU_BOUND
    elif num "$io" && gt "$io" "${IO_PSI_HIGH:-5.0}"; then
        echo IO_BOUND
    elif num "$cpu" && gt "$cpu" "${CPU_PSI_HIGH:-8.0}"; then
        echo CPU_BOUND
    else
        echo BALANCED
    fi
}

memory_step() {
    metric_line
    mem=$(field mem_available_kb)
    swap=$(field swap_free_kb)
    psi_some=$(field psi_mem_some)
    psi_full=$(field psi_mem_full)
    camera_pss=$(field camera_pss_kb)
    pgscan=$(field pgscan_direct)
    zram_pct=$(field zram_used_pct)
    load_state

    storm=0
    if num "$mem" && lt "$mem" "${MEM_AVAILABLE_LOW_KB:-1048576}"; then storm=1; fi
    if num "$swap" && lt "$swap" "${SWAP_FREE_LOW_KB:-524288}"; then storm=1; fi
    if num "$psi_some" && gt "$psi_some" "${PSI_MEM_SOME_HIGH:-5.0}"; then storm=1; fi
    if num "$psi_full" && gt "$psi_full" "${PSI_MEM_FULL_HIGH:-0.5}"; then storm=1; fi
    if num "$camera_pss" && gt "$camera_pss" "${PSS_CAMERA_HIGH_KB:-1048576}"; then storm=1; fi
    pgscan_delta=0
    if num "$pgscan" && num "$PREV_PGSCAN" && [ "$PREV_PGSCAN" -gt 0 ] 2>/dev/null && gt "$pgscan" "$PREV_PGSCAN"; then pgscan_delta=$((pgscan - PREV_PGSCAN)); fi
    PREV_PGSCAN="${pgscan:-$PREV_PGSCAN}"
    if num "$zram_pct" && gt "$zram_pct" "${ZRAM_USED_PCT_HIGH:-75}"; then
        if (num "$psi_some" && gt "$psi_some" "${PSI_MEM_SOME_HIGH:-5.0}") || (num "$mem" && lt "$mem" "${MEM_AVAILABLE_LOW_KB:-1048576}"); then storm=1; fi
    fi
    if [ "$pgscan_delta" -gt "${RECLAIM_DELTA_HIGH:-64}" ] 2>/dev/null; then storm=1; fi

    if [ "$storm" -eq 1 ]; then
        HIGH_COUNT=$((HIGH_COUNT + 1))
        RECOVER_COUNT=0
        [ "$HIGH_COUNT" -ge 3 ] && MEM_STATE=RECLAIM_STORM
    else
        RECOVER_COUNT=$((RECOVER_COUNT + 1))
        HIGH_COUNT=0
        [ "$RECOVER_COUNT" -ge 5 ] && MEM_STATE=NORMAL
    fi
    save_state
    echo "MEM_STATE=$MEM_STATE mem_available_kb=$mem swap_free_kb=$swap psi_some=$psi_some psi_full=$psi_full camera_pss_kb=$camera_pss pgscan_direct=$pgscan pgscan_delta=$pgscan_delta zram_used_pct=$zram_pct"
}

case "$1" in
    --classify)
        metric_line
        echo "RESOURCE_STATE=$(resource_class) METRICS=$METRIC_LINE"
        ;;
    --memory|--step)
        memory_step
        ;;
    *) echo "usage: $0 --classify | --memory" >&2; exit 2 ;;
esac
