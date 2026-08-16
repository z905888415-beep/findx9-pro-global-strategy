#!/system/bin/sh

SCRIPT_DIR=${0%/*}
exec sh "$SCRIPT_DIR/optimizer.sh" --restore
