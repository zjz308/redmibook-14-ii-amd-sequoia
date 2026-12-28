# 为麦克风准备已有 OpenCore EFI 的副本

本页适用于已经有一套可启动 EFI、希望保留现有硬件配置的用户。从零制作启动 U 盘时，请使用 [独立 EFI 预览版说明](新装EFI.md)。

1. 保留原有启动 U 盘及 EFI 备份。从 [麦克风发布包](https://github.com/zjz308/redmibook-14-ii-amd-sequoia/releases/tag/v1.0.1) 打开「准备麦克风EFI副本.command」，选择含 BOOT 与 OC 的 EFI 文件夹。桌面上会生成 RedmiBook-Mic-EFI.*，其中的 EFI 为副本。
2. 工具将副本中 Apple NVRAM GUID 下的 csr-active-config 设为 01000000，并在同一 GUID 的 Delete 列表里加入该键，使启动时清除旧值。它只处理空值、00000000 或 01000000；发现其他位设置会停止，所以自定义 SIP 配置需要自行核对。
3. 用与 OpenCore 版本一致的 ocvalidate 核对副本。若现有 EFI 使用 Vault，请依据原方式重新生成校验或签名。核对后把副本复制到备用启动 U 盘的 FAT32 EFI 分区根目录。
4. 从备用 U 盘进入已安装的系统，按 [麦克风安装指南](麦克风.md) 完成安装与批准。
5. 若需恢复原引导设置，从原 EFI 启动即可。系统目录中的内核扩展仍需单独管理。 [Apple 开发者说明](https://developer.apple.com/documentation/apple-silicon/installing-a-custom-kernel-extension)

[config.reference.plist](../OpenCore/config.reference.plist) 是去标识后的对照文件，已经过 OpenCore 1.0.8 校验并使用内置选择器。可通过 EFI 发布 ZIP 获取包含引导器、ACPI 和驱动的完整目录。
