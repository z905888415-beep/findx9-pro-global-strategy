#!/system/bin/sh

# Read-only memory-retention sweep for every launchable package. It launches
# apps only to measure focus, PSS, reclaim and post-switch retention; it does
# not change scheduler, thermal, LMKD, ZRAM or vendor hint controls.
SCRIPT_DIR=${0%/*}
. "$SCRIPT_DIR/common.sh"

ensure_root || exit 1

SWEEP_ROOT=${SWEEP_ROOT:-$DATA_DIR/app_sweep}
RUN_ID=${RUN_ID:-$(date '+%Y%m%d_%H%M%S')}
OUT_DIR=${OUT_DIR:-$SWEEP_ROOT/$RUN_ID}
HOLD_SEC=${APP_SWEEP_HOLD_SEC:-3}
LAUNCH_WAIT_SEC=${APP_SWEEP_LAUNCH_WAIT_SEC:-2}
RETURN_WAIT_SEC=${APP_SWEEP_RETURN_WAIT_SEC:-2}
MAX_APPS=${APP_SWEEP_MAX_APPS:-0}
USER_ONLY=${APP_SWEEP_USER_ONLY:-0}
FAST_MODE=${APP_SWEEP_FAST:-1}
CHAIN_RECLAIM_DELTA=${APP_SWEEP_CHAIN_RECLAIM_DELTA:-4096}
COMPONENTS_FILE="$OUT_DIR/launcher_components.txt"
PACKAGES_FILE="$OUT_DIR/packages.txt"
DISABLED_FILE="$OUT_DIR/disabled.txt"
SUMMARY_FILE="$OUT_DIR/summary.tsv"
REPORT_FILE="$OUT_DIR/report.txt"

mkdir -p "$OUT_DIR" "$SWEEP_ROOT" 2>/dev/null

log() { printf '[%s] %s\n' "$(ts)" "$*" | tee -a "$OUT_DIR/sweep.log"; }
num() { printf '%s' "$1" | grep -Eq '^[0-9]+([.][0-9]+)?$'; }
csv_has() {
    list="$1"
    want="$2"
    old_ifs="$IFS"
    IFS=','
    for item in $list; do
        [ "$item" = "$want" ] && { IFS="$old_ifs"; return 0; }
    done
    IFS="$old_ifs"
    return 1
}

collect_packages() {
    cmd package query-activities --brief \
        -a android.intent.action.MAIN -c android.intent.category.LAUNCHER 2>/dev/null \
        | awk '$1 ~ /^[A-Za-z0-9_.]+\/[^[:space:]]+$/ {print $1}' \
        | sort -u > "$COMPONENTS_FILE"
    if [ ! -s "$COMPONENTS_FILE" ]; then
        : > "$COMPONENTS_FILE"
        for pkg in $(pm list packages 2>/dev/null | sed 's/^package://'); do
            activity=$(cmd package resolve-activity --brief "$pkg" 2>/dev/null \
                | awk -v p="$pkg" '$0 ~ ("^" p "/") {print; exit}')
            [ -n "$activity" ] && echo "$activity" >> "$COMPONENTS_FILE"
        done
        sort -u "$COMPONENTS_FILE" -o "$COMPONENTS_FILE"
    fi
    awk -F/ '{print $1}' "$COMPONENTS_FILE" | sort -u > "$PACKAGES_FILE.all"
    if [ "$USER_ONLY" = 1 ]; then
        pm list packages -3 2>/dev/null | sed 's/^package://' | sort -u > "$PACKAGES_FILE.user"
        grep -Fxf "$PACKAGES_FILE.user" "$PACKAGES_FILE.all" > "$PACKAGES_FILE" 2>/dev/null || : > "$PACKAGES_FILE"
    else
        cp "$PACKAGES_FILE.all" "$PACKAGES_FILE"
    fi
    pm list packages -d 2>/dev/null | sed 's/^package://' | sort -u > "$DISABLED_FILE"
    rm -f "$PACKAGES_FILE.all" "$PACKAGES_FILE.user" 2>/dev/null
}

component_for() {
    pkg="$1"
    awk -v p="$pkg" -F/ '$1 == p {print; exit}' "$COMPONENTS_FILE"
}

metric_field() {
    line="$1"
    key="$2"
    printf '%s\n' "$line" | awk -v k="$key" '{for (i=1;i<=NF;i++) if ($i ~ ("^" k "=")) {sub("^" k "=", "", $i); print $i; exit}}'
}

pss_sum() {
    pkg="$1"
    total=0
    for pid in $(pidof "$pkg" 2>/dev/null); do
        value=$(awk '/^Pss:/ {print $2; exit}' "/proc/$pid/smaps_rollup" 2>/dev/null)
        case "$value" in ''|*[!0-9]*) ;; *) total=$((total + value)) ;; esac
    done
    echo "$total"
}

fast_metric_line() {
    zram_pct=0
    if [ -f /sys/block/zram0/mm_stat ] && [ -f /sys/block/zram0/disksize ]; then
        set -- $(cat /sys/block/zram0/mm_stat 2>/dev/null)
        zram_used=${3:-0}
        zram_disk=$(cat /sys/block/zram0/disksize 2>/dev/null)
        zram_pct=$(awk -v used="$zram_used" -v disk="$zram_disk" 'BEGIN {if (disk > 0) printf "%.2f", used * 100 / disk; else print 0}')
    fi
    echo "mem_available_kb=$(get_meminfo_value MemAvailable) swap_free_kb=$(get_meminfo_value SwapFree) psi_mem_some=$(get_psi_avg10 some) psi_mem_full=$(get_psi_avg10 full) pswpout=$(get_vmstat_value pswpout) pgscan_direct=$(get_vmstat_value pgscan_direct) oom_kill=$(get_vmstat_value oom_kill) zram_used_pct=$zram_pct"
}

sample() {
    phase="$1"
    pkg="$2"
    component="$3"
    launch_rc="$4"
    expected="$5"
    if [ "$FAST_MODE" = 1 ]; then
        metric=$(fast_metric_line)
    else
        metric=$(sh "$SCRIPT_DIR/metrics.sh" --line 2>/dev/null | head -n 1)
    fi
    focus_value=''
    focus_pkg=NA
    case "$phase" in
        pre|launch|post_return)
            focus_value=$(get_focus)
            focus_pkg=$(printf '%s' "$focus_value" | cut -d/ -f1)
            [ -n "$focus_pkg" ] || focus_pkg=NA
            ;;
    esac
    focus_valid=NA
    [ "$phase" = launch ] && {
        [ "$focus_pkg" = "$expected" ] && focus_valid=1 || focus_valid=0
    }
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$INDEX" "$phase" "$pkg" "$component" "$launch_rc" "${focus_pkg:-NA}" \
        "$focus_valid" "$(pss_sum "$pkg")" \
        "$(metric_field "$metric" mem_available_kb)" \
        "$(metric_field "$metric" swap_free_kb)" \
        "$(metric_field "$metric" psi_mem_some)" \
        "$(metric_field "$metric" psi_mem_full)" \
        "$(metric_field "$metric" pswpout)" \
        "$(metric_field "$metric" pgscan_direct)" \
        "$(metric_field "$metric" oom_kill)" \
        "$(metric_field "$metric" zram_used_pct)" >> "$CURRENT_FILE"
}

summarize() {
    file="$1"
    awk -F '\t' -v low_mem="${MEM_AVAILABLE_LOW_KB:-1048576}" \
        -v low_swap="${SWAP_FREE_LOW_KB:-524288}" \
        -v high_psi="${PSI_MEM_FULL_HIGH:-0.5}" \
        -v high_zram="${ZRAM_USED_PCT_HIGH:-75}" \
        -v high_reclaim="${RECLAIM_DELTA_HIGH:-64}" '
        NR == 1 {next}
        function n(v) {return v ~ /^[0-9]+([.][0-9]+)?$/}
        {
            if ($2 == "pre") {pre_swap=$10; pre_scan=$14; pre_out=$13; pre_oom=$15}
            if ($2 == "launch") {launch_rc=$5; launch_focus=$6; launch_valid=$7}
            if (n($8) && ($8 + 0) > max_pss) max_pss=$8 + 0
            if (n($9) && (!have_mem || ($9 + 0) < min_mem)) {min_mem=$9 + 0; have_mem=1}
            if (n($10) && (!have_swap || ($10 + 0) < min_swap)) {min_swap=$10 + 0; have_swap=1}
            if (n($12) && ($12 + 0) > max_psi) max_psi=$12 + 0
            if (n($16) && ($16 + 0) > max_zram) max_zram=$16 + 0
            if ($2 == "post_return") post_focus=$6
            last_swap=$10; last_scan=$14; last_out=$13; last_oom=$15
        }
        END {
            delta_swap=(n(last_swap) && n(pre_swap)) ? last_swap-pre_swap : "NA"
            delta_scan=(n(last_scan) && n(pre_scan)) ? last_scan-pre_scan : "NA"
            delta_out=(n(last_out) && n(pre_out)) ? last_out-pre_out : "NA"
            delta_oom=(n(last_oom) && n(pre_oom)) ? last_oom-pre_oom : "NA"
            status="PASS"
            if (launch_rc != 0 || launch_valid != 1) status="FOCUS_FAIL"
            if ((have_mem && min_mem < low_mem) || (have_swap && min_swap < low_swap) || max_zram > high_zram || (n(delta_scan) && delta_scan > high_reclaim) || (n(delta_oom) && delta_oom > 0)) status="RECLAIM_PRESSURE"
            else if (max_psi > high_psi) status="PSI_SPIKE"
            printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", \
                $3, $4, launch_rc, launch_focus, max_pss+0, min_mem+0, min_swap+0, max_psi+0, max_zram+0, delta_swap, delta_scan, delta_out, status
        }
    ' "$file"
}

run_one() {
    pkg="$1"
    component="$2"
    INDEX=$3
    CURRENT_FILE="$OUT_DIR/app_${INDEX}.tsv"
    printf 'seq\tphase\tpackage\tcomponent\tlaunch_rc\tfocus_pkg\tfocus_valid\tapp_pss_kb\tmem_available_kb\tswap_free_kb\tpsi_mem_some\tpsi_mem_full\tpswpout\tpgscan_direct\toom_kill\tzram_used_pct\n' > "$CURRENT_FILE"
    input keyevent 3 >/dev/null 2>&1
    sleep 1
    am force-stop "$pkg" >/dev/null 2>&1
    sample pre "$pkg" "$component" 0 "$pkg"
    monkey -p "$pkg" 1 > "$OUT_DIR/monkey.log" 2>&1
    launch_rc=$?
    sleep "$LAUNCH_WAIT_SEC"
    sample launch "$pkg" "$component" "$launch_rc" "$pkg"
    i=0
    while [ "$i" -lt "$HOLD_SEC" ]; do
        sleep 1
        sample hold "$pkg" "$component" "$launch_rc" "$pkg"
        i=$((i + 1))
    done
    input keyevent 3 >/dev/null 2>&1
    sleep "$RETURN_WAIT_SEC"
    sample post_return "$pkg" "$component" "$launch_rc" "$pkg"
    am force-stop "$pkg" >/dev/null 2>&1
    sleep 1
    sample post_force_stop "$pkg" "$component" "$launch_rc" "$pkg"
    summarize "$CURRENT_FILE" >> "$SUMMARY_FILE"
    rm -f "$CURRENT_FILE" 2>/dev/null
}

inventory() {
    collect_packages
    {
        echo "generated=$(ts)"
        echo "user_only=$USER_ONLY"
        echo "launcher_components=$(wc -l < "$COMPONENTS_FILE" 2>/dev/null)"
        echo "packages=$(wc -l < "$PACKAGES_FILE" 2>/dev/null)"
        echo "disabled=$(wc -l < "$DISABLED_FILE" 2>/dev/null)"
        echo "=== packages ==="
        cat "$PACKAGES_FILE"
        echo "=== components ==="
        cat "$COMPONENTS_FILE"
    } > "$OUT_DIR/inventory.txt"
    cat "$OUT_DIR/inventory.txt"
}

run_sweep() {
    collect_packages
    printf 'package\tcomponent\tlaunch_rc\tlaunch_focus\tmax_app_pss_kb\tmin_mem_available_kb\tmin_swap_free_kb\tmax_psi_mem_full\tmax_zram_used_pct\tdelta_swap_free\tdelta_pgscan_direct\tdelta_pswpout\tstatus\n' > "$SUMMARY_FILE"
    count=0
    total=$(wc -l < "$PACKAGES_FILE" 2>/dev/null)
    log "SWEEP start packages=$total hold_sec=$HOLD_SEC user_only=$USER_ONLY"
    while read -r pkg; do
        [ -n "$pkg" ] || continue
        grep -Fqx "$pkg" "$DISABLED_FILE" 2>/dev/null && { log "SKIP disabled package=$pkg"; continue; }
        csv_has "${APP_SWEEP_EXCLUDE_PACKAGES:-}" "$pkg" && { log "SKIP excluded package=$pkg"; continue; }
        component=$(component_for "$pkg")
        [ -n "$component" ] || { log "SKIP no_component package=$pkg"; continue; }
        [ "$MAX_APPS" -gt 0 ] 2>/dev/null && [ "$count" -ge "$MAX_APPS" ] && break
        count=$((count + 1))
        log "APP $count package=$pkg component=$component"
        run_one "$pkg" "$component" "$count"
    done < "$PACKAGES_FILE"
    {
        echo "App sweep report"
        echo "run_dir=$OUT_DIR"
        echo "generated=$(ts)"
        echo "tested=$count"
        echo
        echo "=== pressure/retention candidates ==="
        awk -F '\t' 'NR == 1 || $13 != "PASS"' "$SUMMARY_FILE" | sort -t "$(printf '\t')" -k13,13 -k5,5nr
        echo
        echo "=== highest PSS ==="
        { head -n 1 "$SUMMARY_FILE"; tail -n +2 "$SUMMARY_FILE" | sort -t "$(printf '\t')" -k5,5nr | head -n 20; }
        echo
        echo "=== lowest MemAvailable ==="
        { head -n 1 "$SUMMARY_FILE"; tail -n +2 "$SUMMARY_FILE" | sort -t "$(printf '\t')" -k6,6n | head -n 20; }
    } > "$REPORT_FILE"
    log "SWEEP complete tested=$count summary=$SUMMARY_FILE report=$REPORT_FILE"
    cat "$REPORT_FILE"
}

chain_count_alive() {
    file="$1"
    count=0
    while read -r pkg; do
        [ -n "$pkg" ] || continue
        [ -n "$(pidof "$pkg" 2>/dev/null)" ] && count=$((count + 1))
    done < "$file"
    echo "$count"
}

chain_pss_sum() {
    file="$1"
    total=0
    while read -r pkg; do
        [ -n "$pkg" ] || continue
        value=$(pss_sum "$pkg")
        num "$value" && total=$((total + value))
    done < "$file"
    echo "$total"
}

chain_sweep() {
    collect_packages
    chain_file="$OUT_DIR/chain.tsv"
    chain_packages="$OUT_DIR/chain_packages.txt"
    chain_report="$OUT_DIR/chain_report.txt"
    printf 'seq\tpackage\tcomponent\tlaunch_rc\tfocus_pkg\tfocus_valid\tapp_pss_kb\tretained_alive_before\tretained_alive_after\tretained_pss_kb\tmem_available_kb\tswap_free_kb\tpsi_mem_full\tzram_used_pct\tpswpout\tpgscan_direct\toom_kill\tstatus\n' > "$chain_file"
    : > "$chain_packages"
    count=0
    limit_at=0
    baseline_oom=''
    baseline_scan=''
    total=$(wc -l < "$PACKAGES_FILE" 2>/dev/null)
    log "CHAIN start packages=$total hold_sec=${CHAIN_HOLD_SEC:-1} stop_on_pressure=${CHAIN_STOP_ON_PRESSURE:-1}"
    while read -r pkg; do
        [ -n "$pkg" ] || continue
        grep -Fqx "$pkg" "$DISABLED_FILE" 2>/dev/null && { log "CHAIN skip disabled package=$pkg"; continue; }
        csv_has "${APP_SWEEP_EXCLUDE_PACKAGES:-}" "$pkg" && { log "CHAIN skip excluded package=$pkg"; continue; }
        component=$(component_for "$pkg")
        [ -n "$component" ] || continue
        [ "$MAX_APPS" -gt 0 ] 2>/dev/null && [ "$count" -ge "$MAX_APPS" ] && break
        count=$((count + 1))
        alive_before=$(chain_count_alive "$chain_packages")
        monkey -p "$pkg" 1 > "$OUT_DIR/chain_monkey.log" 2>&1
        launch_rc=$?
        sleep "${CHAIN_HOLD_SEC:-1}"
        if [ "$FAST_MODE" = 1 ]; then metric=$(fast_metric_line); else metric=$(sh "$SCRIPT_DIR/metrics.sh" --line 2>/dev/null | head -n 1); fi
        focus_value=$(get_focus)
        focus_pkg=$(printf '%s' "$focus_value" | cut -d/ -f1)
        [ -n "$focus_pkg" ] || focus_pkg=NA
        focus_valid=0
        [ "$focus_pkg" = "$pkg" ] && focus_valid=1
        alive_after=$(chain_count_alive "$chain_packages")
        retained_pss=$(chain_pss_sum "$chain_packages")
        mem=$(metric_field "$metric" mem_available_kb)
        swap=$(metric_field "$metric" swap_free_kb)
        psi_full=$(metric_field "$metric" psi_mem_full)
        zram=$(metric_field "$metric" zram_used_pct)
        pswpout=$(metric_field "$metric" pswpout)
        pgscan=$(metric_field "$metric" pgscan_direct)
        oom=$(metric_field "$metric" oom_kill)
        [ -n "$baseline_oom" ] || baseline_oom="$oom"
        [ -n "$baseline_scan" ] || baseline_scan="$pgscan"
        status=CONTINUE
        if [ "$launch_rc" -ne 0 ] || [ "$focus_valid" -ne 1 ]; then status=FOCUS_FAIL; fi
        if (num "$mem" && [ "$mem" -lt "${MEM_AVAILABLE_LOW_KB:-1048576}" ]) \
            || (num "$swap" && [ "$swap" -lt "${SWAP_FREE_LOW_KB:-524288}" ]) \
            || (num "$zram" && awk -v a="$zram" -v b="${ZRAM_USED_PCT_HIGH:-75}" 'BEGIN {exit !(a > b)}') \
            || (num "$pgscan" && num "$baseline_scan" && [ "$pgscan" -gt "$baseline_scan" ] && [ $((pgscan - baseline_scan)) -gt "$CHAIN_RECLAIM_DELTA" ] && num "$psi_full" && awk -v a="$psi_full" -v b="${PSI_MEM_FULL_HIGH:-0.5}" 'BEGIN {exit !(a > b)}') \
            || (num "$oom" && num "$baseline_oom" && [ "$oom" -gt "$baseline_oom" ]); then
            status=LIMIT_REACHED
            [ "$limit_at" -eq 0 ] && limit_at="$count"
        elif num "$psi_full" && awk -v a="$psi_full" -v b="${PSI_MEM_FULL_HIGH:-0.5}" 'BEGIN {exit !(a > b)}'; then
            status=PSI_SPIKE
        fi
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$count" "$pkg" "$component" "$launch_rc" "$focus_pkg" "$focus_valid" \
            "$(pss_sum "$pkg")" "$alive_before" "$alive_after" "$retained_pss" \
            "$mem" "$swap" "$psi_full" "$zram" "$pswpout" "$pgscan" "$oom" "$status" >> "$chain_file"
        echo "$pkg" >> "$chain_packages"
        log "CHAIN app=$count package=$pkg status=$status mem_available_kb=$mem swap_free_kb=$swap retained_alive=$alive_after retained_pss_kb=$retained_pss"
        [ "$status" = LIMIT_REACHED ] && [ "${CHAIN_STOP_ON_PRESSURE:-1}" = 1 ] && break
    done < "$PACKAGES_FILE"
    input keyevent 3 >/dev/null 2>&1
    if [ "${CHAIN_CLEANUP:-1}" = 1 ]; then
        while read -r pkg; do [ -n "$pkg" ] && am force-stop "$pkg" >/dev/null 2>&1; done < "$chain_packages"
    fi
    {
        echo "App retention chain report"
        echo "run_dir=$OUT_DIR"
        echo "generated=$(ts)"
        echo "tested=$count"
        echo "limit_reached_at=$limit_at"
        echo
        echo "=== chain ==="
        cat "$chain_file"
        echo
        echo "=== first limit rows ==="
        awk -F '\t' 'NR == 1 || $18 == "LIMIT_REACHED"' "$chain_file"
    } > "$chain_report"
    log "CHAIN complete tested=$count limit_reached_at=$limit_at report=$chain_report"
    cat "$chain_report"
}

case "$1" in
    --inventory) inventory ;;
    --run|"") run_sweep ;;
    --chain) chain_sweep ;;
    *) echo "usage: $0 --inventory | --run | --chain" >&2; exit 2 ;;
esac
