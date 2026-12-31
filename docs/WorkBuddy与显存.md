# WorkBuddy 花屏、GPU 挂起与 512 MiB 显存

实测设备为 RedmiBook 14 II 锐龙版，Ryzen 7 4700U，Renoir 1002:1636，macOS Sequoia 15.8.5（24H350）。应用版本为 WorkBuddy 5.13.2。2026 年 12 月 30 日的实测使用 NootedRed 0.9.3 和基于 NootedRedUserPatch 0.3.3 的本机 Main10 色度修正版。

## WorkBuddy 兼容模式

1. 保存工作并按 ⌘Q 完全退出 WorkBuddy。
2. 在 Finder 中双击「WorkBuddy兼容模式.command」。也可以在仓库根目录运行下面的命令。脚本使用 `/Applications/WorkBuddy.app` 中已安装的应用。
3. 需要恢复应用默认行为时，按 ⌘Q 退出，再从应用图标重新打开。

```sh
/bin/zsh 'tools/workbuddy-gpu/WorkBuddy兼容模式.command'
```

如需确认运行中的主进程收到了全部五个参数，在命令后加 `--status`。兼容模式在单次启动关闭该应用的 GPU 加速、合成、光栅化以及硬件视频编解码。桌面和其他应用可继续使用图形与媒体加速。此模式可能提高 CPU 占用。可把独立脚本放在安装 U 盘的普通数据分区使用。

[兼容模式启动器](../tools/workbuddy-gpu/WorkBuddy兼容模式.command)

## 实测结果

| 检查项 | 观察 |
| --- | --- |
| 历史花屏与卡死 | WorkBuddy 的四次主进程卡死均与内核 GPU 挂起重叠，应用恢复记录在最近一次挂起后约 0.11–0.19 秒出现。另有约 176 秒的连续时段，内核记录了 20 次 GPU 挂起和重启尝试，其间没有新增显存分配失败日志。 |
| 512 MiB 显存 | 两轮各做 6 项 Metal 缓冲区分配和抽样回读，全部完成且数据正确。一轮申请 66,387,968 字节的私有缓冲区时，工作线程在约 1.8 毫秒内记录 76 条分配告警，随后回读的 524,288 字节全部正确。 |
| 视频屏保 | WorkBuddy 退出时，一次动态屏保播放期间记录 60,917 条分配告警，其中 26,617 条可通过线程标识直接关联到屏保的 HEVC 解码。兼容模式运行期间，另一次屏保播放出现同样的告警高峰，结束后回落。 |
| WorkBuddy 兼容模式 | 启动及后续两轮各观察约一分钟，共 42 次快照。应用收到全部五个参数，GPU 辅助进程就绪后显示 `swiftshader-webgl`。快照仍可见 GPU 设备连接，未发现 WorkBuddy 的 GPU 命令队列或绘图上下文。该次启动的短测期间 GPU 恢复计数为 0，未见新重启报告或应用挂起记录。 |

512 MiB 显存压力可能参与故障。现有日志无法认定它是 WorkBuddy 历史卡死的直接原因，也无法区分驱动告警中的回收、对齐、碎片和其他重试。屏保复查与缓冲区测试的告警数量指日志行数。兼容模式只覆盖短时间启动及观察，过往触发操作和长期运行有待验证。

针对屏保产生的告警，可在“系统设置 → 屏幕保护程序 → 其他”选择文字类屏保，然后以同样的闲置时长和应用负载复查。本次记录中的两次屏保均为视频版本。新版 xiaot-evo 补丁在双源混合时有条件地处理 dual-quad，本机 5 个 GL 和 Metal 规则符合预期。历史动态 UMA 试用曾在登录时花屏并回退。

[macOS 屏幕保护程序设置](https://support.apple.com/zh-cn/guide/mac-help/mchl4b68853d/15.0/mac/15.0) · [xiaot-evo 处理逻辑](https://github.com/xiaot-evo/NootedRed/blob/v0.9.3/NootedRed/DeviceProfile.hpp#L62-L76) · [Chromium SwiftShader 说明](https://chromium.googlesource.com/chromium/src/+/main/docs/gpu/swiftshader.md)

后续剪映测试覆盖 16 分钟三轨时间线、720p 代理与一段 4K 硬件导出。[剪映复杂时间线、4K 导出与显存实测](剪映4K与显存实测.md)

## 重跑 Metal 分配测试

使用 Xcode 命令行工具在仓库根目录编译并运行。探针针对 Metal 建议工作集为 512 MiB 的 Renoir。每次只提交一项共享或私有缓冲区测试，大小为 16 MiB、32 MiB 或 66,387,968 字节。每段抽查首尾，输出逐项 JSON。若检测到 GPU 已恢复、可用空间不足或读回失败，程序提前退出。

```sh
probe_dir=$(mktemp -d)
clang -Os -fobjc-arc -Wall -Wextra -Werror \
  -framework Foundation -framework Metal -framework IOKit \
  tools/workbuddy-gpu/vram-probe.m -o "$probe_dir/vram-probe"
"$probe_dir/vram-probe"
```

探针的 `tid` 是应用提交线程。对照内核日志时，还需核对测试时间窗口及工作线程。Metal 建议工作集与 IORegistry 的显存统计应分别记录。

[Metal 探针源码](../tools/workbuddy-gpu/vram-probe.m) · [Metal 建议工作集文档](https://developer.apple.com/documentation/metal/mtldevice/recommendedmaxworkingsetsize)
