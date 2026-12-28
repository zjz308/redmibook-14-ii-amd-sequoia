# RedmiBook 14 II 锐龙版 · Sequoia 内置麦克风

为 **RedmiBook 14 II 锐龙版、Ryzen 7 4700U、AMD ACP** 提供 macOS Sequoia 15 的内置数字麦克风修复。发布包包含 1.0.1 隔直驱动、安装器、麦克风自检，以及为现有 OpenCore 制作 EFI 副本的工具。

已在本机 macOS 15.8.5（24H350）上验证驱动加载、测试音和人声。默认输入为 AMD Digital Microphone (Continuity Generic)。20 Hz 高通将实测直流偏置从约 0.15 FS 降到 0.0005 FS 以下。其他机型和 macOS 大版本尚未验证。

## 从零准备启动 EFI

[下载完整 EFI 基础预览版](https://github.com/zjz308/redmibook-14-ii-amd-sequoia/releases/tag/efi-v1.1.0-preview)。同型号 Ryzen 7 4700U 用户可将 ZIP 中的 EFI 目录放到新启动 U 盘的 FAT32 EFI 分区。需要核显加速、内置 Wi-Fi 或蓝牙时，先运行包内的增强工具。详见 [从零准备 EFI](docs/新装EFI.md)。

## 已有 OpenCore 时安装麦克风

1. [下载 RedmiBook14II-Sequoia-Mic-v1.0.1.zip](https://github.com/zjz308/redmibook-14-ii-amd-sequoia/releases/download/v1.0.1/RedmiBook14II-Sequoia-Mic-v1.0.1.zip)，解压到本地并保留完整目录。
2. 已能从 OpenCore 启动 macOS 且现用 EFI 的 csr-active-config 为 01000000 时，直接双击 **一键安装麦克风.command**。
3. 尚未启用该项设置时，双击 **准备麦克风EFI副本.command**，选择能正常启动这台电脑的 EFI 文件夹。工具会在桌面生成副本。按 [OpenCore 副本说明](docs/OpenCore.md) 核对后，将副本用在备用启动 U 盘上，再从该 U 盘进入 macOS，运行安装器。
4. 按 macOS 的提示批准 AMD 麦克风扩展并重启。登录后再运行一次安装器，它会在驱动生效时选择 AMD 麦克风。
5. 打开 **麦克风自检.app**，授权后说几句话，确认电平变化。自检只计算本机电平，不保存录音。

安装器使用 macOS 自带命令，支持无网安装。它核对本机 AMD 音频控制器、SIP 状态、文件签名和校验值，并保留其他版本的驱动。发布版使用临时签名。SIP 位 0 是未受信任内核扩展的系统级签名例外，需要通过 macOS 批准扩展。 [Apple 扩展说明](https://support.apple.com/zh-cn/120363)

## 文件范围

- [OpenCore 参考配置](OpenCore/config.reference.plist) 已清除序列号、MLB、ROM、系统 UUID 和本机蓝牙控制器数据。准备工具会从你的可启动 EFI 制作副本，并保留你的本机标识。
- 本仓库提供可直接复制的基础 EFI 预览版和独立的麦克风安装包。增强组件从其上游下载。macOS 安装介质和私人 EFI 备份留在本地。
- [麦克风源码](source/AMDMicrophone) 基于 [AMDMicrophone Continuity v1.0.0](https://github.com/hrx114514x/AMDMicrophone-Continuity/releases/tag/continuity-v1.0.0)，沿用其 MIT 许可证。1.0.1 是本项目的隔直构建。

此软件为非官方项目，系统升级、休眠唤醒和其他硬件组合需要单独验证。

## English quick start

Download the ZIP from **Releases**. It contains the built microphone driver and utilities for the RedmiBook 14 II AMD with Ryzen 7 4700U and macOS Sequoia 15. See the separate standalone EFI preview release or start from an existing compatible OpenCore EFI. Use the EFI copy utility if SIP bit 0 is not enabled, then run the installer, approve the extension in macOS, reboot, and run the installer again to select the microphone.
