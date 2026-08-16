#!/system/bin/sh

# Analyzer-only boundary: create the private data directory only.
# This file deliberately does not write /proc, /sys, properties, package state,
# thermal controls, LMKD settings, cpusets, uclamp, or refresh-rate controls.

DATA_DIR=/data/adb/FindX9ProOptimizer
mkdir -p "$DATA_DIR/runs" "$DATA_DIR/logs" "$DATA_DIR/state" "$DATA_DIR/stack" "$DATA_DIR/ab" 2>/dev/null
chmod 0700 "$DATA_DIR" "$DATA_DIR/runs" "$DATA_DIR/logs" "$DATA_DIR/state" "$DATA_DIR/stack" "$DATA_DIR/ab" 2>/dev/null
exit 0
