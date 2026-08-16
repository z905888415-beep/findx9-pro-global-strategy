# Find X9 Pro Global Strategy R5

针对 MTK 三簇 Android 设备的 KernelSU/Magisk 模块。R5 的目标不是把 12GB 伪装成更大内存，而是把前台调度、场景策略、内存回收和厂商性能服务连接成一套可观测、可回滚的策略。

## 一眼看懂的对比

| 维度 | 当前系统/对照结论 | R5 的处理 | 结果/验证 |
|---|---|---|---|
| CPU 平台 | MTK 使用 FPSGO、MBrain、ORMS、URCC 等链路；高通配置需要经过平台转换 | 保留 MTK 原生服务，只在真实节点上做桥接 | 服务状态、节点值写入均记录 |
| policy 映射 | 配置逻辑编号与实机 policy 编号不一致 | `policy1 → policy0`、`policy2 → policy4`、`policy3 → policy7` | 实机枚举确认 |
| 场景策略 | 全局策略容易把桌面、相机、切换混成同一档 | 桌面、触控、滚动、启动、切换、相机、视频、游戏、返回桌面分别处理 | 状态机日志记录 |
| 触控与 CPU ramp | 触控后升频响应和渲染线程缺少统一入口 | 触控探测 → uclamp → sugov_ext 瞬时 ramp → FPSGO 场景提示 | `touch_scroll` 实机写入成功 |
| FPSGO / MBrain / ORMS | 厂商服务各自运行，外部参数不应粗暴覆盖 | 探测服务状态，只使用存在的 FPSGO raw/display 节点，并在场景切换后恢复 | 服务均为 running |
| 内存回收 | 固定修改 swappiness 不能反映 PSI、ZRAM 和 reclaim 压力 | 综合 MemAvailable、SwapFree、PSI、ZRAM、camera PSS、pgscan_direct；连续阈值后才进入保护 | `NORMAL` / `RECLAIM_STORM` 状态机 |
| GPU / DDR / UFS | 卡顿来源可能是 GPU、内存带宽或 I/O，不能只看 CPU | 分类为 `GPU_BOUND`、`IO_BOUND`、`CPU_BOUND`、`BALANCED` | 当前设备 GPU/DDR 节点为空，UFS 统计仍采集 |
| 温控 | 温控不是卡顿优化对象 | 保留 thermald、thermal_core 和硬件温控边界 | 实机均为 `running` |
| 回滚 | 修改 sysfs 后容易遗留状态 | 保存原值，候选结束自动恢复；失败路径也执行回滚 | A/B 基线与候选均退出 0 |

## 场景参数

| 场景 | top-app uclamp.min | foreground uclamp.min | 额外动作 |
|---|---:|---:|---|
| 桌面 | 5.00 | 0.00 | Balanced |
| 普通应用 | 6.00 | 0.00 | Balanced |
| 触控/滚动 | 8.00 | 2.00 | sugov_ext ramp、FPSGO hint |
| 应用启动 | 9.00 | 0.00 | 启动窗口加速 |
| 应用切换 | 8.00 | 0.00 | 切换窗口加速 |
| 相机 | 8.00 | 0.00 | camera=5.00、camera-daemon=2.00 |
| 视频 | 8.00 | 0.00 | FPSGO raw/display hint |
| 游戏 | 10.00 | 0.00 | 支持包名和 Android GAME 类别 |
| 返回/相机后 | 8.00 | 0.00 | 相机退出后 20 秒恢复窗口 |

## 安装与回滚

1. 在 KernelSU/SukiSU UI 安装 `FindX9ProGlobalStrategy-1.0.0-r5.zip`。
2. 重启后执行：

   ```sh
   su -c 'sh /data/adb/modules/FindX9ProOptimizer/scripts/optimizer.sh --apply global_strategy'
   ```

3. 回滚：

   ```sh
   su -c 'sh /data/adb/modules/FindX9ProOptimizer/scripts/rollback.sh'
   ```

## 目录

- `FindX9ProGlobalStrategy/`：模块源码
- `FindX9ProGlobalStrategy-1.0.0-r5.zip`：可安装包
- `FindX9ProGlobalStrategy.patch`：相对原始 Global 候选的差分
- `docs/COMPARISON.md`：详细对比表和边界
- `docs/VERIFICATION.md`：实机验证摘要

## 当前验证

- 实机节点：policy0、policy4、policy7。
- 资源分类：`BALANCED`。
- 内存状态：`NORMAL`。
- `thermald`、`thermal_core`：`running`。
- 设备验证：`GLOBAL_STRATEGY_DEVICE_VERIFICATION=PASS`。
- R5 SHA-256：`97F872E3600F43085F8626E591DE697CEC36B7F0B8B4CE34CB10E2A9598C3BF2`。
