#!/bin/zsh -f
# Create a patched copy of an existing working OpenCore EFI on the user's desktop.
emulate -R zsh
setopt ERR_EXIT PIPE_FAIL
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

main() {
    local source_dir output_dir stage cfg guid add_path
    guid=7C436110-AB2A-4BBB-A880-FE41995C9F82
    add_path="NVRAM.Add.$guid"

    if (( $# == 2 )); then
        source_dir="$1"
        output_dir="$2"
    elif (( $# == 0 )); then
        source_dir=$(/usr/bin/osascript -e 'POSIX path of (choose folder with prompt "选择可正常启动这台 RedmiBook 的 EFI 文件夹（包含 BOOT 和 OC）。工具只在桌面创建副本。")') || return 1
        output_dir="$HOME/Desktop"
    else
        print -u2 -- '用法：双击，或传入 EFI 目录和输出父目录。'
        return 2
    fi
    source_dir="${source_dir:A}"
    output_dir="${output_dir:A}"
    if [[ ! -f "$source_dir/BOOT/BOOTx64.efi" || ! -f "$source_dir/OC/OpenCore.efi" ||
          ! -f "$source_dir/OC/config.plist" || -L "$source_dir/OC/config.plist" || ! -d "$output_dir" ]]; then
        print -u2 -- '请选择包含 BOOT 和 OC 的 OpenCore EFI 文件夹，并确认输出目录存在。'
        return 2
    fi
    if [[ "$output_dir" == "$source_dir" || "$output_dir" == "$source_dir"/* ]]; then
        print -u2 -- '输出目录须在源 EFI 文件夹之外。'
        return 2
    fi
    if [[ -n "$(/usr/bin/find "$source_dir" -type l -print -quit)" ]]; then
        print -u2 -- '源 EFI 包含符号链接。请使用完整的 FAT32 EFI 内容副本。'
        return 2
    fi
    /usr/bin/plutil -lint "$source_dir/OC/config.plist"
    stage=$(/usr/bin/mktemp -d "$output_dir/RedmiBook-Mic-EFI.XXXXXXXX")
    /usr/bin/ditto --norsrc --noextattr --noqtn "$source_dir" "$stage/EFI"
    cfg="$stage/EFI/OC/config.plist"
    /usr/bin/osascript -l JavaScript - "$cfg" "$guid" <<'JXA'
ObjC.import("Foundation");
function run(args) {
    const path = args[0], guid = args[1];
    const key = "csr-active-config";
    const root = $.NSMutableDictionary.dictionaryWithContentsOfFile(path);
    function dict(parent, name) {
        const old = parent.objectForKey(name);
        if (!old.isNil() && !old.isKindOfClass($.NSDictionary)) {
            throw Error("Expected a dictionary: " + name);
        }
        const updated = old.isNil() ? $.NSMutableDictionary.alloc.init : old.mutableCopy;
        parent.setObjectForKey(updated, name);
        return updated;
    }
    if (root.isNil()) throw Error("Cannot read the OpenCore configuration");
    for (const name of ["ACPI", "Booter", "DeviceProperties", "Kernel", "Misc", "NVRAM", "PlatformInfo", "UEFI"]) {
        const entry = root.objectForKey(name);
        if (entry.isNil() || !entry.isKindOfClass($.NSDictionary)) throw Error("Missing OpenCore section: " + name);
    }
    const nvram = dict(root, "NVRAM");
    const add = dict(dict(nvram, "Add"), guid);
    const active = add.objectForKey(key);
    if (!active.isNil()) {
        if (!active.isKindOfClass($.NSData)) throw Error("csr-active-config must be data");
        const flags = ObjC.unwrap(active.base64EncodedStringWithOptions(0));
        if (flags !== "AAAAAA==" && flags !== "AQAAAA==") {
            throw Error("An existing custom SIP configuration needs manual review");
        }
    }
    const allowed = $.NSData.alloc.initWithBase64EncodedStringOptions("AQAAAA==",0);
    add.setObjectForKey(allowed, key);
    const remove = dict(nvram, "Delete");
    const previous = remove.objectForKey(guid);
    if (!previous.isNil() && !previous.isKindOfClass($.NSArray)) {
        throw Error("Expected an NVRAM Delete array");
    }
    const entries = previous.isNil() ? $.NSMutableArray.alloc.init : previous.mutableCopy;
    if (!entries.containsObject(key)) entries.addObject(key);
    remove.setObjectForKey(entries, guid);
    if (!root.writeToFileAtomically(path, true)) throw Error("Cannot write the EFI copy");
}
JXA
    /usr/bin/plutil -lint "$cfg"
    [[ "$(/usr/bin/plutil -extract "$add_path.csr-active-config" raw -expect data "$cfg")" == AQAAAA== ]]
    print -r -- "生成位置 $stage"
    print -- 'EFI 副本已完成。请先备份原引导，核对副本后放到备用启动 U 盘的 EFI 分区。'
    print -- '从备用 U 盘进入 macOS 后，再双击一键安装麦克风工具。'
    if (( $# == 0 )); then /usr/bin/open "$stage"; fi
}

if (( $# == 0 )); then
    trap 'print -- ""; print -- "按回车键关闭。"; read -r _ || true' EXIT
fi
main "$@"
