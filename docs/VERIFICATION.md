# R6 验证摘要

## 包完整性

| 项目 | 值 |
|---|---|
| 文件 | `FindX9ProGlobalStrategy-1.1.0-r6-final2.zip` |
| SHA-256 | `6ECE5FE7ED33EE0F334616472746A2E922875F04F1A39BA8B9705DCA3115C0DC` |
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
AB_OLD_PROFILE_REAPPLY_EXIT_STATUS=0
```

原始验证记录保存在本地工作区，GitHub 仓库只保留本摘要，避免把设备序列号、原始 logcat 和完整系统包一起公开。
