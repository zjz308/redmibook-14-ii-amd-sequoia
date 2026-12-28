# 从零准备 RedmiBook 14 II 4700U 的 EFI

适用设备为 RedmiBook 14 II 锐龙版、TM1951 主板、Ryzen 7 4700U 8 核，系统面向 macOS Sequoia 15。4500U 等其他规格需要不同的核心数补丁，不能直接混用。

## 下载和复制

1. 下载 [EFI 预览版](https://github.com/zjz308/redmibook-14-ii-amd-sequoia/releases/tag/efi-v1.1.0-preview) 中的 EFI ZIP 并解压。独立引导目录是包内的 EFI，含 BOOT 与 OC。
2. 自备 macOS Sequoia 15 安装介质，或使用已经安装的系统。用 GPT 分区的启动 U 盘，找到其独立的 FAT32 EFI 分区。将整个 EFI 目录复制到该分区根目录。
3. 确认分区里有 EFI/BOOT/BOOTX64.efi 和 EFI/OC/config.plist。通过固件启动菜单选该 U 盘的 UEFI 项，再在 OpenCore 里选安装卷或已经安装的系统卷。当前使用的启动 U 盘可保留用于回退。

## 基础和增强两种用法

- **基础 EFI** 可直接复制到新的启动 U 盘，无需已有 EFI。它使用基本显示和 OpenCore 内置选择器，内置 Realtek Wi-Fi、蓝牙和 AMD 核显加速需使用增强配置。
- **增强 EFI** 在联网的 Mac 上解压发布包，双击「生成增强EFI.command」。工具从各项目的官方发布地址下载并校验固定版本的驱动，在桌面生成新的 EFI。然后复制生成的 EFI 目录。若使用其他系统，可参照发布包 Extras/UPSTREAM-ASSETS.json，从对应上游 ZIP 提取所列的 kext 到 EFI/OC/Kexts，再使用 Extras/config-extra-hardware.plist 作为 EFI/OC/config.plist。
- 基础和增强两套都有引导器、AMD 8 核补丁和机器专用 ACPI。公开版使用上游键盘和电池驱动及原生 USB 映射。Fn 行为、电池和睡眠在这一公开组合下尚未重新做实机验证。
- 安装期间增强版如遇黑屏，可回到基础 EFI，或在增强版副本的 Kernel → Add 中暂时停用 NootedRed 后重试。

## 机器标识和麦克风

公开版已去除私人 EFI 里的序列号、MLB、ROM、UUID 和蓝牙控制器标识。使用 Apple 账户服务前请生成自己的 SMBIOS 标识，保留机型 MacBookPro16,2。

EFI 提供 SIP 位 0 的内核扩展签名例外。登录 Sequoia 后，运行 [1.0.1 麦克风发布包](https://github.com/zjz308/redmibook-14-ii-amd-sequoia/releases/tag/v1.0.1) 的一键安装工具。按 macOS 提示批准扩展和重启，随后再次运行安装器选择默认输入。新版隔直驱动与 macOS 安装器都无需复制到 EFI。

## 验证范围

基础和增强配置都通过 OpenCore 1.0.8 ocvalidate，启用文件与驱动依赖均已核对。增强工具已用校验通过的上游文件实际生成 EFI。公开组合尚未实机冷启动和重装验证，请作为预览版使用。
