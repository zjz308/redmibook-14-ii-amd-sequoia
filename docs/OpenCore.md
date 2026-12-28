# 准备 OpenCore EFI 副本

适用于已有可启动 OpenCore EFI 的用户。如从零制作启动 U 盘，请使用 [完整 EFI 预览版说明](新装EFI.md)。

1. 保留现用启动 U 盘和 EFI 备份。打开「准备麦克风EFI副本.command」，选择含 BOOT 与 OC 的 EFI 文件夹。桌面上会出现一个 RedmiBook-Mic-EFI.* 文件夹。
2. 工具更新副本里 NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82 → csr-active-config 为 01000000，并在同一 GUID 的 Delete 列表加上该键，使启动时可以清除旧值。其他 SIP 值需人工核对。
3. 用同版本的 OpenCore ocvalidate 检查生成的 config.plist。把核对过的 EFI 目录放到备用 U 盘的 FAT32 EFI 分区。按磁盘与分区标识辨认目标，并保留原启动 U 盘作为恢复手段。
4. 从备用 U 盘启动已安装的 macOS，运行「一键安装麦克风.command」。允许扩展，按提示重启，再运行一次。驱动会安装至 /Library/Extensions。
5. 恢复安全设置时可使用原 EFI。若要卸载内核扩展，请按 macOS 的扩展流程处理。 [Apple 开发者说明](https://developer.apple.com/documentation/apple-silicon/installing-a-custom-kernel-extension)

公开的 config.reference.plist 供查阅，单独使用无法从零启动。它通过 OpenCore 1.0.8 校验，并使用内置选择器。若现有 EFI 设置了 Vault，修改副本后请按原有方式重新生成并签名。
