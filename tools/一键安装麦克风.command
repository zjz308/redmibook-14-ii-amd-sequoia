#!/bin/zsh -f
# 本机 RedmiBook 14 II 锐龙版的 macOS 15 驱动安装程序。
emulate -R zsh
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
name=AMDMicrophoneContinuity.kext
target=/Library/Extensions/$name
kit="${0:A:h}"
package="$kit/驱动/$name"
input_selector="$kit/.support/device"
readonly name target kit package input_selector

error() { print -ru2 -- "$*"; return 1; }
digest() { /usr/bin/openssl dgst -sha256 < "$1"; }

verify_bundle() {
    local bundle="$1" protected="${2:-no}" node sum mode
    local -a files hashes contents
    files=(Info.plist MacOS/AMDMicrophone _CodeSignature/CodeResources)
    hashes=(0d9f2e66c4b7c9603a1aeee08b3eac4052918db82de5c4c9ac51931b1e9fa8ab
            44538ecff9348a237f9b8d3914ccf790478cb34cef40854bc6f0d4443b146846
            6686de10a28a2fe11b36cbb86dcbacc827cfc4ea116b4dabf1845e5aee629e9b)
    for node in "$bundle" "$bundle/Contents" "$bundle/Contents/MacOS" "$bundle/Contents/_CodeSignature"; do
        [[ -d "$node" && ! -L "$node" ]] || return 1
    done
    contents=("$bundle"/**/*(DN))
    (( $#contents == 6 )) || return 1
    local index
    for ((index=1; index<=3; index++)); do
        node="$bundle/Contents/$files[index]"
        [[ -f "$node" && ! -L "$node" ]] || return 1
        sum=$(digest "$node") || return 1
        [[ "$sum" == "$hashes[index]" ]] || return 1
    done
    [[ -x "$bundle/Contents/MacOS/AMDMicrophone" ]] || return 1
    if [[ "$protected" == yes ]]; then
        for node in "$bundle" "${contents[@]}"; do
            mode=644
            [[ -d "$node" || "$node" == "$bundle/Contents/MacOS/AMDMicrophone" ]] && mode=755
            [[ "$(/usr/bin/stat -f '%u:%g:%Lp' "$node")" == "0:0:$mode" ]] || return 1
        done
    fi
    /usr/bin/codesign --verify --deep --strict "$bundle"
}

check_system() {
    local version acp marker csr
    version=$(/usr/bin/sw_vers -productVersion) || return 1
    [[ "$(/usr/bin/uname -m)" == x86_64 && "$version" == 15.* ]] ||
        { error "此安装包已验证的系统为 x86_64 架构的 macOS Sequoia 15。当前版本为 $version。"; return 1; }
    acp=$(/usr/sbin/ioreg -r -n ACP -l -d1 -w 0) || return 1
    for marker in '"vendor-id" = <22100000>' '"device-id" = <e2150000>' \
        '"subsystem-vendor-id" = <721d0000>' '"subsystem-id" = <51190000>' \
        '"class-code" = <00800400>' '"revision-id" = <01000000>'; do
        [[ "$acp" == *"$marker"* ]] || { error '当前硬件与已验证的 RedmiBook AMD 音频控制器不符。'; return 1; }
    done
    csr=$(/usr/bin/osascript -l JavaScript -e \
        'ObjC.bindFunction("csr_get_active_config", ["int", ["unsigned int *"]]); let flags = Ref(); if ($.csr_get_active_config(flags) !== 0) throw Error("Cannot read active CSR"); Number(flags[0]);') || return 1
    [[ "$csr" == 1 ]] || { error "当前 SIP 配置为 $csr。请从备份对应的原 U 盘 OpenCore 启动，再运行本工具。"; return 1; }
}

driver_ready() {
    local loaded="$1" engine
    [[ "$loaded" == *'com.stationk9.AMDMicrophoneContinuity (1.0.1) CD2622A7-9BA8-3FBC-BBD4-FFE0040E11DB'* ]] || return 1
    engine=$(/usr/sbin/ioreg -r -c AMDMicrophoneEngine -d1 -l -w 0) || return 1
    print -r -- "$engine" | /usr/bin/grep -Eq '"AMDMicrophoneDCCutoffHz"[[:space:]]*=[[:space:]]*20([[:space:]]|$)'
}

check_existing() {
    local existing
    if [[ -e "$target" || -L "$target" ]]; then
        verify_bundle "$target" yes ||
            { error '系统目录已有其他版本或权限不同的驱动。请先核对现有驱动。'; return 1; }
    fi
    for existing in /Library/Extensions/AMDMicrophone*.kext(ND); do
        [[ "$existing" == "$target" ]] || { error "发现可能冲突的扩展 $existing"; return 1; }
    done
}

run_privileged() {
    local bundle_path="$1" worker
    worker="$(functions error digest verify_bundle check_existing)"$'\n'
    worker+=$(/bin/cat <<'ROOT'
emulate -R zsh
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
(( EUID == 0 )) || exit 100
target=/Library/Extensions/AMDMicrophoneContinuity.kext
[[ ! -L /Library/Extensions && "$(/usr/bin/stat -f '%u:%g' /Library/Extensions)" == 0:0 ]] || exit 101
check_existing || exit 102
if [[ ! -e "$target" && ! -L "$target" ]]; then
    input_bundle="$1"
    verify_bundle "$input_bundle" || exit 103
    stage=$(/usr/bin/mktemp -d /Library/.RedmiMic.XXXXXXXX) || exit 104
    trap '/bin/rm -rf -- "$stage"' EXIT
    bundle="$stage/AMDMicrophoneContinuity.kext"
    /bin/mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/_CodeSignature" || exit 105
    /bin/chmod 755 "$bundle" "$bundle/Contents" "$bundle/Contents/MacOS" "$bundle/Contents/_CodeSignature" || exit 105
    /usr/bin/install -o root -g wheel -m 644 "$input_bundle/Contents/Info.plist" "$bundle/Contents/Info.plist" || exit 106
    /usr/bin/install -o root -g wheel -m 755 "$input_bundle/Contents/MacOS/AMDMicrophone" "$bundle/Contents/MacOS/AMDMicrophone" || exit 106
    /usr/bin/install -o root -g wheel -m 644 "$input_bundle/Contents/_CodeSignature/CodeResources" "$bundle/Contents/_CodeSignature/CodeResources" || exit 106
    /usr/sbin/chown -R root:wheel "$bundle" || exit 107
    verify_bundle "$bundle" yes || exit 108
    [[ ! -e "$target" && ! -L "$target" ]] || exit 109
    rename_result=$(/usr/bin/osascript -l JavaScript -e         'function run(paths) { ObjC.bindFunction("renamex_np", ["int", ["char *", "char *", "unsigned int"]]); return Number($.renamex_np(paths[0], paths[1], 4)); }'         "$bundle" "$target") || exit 110
    [[ "$rename_result" == 0 ]] || exit 110
    /bin/sync
fi
verify_bundle "$target" yes || exit 111
print '驱动文件已就位并校验。'
result=0
/usr/bin/kmutil load -p "$target" 2>&1 || result=$?
/usr/bin/printf '\nRESULT=%s\n' "$result"
ROOT
)
    /usr/bin/osascript - "$worker" "$bundle_path" <<'APPLE'
on run argv
    set commandText to "/bin/zsh -f -c " & quoted form of (item 1 of argv) & " redmimic " & quoted form of (item 2 of argv)
    do shell script commandText with prompt "安装已校验的 RedmiBook 内置麦克风隔直版 1.0.1。" with administrator privileges altering line endings false
end run
APPLE
}

main() {
    local action="${1:-install}" loaded handoff result code install_status
    if (( $# > 1 )) || [[ "$action" != install && "$action" != --check ]]; then
        error '双击即可安装。终端参数 --check 仅检查。'
        return 1
    fi
    print -- 'RedmiBook 内置麦克风 · 隔直版 1.0.1'
    check_system || return 1
    verify_bundle "$package" || { error 'U 盘驱动的文件或签名校验未通过。'; return 1; }
    [[ -x "$input_selector" && ! -L "$input_selector" &&
        "$(digest "$input_selector")" == 5cb826a63e85c693dac4ec766ad21cefdee4658188f9b94c27dcf3a7deabe3c4 ]] ||
        { error '音频选择工具校验失败。请重新复制完整文件夹。'; return 1; }
    /usr/bin/codesign --verify --strict "$input_selector" || return 1
    check_existing || return 1
    loaded=$(/usr/bin/kmutil showloaded --list-only 2>/dev/null) || return 1
    if driver_ready "$loaded"; then
        print -- '驱动 1.0.1 正在运行，20 Hz 隔直已启用。'
        if [[ "$action" == --check ]]; then
            "$input_selector" list || return 1
        else
            "$input_selector" select >/dev/null ||
                { error 'AMD 驱动已加载，但尚未选中输入。请在“系统设置 → 声音 → 输入”检查。'; return 1; }
            print -- '系统默认输入已确认是 AMD Digital Microphone (Continuity Generic)。'
            print -- '可打开同目录的“麦克风自检”验证收音。'
        fi
        return 0
    fi
    if [[ "$loaded" == *'com.stationk9.AMDMicrophoneContinuity (1.0.1)'* ]]; then
        error '系统报告 1.0.1，但未检测到已验证的 20 Hz 隔直设备。请稍后重新运行。'
        return 1
    fi
    if [[ "$action" == --check ]]; then
        print -- '本机符合安装条件，待安装或加载驱动。'
        return 0
    fi

    # Copy to a local temporary directory before requesting administrator access.
    handoff=$(/usr/bin/mktemp -d /private/tmp/RedmiMic-usb.XXXXXXXX) || return 1
    if ! /usr/bin/ditto --norsrc --noextattr --noqtn "$package" "$handoff/$name" ||
        ! verify_bundle "$handoff/$name"; then
        /bin/rm -rf -- "$handoff"
        error '未能从 U 盘复制或校验驱动。请检查连接后重试。'
        return 1
    fi
    result=$(run_privileged "$handoff/$name")
    install_status=$?
    /bin/rm -rf -- "$handoff"
    (( install_status == 0 )) ||
        { error '授权取消或安装未完成。请检查系统消息后重试。'; return 1; }
    print -r -- "$result"
    code=$(print -r -- "$result" | /usr/bin/sed -nE 's/^RESULT=([0-9]+)$/\1/p')
    case "$code" in
        27)
            print -- '请在 macOS 的批准提示中允许 AMDMicrophoneContinuity。'
            print -- '按系统提示重启，登录后再次双击此工具。'
            /usr/bin/open 'x-apple.systempreferences:com.apple.LoginItems-Settings.extension'
            ;;
        28)
            print -- 'macOS 已要求重启。登录后再次双击此工具。'
            ;;
        0)
            loaded=$(/usr/bin/kmutil showloaded --list-only 2>/dev/null)
            if driver_ready "$loaded"; then
                "$input_selector" select >/dev/null || return 1
                print -- '隔直版已加载，AMD 内置麦克风已设为系统默认输入。'
            else
                print -- '文件已写入，请按系统提示完成批准与重启，登录后再次双击此工具。'
            fi
            ;;
        *)
            error "驱动申请返回 ${code:-未知状态}。请按系统提示处理。"
            return 1
            ;;
    esac
}

main "$@"
run_status=$?
if [[ "${1:-}" != --check && -t 0 ]]; then
    print -- '按回车键关闭。'
    read -r _
fi
exit "$run_status"
