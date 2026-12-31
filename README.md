# RedmiBook 14 II 锐龙版 4700U · OpenCore EFI

面向 **RedmiBook 14 II 锐龙版、TM1951 主板、Ryzen 7 4700U（8 核）** 的 macOS Sequoia 15 启动 EFI。仓库另外提供内置麦克风驱动、蓝牙唤醒恢复登录项和自检工具。4500U 等其他配置需要单独适配。
<img width="1920" height="1080" alt="d2689b28ac9bff190d3225dacf8e9634" src="https://github.com/user-attachments/assets/9b3a1df6-dce7-447c-93d8-bd7dd097a527" />



## 下载

| 你要做什么 | 下载 | 使用说明 |
| --- | --- | --- |
| 从零制作启动 U 盘 | [OpenCore EFI 预览版](https://github.com/zjz308/redmibook-14-ii-amd-sequoia/releases/tag/efi-v1.1.1-preview) | [新装 EFI](docs/新装EFI.md) |
| 在已能启动的 Sequoia 上修复内置麦克风 | [麦克风修复 1.0.1](https://github.com/zjz308/redmibook-14-ii-amd-sequoia/releases/tag/v1.0.1) | [安装、批准与验证](docs/麦克风.md) |
| 蓝牙在合盖唤醒后搜不到或连不上设备 | [蓝牙唤醒恢复 1.0.0](https://github.com/zjz308/redmibook-14-ii-amd-sequoia/releases/tag/bluetooth-wake-v1.0.0) | [一键安装与停用](docs/蓝牙唤醒恢复.md) |

请下载发布页 **Assets** 中对应的 ZIP。GitHub 的 **Source code** 压缩包用于查阅源码。发布页显示的 **Latest** 是麦克风修复；独立 EFI 仍标为 **Pre-release**。

蓝牙唤醒恢复作为当前用户的 **macOS 登录项** 运行，双击脚本即可安装和停用，无需修改 EFI。

蓝牙鼠标能搜到但连接超时，可参阅 [Realtek 蓝牙鼠标修复](docs/蓝牙鼠标配对.md)。

## OpenCore EFI

- **基础 EFI** 已包含启动文件、配置和启用的基础驱动。把下载包内的整个 EFI 文件夹放到启动 U 盘的 FAT32 EFI 分区根目录即可开始验证，无需已有 EFI。
- **增强 EFI** 使用包内的「生成增强EFI.command」，在联网的 Mac 上下载并校验核显、内置 Wi-Fi 和蓝牙组件，再生成 EFI 副本。[手工组装方式](docs/新装EFI.md)也适用于其他系统。
- 公开配置已清除设备序列号、MLB、ROM、系统 UUID 和本机蓝牙控制器数据。本项目提供引导与修复组件；macOS 安装介质由使用者自行准备。

## 硬件兼容与验证

| 项目 | 已验证 |
| --- | --- |
| 公开基础与增强 EFI | OpenCore 1.0.8 配置校验、启用文件与驱动依赖检查。增强生成工具已用校验过的上游 ZIP 实际生成 EFI。**公开包尚未实机冷启动或从零安装验证。** |
| 麦克风修复 1.0.1 | 在本机 macOS 15.8.5（24H350）重新批准驱动并重启后，验证了默认 AMD 输入、20 Hz 隔直和人声收音。说话电平比安静基准高约 20 dB，无削波。 |
| 本机现用 EFI | 休眠与唤醒有本机实测记录。显卡从动态 UMA 试验回滚后，已重启验证 NootedRed 0.8.10 与原图形补丁生效。见 [硬件兼容与实测](docs/硬件兼容.md)。 |

使用公开版时请保留原启动 U 盘作为回退。公开版的休眠唤醒、其他 macOS 大版本和硬件组合仍需分别验证。

## 参考与源码

- [OpenCore 参考配置及已有 EFI 的修改方法](docs/OpenCore.md)
- [EFI 组件来源与许可证](OpenCore/standalone/SOURCES.md)
- [麦克风驱动源码与构建说明](source/AMDMicrophone/BUILD.md)
- [WorkBuddy 兼容模式与 512 MiB 显存实测](docs/WorkBuddy与显存.md)
- [剪映复杂时间线、4K 导出与显存实测](docs/剪映4K与显存实测.md)
- [在「关于本机」显示真实机型](docs/关于本机.md)

## English

OpenCore EFI preview for the RedmiBook 14 II AMD, TM1951 and Ryzen 7 4700U, targeting macOS Sequoia 15. Download the EFI ZIP from the EFI prerelease and copy its EFI directory to the FAT32 EFI system partition. The base and expanded configurations passed static checks; a real-hardware cold boot of the public package remains unverified. The separate microphone release was tested on the original system. The Bluetooth wake recovery download installs a per-user macOS login agent with one-click removal. It can recover the tested Realtek Bluetooth controller after wake without changing EFI.
