#!/bin/zsh -f
emulate -R zsh
setopt PIPE_FAIL
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
kit_path="${0:A:h}"
cleanup_stage=''
trap 'if [[ -n "$cleanup_stage" ]]; then /bin/rm -rf -- "$cleanup_stage"; fi' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP
digest() { /usr/bin/openssl dgst -sha256 < "$1"; }
main() {
    local kit="$kit_path" output_dir="${1:-$HOME/Desktop}" cache="${2:-}"
    local stage scratch expanded
    if (( $# > 2 )) || [[ ! -d "$output_dir" ]]; then
        print -u2 -- '用法：双击，或传入已存在的输出目录和可选 ZIP 缓存目录。'
        return 2
    fi
    [[ -f "$kit/EFI/OC/config.plist" && -f "$kit/Extras/config-extra-hardware.plist" ]] || return 3
    if [[ "$(digest "$kit/EFI/OC/config.plist")" != e3a1c84d4e1adf57dda70634c38345e78b843f536d332a82a73c8f314728489f || "$(digest "$kit/Extras/config-extra-hardware.plist")" != 83a2dcee79e231d1a8914c2d7f6ae0c3df667f0d6bc6f0c17f8907306caade95 ]]; then
        print -u2 -- '配置有改动。请用原版发布包生成增强 EFI，再在生成的副本中填写自己的 SMBIOS 标识。'
        return 4
    fi
    stage=$(/usr/bin/mktemp -d "$output_dir/RedmiBook-Expanded-EFI.XXXXXXXX") || return 1
    cleanup_stage="$stage"
    expanded="$stage/EFI"
    scratch="$stage/.downloads"
    /bin/mkdir "$scratch" || return 1
    /usr/bin/ditto --norsrc --noextattr --noqtn "$kit/EFI" "$expanded" || return 1

    install_component() {
        local archive_name="$1" url="$2" expected="$3" archive unpack kext
        local -a matches
        shift 3
        archive="$scratch/$archive_name.zip"
        unpack="$scratch/$archive_name"
        if [[ -n "$cache" && -f "$cache/$archive_name.zip" ]]; then
            /bin/cp -- "$cache/$archive_name.zip" "$archive" || return 1
        else
            print -r -- "从上游获取 $archive_name"
            /usr/bin/curl --fail --silent --show-error --location \
                --proto '=https' --proto-redir '=https' --connect-timeout 15 \
                --retry 2 --max-time 240 "$url" -o "$archive" || return 1
        fi
        if [[ "$(digest "$archive")" != "$expected" ]]; then
            print -ru2 -- "$archive_name 校验不一致，停止生成 EFI。"
            return 5
        fi
        /bin/mkdir "$unpack" || return 1
        /usr/bin/ditto -x -k "$archive" "$unpack" || return 1
        for kext in "$@"; do
            matches=("$unpack"/**/"$kext"(N/))
            if (( $#matches != 1 )); then
                print -ru2 -- "$archive_name 未提供对应的 $kext。"
                return 6
            fi
            /usr/bin/ditto --norsrc --noextattr --noqtn "$matches[1]" "$expanded/OC/Kexts/$kext" || return 1
        done
    }
    install_component NootedRed 'https://github.com/ChefKissInc/NootedRed/releases/download/v0.8.10/NootedRed-0.8.10-RELEASE.zip' 28767001f2bbe12d648313e0e3b0c5adb1ac2c2d1f844e4212ee2f88d486da66 NootedRed.kext || return 1
    install_component ECEnabler 'https://github.com/averycblack/ECEnabler/releases/download/1.0.6/ECEnabler-1.0.6-RELEASE.zip' e21149519856308c6c4c06e0917aef9e3423ff3e23b6ea77989099f4f2cf0f0a ECEnabler.kext || return 1
    install_component AMFIPass 'https://raw.githubusercontent.com/dortania/OpenCore-Legacy-Patcher/76516394fddb7ce4526ccbcc5b806795c30e9a89/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip' 07b266145906db41f4b13a7938fbb173ea28888cc1fa65f84417f8820adc961e AMFIPass.kext || return 1
    install_component AirportRTW 'https://github.com/souissiak1-maker/AirportRTW/releases/download/V2.3.3/AirportRTW-Sequoia-Release.zip' c34945ff6558bfa226be5398a4e97b8677e4280a9351b65fbcebc355f1521099 AirportRTW.kext || return 1
    install_component RealtekBluetooth 'https://github.com/Nguyen12345tt/RealtekBluetoothFirmware/releases/download/1.0.2/RealtekBluetoothFirmware-1.0.2-RELEASE.zip' c738f1772eacf5c8bd0053f6065fdeab939c14820944e591063e95d017c870b3 RealtekBluetoothFirmware.kext || return 1
    install_component RealtekBTPatcher 'https://github.com/Nguyen12345tt/RealtekBluetoothFirmware/releases/download/1.0.3/RealtekBluetoothFirmware-1.0.3-RELEASE.zip' 8116fffbd0fed08977e4d804da1f3c8f15de2aca5747032ae637a7752a991573 RealtekBTPatcher.kext || return 1
    install_component BlueToolFixup 'https://github.com/acidanthera/BrcmPatchRAM/releases/download/2.7.2/BrcmPatchRAM-2.7.2-RELEASE.zip' e1c1c55347526d031a8ae2fdd1f52efa3019161e497fb38e1cfa809752f8af21 BlueToolFixup.kext || return 1
    /bin/cp -- "$kit/Extras/config-extra-hardware.plist" "$expanded/OC/config.plist" || return 1
    /usr/bin/plutil -lint "$expanded/OC/config.plist" || return 1
    /bin/rm -rf -- "$scratch" || return 1
    cleanup_stage=''
    print -r -- "增强版 EFI 副本 $expanded"
    print -r -- '核对后把 EFI 目录放入目标启动 U 盘的 EFI 分区。'
    if (( $# == 0 )); then /usr/bin/open "$stage"; fi
}
if main "$@"; then
    exit 0
fi
if [[ -n "$cleanup_stage" ]]; then
    /bin/rm -rf -- "$cleanup_stage"
    cleanup_stage=''
fi
exit 1
