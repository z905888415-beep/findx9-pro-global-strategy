# Find X9 Pro Global Strategy R6 — PLG110 / Dimensity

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
  ZRAM usage, reclaim counters, camera PSS, GPU load/frequency, the live MTK
  thermal GPU/DDR nodes, DVFSRC OPP state, UFS monitor counters and the real
  `sdc` block I/O ticks. Reclaim protection enters only after consecutive
  threshold hits and returns after recovery samples.
- `run_test.sh`: validates every launched stage by checking the resolved
  activity and focused package. Disabled or unresolved configured packages are
  replaced by an enabled launchable package, so after-camera and app-switch
  A/B results are not silently recorded against the camera.
- `app_sweep.sh`: enumerates every launchable package, records pre-launch,
  active, post-switch and post-force-stop PSS/PSI/SwapFree/ZRAM/reclaim data,
  and ranks the apps that approach the memory-pressure thresholds. It is an
  analyzer pass and does not alter scheduler or thermal controls.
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

5. Sweep all launchable apps and locate the memory-retention boundary:

   `sh /data/adb/modules/FindX9ProOptimizer/scripts/app_sweep.sh --run`

   For a short smoke test use `APP_SWEEP_MAX_APPS=8`; the full run writes a
   TSV summary and ranked report under `/data/adb/FindX9ProOptimizer/app_sweep/`.
   `RECLAIM_PRESSURE` means a memory/reclaim threshold was crossed; a PSI-only
   transient is reported separately as `PSI_SPIKE`.
   To measure the recents-retention limit without force-stopping between
   launches, run `app_sweep.sh --chain`; the chain stops at the first configured
   memory/reclaim threshold and then cleans up the packages it launched.

The first A/B run should compare stock/smooth against `global_strategy` with
frame time, jank, PSI, ZRAM, PSS, GPU, DDR, UFS and temperature records. A run
with a failed focus validation exits with status 3 and lists the invalid stage
in `metadata.txt`.
