#!/system/bin/sh

MODDIR=${0%/*}
DATA_DIR=/data/adb/FindX9ProOptimizer
mkdir -p "$DATA_DIR/logs" 2>/dev/null
printf 'boot=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >> "$DATA_DIR/logs/module_boot.log" 2>/dev/null

# Re-apply only when the user previously opted in with --apply.
if [ -f "$DATA_DIR/active_profile" ]; then
    profile=$(cat "$DATA_DIR/active_profile" 2>/dev/null)
    case "$profile" in
        balanced|smooth|global|global_strategy|performance)
            sh "$MODDIR/scripts/optimizer.sh" --apply "$profile" --no-daemon \
                >> "$DATA_DIR/logs/optimizer_boot.log" 2>&1
            exec sh "$MODDIR/scripts/optimizer.sh" --daemon "$profile" \
                >> "$DATA_DIR/logs/recovery_daemon.log" 2>&1
            ;;
    esac
fi
exit 0
