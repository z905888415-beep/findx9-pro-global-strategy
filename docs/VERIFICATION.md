# R6 验证摘要

## 包完整性

| 项目 | 值 |
|---|---|
| 文件 | `FindX9ProGlobalStrategy-1.1.0-r6-final4.zip` |
| SHA-256 | `0BC76BEC87287BD2D4CD70C088DD6D2D7000E9B8692D0886019B117984FF9428` |
| 压缩包文件集 | `FILE_SET_EQUAL=True` |
| Shell syntax | `HOST_SH_SYNTAX=PASS`、`REMOTE_SH_SYNTAX=PASS` |

## 实机验证输出

```text
declared_policy1=/sys/devices/system/cpu/cpufreq/policy0
declared_policy2=/sys/devices/system/cpu/cpufreq/policy4
declared_policy3=/sys/devices/system/cpu/cpufreq/policy7
RESOURCE_STATE=BALANCED
MEM_STATE=NORMAL
SCENE_TOUCH_TOP=8.00
SCENE_TOUCH_FOREGROUND=2.00
THERMALD=running
THERMAL_CORE=running
GPU_INFO=29308,1716000,260000
DDR_DATA_RATE_MBPS=1536
DVFSRC_CURR_DRAM_OPP=8
UFS_MONITOR_ENABLE=0
UFS_BLOCK=sdc
R6_APP_SWITCH_SMOKE=5/5_FOCUS_PASS
```

## A/B 输出

```text
AB_BASELINE_EXIT_STATUS=0
AB_CANDIDATE_EXIT_STATUS=0
AB_EXIT_STATUS=0
AB_AUTO_ROLLBACK_EXIT_STATUS=0
AB_EXPLICIT_STAGED_ROLLBACK_EXIT_STATUS=0
```

## 全量 APP 留存边界

```text
launchable_packages=115
individual_pass=50
individual_psi_spike=44
individual_reclaim_pressure=17
individual_focus_fail=4
lowest_mem_available_kb=2963260
highest_single_app_pss_kb=1981178
chain_first_limit_at=9
chain_previous_apps_retained=8
chain_mem_available_kb=4281916
chain_oom_kill=3
```

结论：单 APP 扫描没有到达物理 RAM 极限；连续留存在仍有约 4.28GB MemAvailable 时出现 reclaim/PSI 边界。顺序 A/B 的候选段有一次 OOM 计数增量，所以候选优化保持手动激活，不在后台自动打开。

原始验证记录保存在本地工作区，GitHub 仓库只保留本摘要，避免把设备序列号、原始 logcat 和完整系统包一起公开。
