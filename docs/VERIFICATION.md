# R5 验证摘要

## 包完整性

| 项目 | 值 |
|---|---|
| 文件 | `FindX9ProGlobalStrategy-1.0.0-r5.zip` |
| SHA-256 | `97F872E3600F43085F8626E591DE697CEC36B7F0B8B4CE34CB10E2A9598C3BF2` |
| 压缩包文件集 | `FILE_SET_EQUAL=True` |
| Shell syntax | `SYNTAX_EXIT=0` |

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
GLOBAL_STRATEGY_DEVICE_VERIFICATION=PASS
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
