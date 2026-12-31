# 从零准备 OpenCore EFI

适用于 RedmiBook 14 II 锐龙版、TM1951 主板、Ryzen 7 4700U（8 核），目标系统为 macOS Sequoia 15。4500U 等规格的核心数和硬件配置需要另行适配。公开包采用预览发布，配置和文件校验已经通过，公开组合尚未实机冷启动或从零安装验证。

## 下载与复制

1. 从 [EFI 预览版](https://github.com/zjz308/redmibook-14-ii-amd-sequoia/releases/tag/efi-v1.1.1-preview) 的 **Assets** 下载 **RedmiBook14II-4700U-Sequoia-efi-v1.1.1-preview.zip**。RealtekBluetoothFirmware-1.0.3-Source.zip 是蓝牙补丁的上游源码附件。可用 shasum -a 256 对下载的 ZIP 计算 SHA-256，再与发布页校验清单里的同名文件一行比较。
2. 自行准备 Sequoia 15 安装介质，或使用已有的 Sequoia 系统。制作安装介质时请根据 Apple 的说明核对目标盘。 [Apple 可引导安装介质说明](https://support.apple.com/zh-cn/101578)
3. 找到目标 GPT 启动 U 盘的 **FAT32 EFI 分区**。把解压后的整个 EFI 目录复制到此分区根目录。最终路径应为 EFI/BOOT/BOOTX64.efi 与 EFI/OC/config.plist。先确认目标磁盘是外置 U 盘，保留其原 EFI 和一份可用引导。
4. 在固件启动菜单选择该 U 盘的 UEFI 启动项，再在 OpenCore 里选 Sequoia 安装卷或已安装的系统卷。
5. 如需使用 Apple 账户服务，请为本机生成独立的 SMBIOS 标识并保留 MacBookPro16,2 机型。公开配置里的本机识别字段已清除。

## 基础与增强

| 配置 | 内容与用法 |
| --- | --- |
| 基础 EFI | ZIP 内的 EFI 目录可直接复制。使用 OpenCore 内置选择器和基础显示；内置 Wi-Fi、蓝牙和核显加速由增强配置提供。 |
| 增强 EFI | 在联网的 Mac 上双击包内「生成增强EFI.command」。它从上游下载固定版本并核对 SHA-256，在桌面生成新 EFI。先生成，再编辑该副本自己的 SMBIOS 标识，最后复制到 EFI 分区。 |

在其他系统上可按 [上游下载清单](../OpenCore/standalone/UPSTREAM-ASSETS.json) 核对 ZIP 的 SHA-256，将清单所列 kext 放入 EFI/OC/Kexts，然后用发布包的 Extras/config-extra-hardware.plist 作为 EFI/OC/config.plist。此时再填写自己的 SMBIOS 标识。安装期间增强版若遇黑屏，可先试基础 EFI，或在增强版副本中暂时禁用 NootedRed。

两套配置采用相同的 OpenCore 1.0.8、AMD 8 核补丁和机型 ACPI，公开版使用上游键盘与电池驱动及原生 USB 映射。公开版的 Fn、电池和睡眠需要独立实机验证。[现用 EFI 的硬件实测表](硬件兼容.md)已记录维护者通过的休眠与唤醒，硬件结果按配置分别记录。基础和增强配置已通过 ocvalidate；启用项与驱动依赖已逐项检查。

公开版未启用动态 UMA。本机的动态 UMA 试验在登录时出现花屏，已回滚。见 [试验结果与适用范围](硬件兼容.md#动态-uma-试验)。

## 安装后

- 使用增强 EFI 时，登录桌面后可从「系统设置 → Wi-Fi」尝试连接原装 Realtek 网卡。
- 内置麦克风需要在系统里装独立驱动。用 [麦克风说明](麦克风.md) 中的 1.0.1 发布。EFI 已设置 SIP 位 0 的签名例外，macOS 仍可能要求批准与重启。
- 如出现启动或硬件问题，请保留原引导，并记录实际使用的基础版或增强版、CPU、macOS 版本和故障阶段。分享配置前请先去除序列号、MLB、ROM 和系统 UUID。
