# Find X9 Pro Global Strategy R6

针对 MTK 三簇 Android 设备的 KernelSU/Magisk 模块。R6 的目标不是把 12GB 伪装成更大内存，而是把前台调度、场景策略、内存回收和厂商性能服务连接成一套可观测、可回滚的策略。

## 一眼看懂的对比

| 维度 | 当前系统/对照结论 | R6 的处理 | 结果/验证 |
|---|---|---|---|
| CPU 平台 | MTK 使用 FPSGO、MBrain、ORMS、URCC 等链路；高通配置需要经过平台转换 | 保留 MTK 原生服务，只在真实节点上做桥接 | 服务状态、节点值写入均记录 |
| policy 映射 | 配置逻辑编号与实机 policy 编号不一致 | `policy1 → policy0`、`policy2 → policy4`、`policy3 → policy7` | 实机枚举确认 |
| 场景策略 | 全局策略容易把桌面、相机、切换混成同一档 | 桌面、触控、滚动、启动、切换、相机、视频、游戏、返回桌面分别处理 | 状态机日志记录 |
| 触控与 CPU ramp | 触控后升频响应和渲染线程缺少统一入口 | 触控探测 → uclamp → sugov_ext 瞬时 ramp → FPSGO 场景提示 | `touch_scroll` 实机写入成功 |
| FPSGO / MBrain / ORMS | 厂商服务各自运行，外部参数不应粗暴覆盖 | 探测服务状态，只使用存在的 FPSGO raw/display 节点，并在场景切换后恢复 | 服务均为 running |
| 内存回收 | 固定修改 swappiness 不能反映 PSI、ZRAM 和 reclaim 压力 | 综合 MemAvailable、SwapFree、PSI、ZRAM、camera PSS、pgscan_direct；连续阈值后才进入保护 | `NORMAL` / `RECLAIM_STORM` 状态机 |
| GPU / DDR / UFS | 卡顿来源可能是 GPU、内存带宽或 I/O，不能只看 CPU | 分类为 `GPU_BOUND`、`IO_BOUND`、`CPU_BOUND`、`BALANCED`；读取 MTK thermal GPU、DDR、DVFSRC、UFS monitor 和 sdc | 实机读到 `gpu_info`、`dram_data_rate`、`CURR_*_OPP`、UFS counters、`sdc` ticks |
| 应用切换测试 | 测试包可能 disabled 或启动后焦点仍停在相机 | 解析可启动 activity，启动后验证 focused package；失败阶段退出 3 | R6 smoke 5/5 阶段聚焦 PASS |
| 全量应用内存 | 单一相机链路不能定位所有 APP 的 PSS/回收边界 | `app_sweep.sh` 扫描全部 launchable package，记录 active/return/force-stop 四个点并排名；`--chain` 测试不 force-stop 的留存链 | 实机 inventory：117 activities、115 packages、3 disabled |
| 线程落核 | 只看 policy 频率无法确认 UI/相机是否跑错核 | stack probe 只读记录 RenderThread、SurfaceFlinger、camera/HAL、Binder 进程的 cpuset 与 allowed list | 进入每个场景快照，不改全局 cpuset |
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

1. 在 KernelSU/SukiSU UI 安装 `FindX9ProGlobalStrategy-1.1.0-r6-final4.zip`。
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
- `FindX9ProGlobalStrategy-1.1.0-r6-final4.zip`：可安装包
- `FindX9ProGlobalStrategy-r6.patch`：相对 R5 候选的差分
- `scripts/app_sweep.sh`：全量 APP 内存留存/回收扫描器
- `docs/COMPARISON.md`：详细对比表和边界
- `docs/VERIFICATION.md`：实机验证摘要

## 当前验证

- 实机节点：policy0、policy4、policy7。
- 资源分类：`BALANCED`。
- 内存状态：`NORMAL`。
- `thermald`、`thermal_core`：`running`。
- 设备验证：R6 shell syntax PASS；短时桌面→相机→抖音→微信切换 5/5 聚焦 PASS。
- GPU/DDR：`gpu_info=29308,1716000,260000`、`dram_data_rate=1536`、`CURR_DRAM_OPP=8`（只读观测）。
- 全量应用扫测：115 个可启动包；50 PASS、44 PSI-only、17 reclaim、4 focus fail；最低 MemAvailable 约 2.96GB，最高单 APP PSS 约 1.98GB。
- 留存链：连续切换到第 9 个 APP 时首次出现 reclaim/PSI 边界，前 8 个仍存活且约 4.28GB MemAvailable，OOM 计数未增加。
- A/B：基线、候选、自动回滚均为 0；顺序运行候选段出现一次 OOM 计数增量，因此 R6 包已验证但候选策略暂不自动激活。
- R6 package SHA-256：`0BC76BEC87287BD2D4CD70C088DD6D2D7000E9B8692D0886019B117984FF9428`。
