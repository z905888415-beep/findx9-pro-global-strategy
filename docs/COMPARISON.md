# 当前系统 vs R6：详细对比

## 结论

当前卡顿不应只归因于 12GB RAM。现有系统的关键问题更接近：MTK 三簇实际节点、场景切换、FPSGO 链路和内存回收之间缺少一层统一策略。R6 采用“观测 → 分类 → 场景动作 → 自动恢复”的方式，并增加全量 APP 留存扫描；不复制高通专用配置，也不关闭硬件温控。

## 1. 平台与节点

| 项目 | 现状 | R5 |
|---|---|---|
| CPU policy | 配置逻辑 policy 编号和运行时编号存在偏差 | 运行时发现 policy0/4/7 |
| 逻辑映射 | `policy1/2/3` 需要通过运行时路径解析 | `policy1→policy0`、`policy2→policy4`、`policy3→policy7` |
| sugov_ext | 节点存在性和值可能随内核变化 | 先探测、只写可写节点、保存并恢复原值 |
| CPU 频率上下限 | 直接固定 min/max 容易制造发热和功耗 | R6 保持 vendor 频率边界，只调整前台 uclamp 和瞬时 ramp |
| 线程落核 | 跑错核与频率不足需要区分 | 只读记录关键进程/线程 cpuset、`Cpus_allowed_list`、policy 驻留；不改全局 cpuset |

## 2. 场景状态机

| 输入 | 状态 | 主要动作 |
|---|---|---|
| Launcher/SystemUI | desktop/return | 低强度前台策略 |
| 新前台包 | launch | 短时提高 top-app ramp |
| 前台包发生变化 | switch | 切换窗口加速 |
| getevent 触控 | touch_scroll | 提高 top-app、foreground 和 ramp |
| 相机包 | camera | 相机专用组和 FPSGO hint |
| 视频包 | video | FPSGO raw/display hint |
| 游戏包或 GAME 类别 | game | 游戏前台档位 |
| 相机退出 | post_camera | 20 秒恢复窗口，随后回到 Balanced |

## 3. 内存判定

R5 每次采样组合以下信号：

```text
MemAvailable
SwapFree
PSI memory some/full
ZRAM used percentage
camera PSS
pgscan_direct
oom_kill
```

连续达到阈值才进入 `RECLAIM_STORM`，保护期间临时使用 `RECLAIM_SWAPPINESS=40`；连续恢复采样后回到 `BASE_SWAPPINESS=60`。首次采样的 pgscan 增量按 0 处理，避免把累计计数误判成瞬时 reclaim storm。

## 4. GPU、DDR、UFS 分流

```text
GPU busy 高       → GPU_BOUND
PSI IO 高         → IO_BOUND
PSI CPU 高        → CPU_BOUND
其他              → BALANCED
```

GPU/DDR 只读取已知节点；R6 实机已确认并读取：

```text
/sys/kernel/thermal/gpu_info
/sys/kernel/thermal/gpu_freq
/sys/kernel/thermal/dram_data_rate
/sys/devices/platform/soc/1c100000.dvfsrc/.../dvfsrc_dump
/sys/devices/platform/soc/16810000.ufshci/monitor/*
/sys/block/sdc/stat
```

这些值目前用于证据和分类边界，不写 GPU/DDR/UFS 频率或限制。

## 5. 全量 APP 内存扫描

`app_sweep.sh` 首先用 `MAIN/LAUNCHER` inventory，随后对每个未 disabled 的包执行：

```text
pre → launch → active hold → return to launcher → force-stop
```

每个包记录 PSS、MemAvailable、SwapFree、PSI memory、ZRAM 使用率、pgscan、pswpout、OOM kill 计数和焦点校验。报告把真实回收/内存阈值标为 `RECLAIM_PRESSURE`，把没有低 MemAvailable 或 reclaim 证据的瞬时 PSI 标为 `PSI_SPIKE`，并单独标出 `FOCUS_FAIL`；扫描本身不改调度策略。

实机 inventory 已确认 117 个 launcher activities、115 个 package、3 个 disabled package；3 包 smoke 扫描中最高 PSS 约 759 MB，未触发内存压力阈值。

完整扫测结果（未修改调度节点）：115 个包中，50 个为 PASS，44 个为仅 PSI 瞬时峰值，17 个出现 reclaim 证据，4 个为焦点校验失败。最低 MemAvailable 约 2.96GB，最高单 APP PSS 约 1.98GB；因此单 APP 扫描没有把物理内存耗尽。

`--chain` 模式不在每个包后 force-stop，而是连续切换并记录仍存活的后台包数量、留存 PSS 和首次触发阈值的位置；这样可以把“单个 APP 占用”和“多 APP 留存极限”分开。

完整留存链在第 9 个 APP 首次触发 reclaim/PSI 边界；第 9 行仍有 8 个前序 APP 存活、约 1.09GB 留存 PSS、约 4.28GB MemAvailable、约 9.71% ZRAM 使用率，OOM 计数仍为 3。这个边界更接近回收/厂商策略仲裁，而不是 12GB 物理容量上限。

## 6. A/B 与回滚

```text
baseline:  desktop 30s → camera 30s → after-camera 10s → app A 20s → app B 20s
candidate: 同一序列 + global_strategy
rollback:  恢复所有保存节点
restore:   恢复原有 global 运行态
```

R6 完整执行结果：

| 项目 | 结果 |
|---|---:|
| baseline exit status | 0 |
| candidate exit status | 0 |
| candidate rollback exit status | 0 |
| explicit staged rollback exit status | 0 |
| thermal services | running |

顺序 A/B 的候选段最低 MemAvailable 约 3.13GB，对照段约 3.39GB；候选段 OOM 计数从 3 增到 4。这个 A/B 没有在两段之间重启，属于执行与回滚验证，不作为“候选性能已改善”的独立证据；候选策略保持手动激活，后续应在重启隔离条件下复测。

## 6. 边界

- R6 不修改 ROM、vendor 原始表、LMKD/minfree、ZRAM 大小、GPU 频率、DDR 限制或 UFS 限制。
- R6 是可观测的全局策略桥，不宣称一次 A/B 就证明所有应用的 FPS 一定提高。
- 若某个测试包处于 disabled 状态，R6 会自动选择可启动备用包并在 metadata 记录；焦点校验失败的阶段退出 3，不计入有效前台结论。
