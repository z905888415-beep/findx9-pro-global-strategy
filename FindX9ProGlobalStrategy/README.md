# Find X9 Pro Global Strategy 1.0 — PLG110 / Dimensity

## Purpose

This module is the full adaptive bridge built from the PLG110 live traces and
the PMA110/PLG110 policy comparison. It keeps the vendor MTK power stack in
place and coordinates around its real runtime nodes instead of copying QTI
files into an MTK device.

## Runtime layers

- `node_map.sh`: discovers the actual cpufreq topology and maps declared
  policy0/1/2/3/4/5/6/7 references onto the runtime policy0/4/7 groups. Missing
  `sugov_ext` paths are recorded as no-op. Rate changes are transient and
  restored after the scene.
- `global_controller.sh`: classifies desktop, touch/scroll, launch, switch,
  camera, video, game and return scenes from focus and input events. Games are
  matched from `GAME_PACKAGES` or Android's `android.intent.category.GAME`.
- `fpsgo_bridge.sh` and `stack_probe.sh`: observe and coordinate FPSGO,
  MBrain, ORMS, URCC and thermal service state. Existing FPSGO raw/display
  nodes receive a short scene hint and are restored on transition.
- `resource_guard.sh` and `metrics.sh`: sample PSI, MemAvailable, SwapFree,
  ZRAM usage, reclaim counters, camera PSS, GPU load/frequency, DDR load and
  UFS I/O ticks. Reclaim protection enters only after consecutive threshold
  hits and returns after recovery samples.
- `rollback.sh`: stops the controller and restores every saved node.

## Control boundary

The module writes only discovered, writable uclamp/swappiness/FPSGO scene nodes
and transient `sugov_ext` rate nodes. Thermal zones and thermal services remain
active. CPU frequency min/max, governor, cpuset, LMKD/minfree, ZRAM size, GPU
frequency and DDR/UFS limits remain vendor-owned; their runtime signals are
used to select the scene and guard CPU boosts.

## Install and test

1. Install the ZIP in KernelSU/Magisk and reboot.
2. Apply the candidate from root:

   `sh /data/adb/modules/FindX9ProOptimizer/scripts/optimizer.sh --apply global_strategy`

3. Run the same desktop → camera → photo → app-switch → video/social → game
   sequence. The analyzer writes state under
   `/data/adb/FindX9ProOptimizer/`.
4. Restore the saved baseline:

   `sh /data/adb/modules/FindX9ProOptimizer/scripts/rollback.sh`

The first A/B run should compare stock/smooth against `global_strategy` with
frame time, jank, PSI, ZRAM, PSS, GPU, DDR, UFS and temperature records.
