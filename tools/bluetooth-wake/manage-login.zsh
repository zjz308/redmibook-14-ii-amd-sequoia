#!/bin/zsh -f
set -eu
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

readonly label=local.rb14.BluetoothWakeRecovery
readonly app_name='RedmiBook Bluetooth Wake.app'
readonly exe_rel='Contents/MacOS/RedmiBookBluetoothWake'
readonly base="$HOME/Library/Application Support/RedmiBook Bluetooth Wake"
readonly app="$base/$app_name"
readonly agent_dir="$HOME/Library/LaunchAgents"
readonly registration="$agent_dir/$label.plist"
readonly user_id=$(/usr/bin/id -u)
readonly agent="gui/$user_id/$label"
readonly tool_dir="${0:A:h}"

fail() { print -ru2 -- "$*"; exit 1; }

owned_dir() {
    [[ -d "$1" && ! -L "$1" && -O "$1" ]] || fail "无法确认用户目录：$1"
}

verify_app() {
    [[ -d "$1" && ! -L "$1" && -x "$1/$exe_rel" ]] || fail "应用包不完整：$1"
    /usr/bin/codesign --verify --deep --strict -R '=identifier "local.rb14.BluetoothWakeRecovery"' "$1" ||
        fail '应用签名校验失败。请重新下载发布页的 ZIP。'
}

check_registration() {
    [[ -e "$registration" || -L "$registration" ]] || return 1
    [[ -f "$registration" && ! -L "$registration" && -O "$registration" ]] ||
        fail '现有同名登录项的路径或所有者异常。'
    [[ "$(plutil -extract Label raw "$registration" 2>/dev/null)" == "$label" &&
       "$(plutil -extract ProgramArguments.0 raw "$registration" 2>/dev/null)" == "$app/$exe_rel" ]] ||
        fail '现有同名登录项指向其他程序。'
    if plutil -extract ProgramArguments.1 raw "$registration" >/dev/null 2>&1; then
        fail '现有同名登录项的启动参数与本工具不同。'
    fi
}

read_service() {
    local listing rc
    listing=$(LC_ALL=C /bin/launchctl print "$agent" 2>&1) && rc=0 || rc=$?
    if (( rc != 0 )); then
        [[ "$listing" == *"Could not find service \"$label\""* ]] ||
            return 2
        return 1
    fi
    print -r -- "$listing" | /usr/bin/awk -v expected="$app/$exe_rel" '
        /^[[:space:]]*program = / { sub(/^[[:space:]]*program = /,""); if ($0==expected) matched++ }
        END {exit matched==1?0:1}
    ' || return 2
    print -r -- "$listing"
}

check_service() {
    local rc
    service_result=$(read_service) && rc=0 || rc=$?
    (( rc < 2 )) || fail '无法确认当前登录服务，已停止操作。'
    managed_service_status=$rc
}

put_if_absent() {
    local from=$1 to=$2
    if [[ -e "$to" || -L "$to" ]]; then
        [[ -f "$to" && ! -L "$to" && -O "$to" ]] || fail "目标工具路径异常：$to"
        return
    fi
    /bin/cp -p "$from" "$to"
}

archive_registration() {
    local destination
    owned_dir "$base"
    /bin/mkdir -p "$base/备份"
    owned_dir "$base/备份"
    destination=$(/usr/bin/mktemp -d "$base/备份/LaunchAgent.XXXXXXXX")
    /bin/mv "$registration" "$destination/"
    print "启动配置已归档到 $destination"
}

install_agent() {
    local staging archived=0 has_registration=0
    verify_app "$tool_dir/$app_name"
    check_service
    if check_registration; then has_registration=1; fi
    /bin/mkdir -p "$base" "$agent_dir"
    owned_dir "$base"
    owned_dir "$agent_dir"
    if [[ -e "$app" || -L "$app" ]]; then
        verify_app "$app"
        /usr/bin/cmp -s "$app/$exe_rel" "$tool_dir/$app_name/$exe_rel" ||
            fail '已安装其他版本。请停用后另行归档旧应用，再安装此次下载的版本。'
    else
        (( has_registration == 0 && managed_service_status != 0 )) ||
            fail '与现有登录项关联的应用包缺失。'
        staging=$(/usr/bin/mktemp -d "$base/.app.XXXXXXXX")
        /usr/bin/ditto "$tool_dir/$app_name" "$staging/$app_name"
        verify_app "$staging/$app_name"
        /bin/mv "$staging/$app_name" "$app"
        /bin/rmdir "$staging"
    fi
    put_if_absent "$tool_dir/manage-login.zsh" "$base/manage-login.zsh"
    put_if_absent "$tool_dir/停用蓝牙唤醒恢复.command" "$base/停用蓝牙唤醒恢复.command"

    if (( has_registration == 0 )); then
        staging=$(/usr/bin/mktemp -d "$agent_dir/.bluetooth.XXXXXXXX")
        local new_plist="$staging/$label.plist"
        plutil -create xml1 "$new_plist"
        plutil -insert AssociatedBundleIdentifiers -json '["local.rb14.BluetoothWakeRecovery"]' "$new_plist"
        plutil -insert ExitTimeOut -integer 40 "$new_plist"
        plutil -insert KeepAlive -json '{"SuccessfulExit":false}' "$new_plist"
        plutil -insert Label -string "$label" "$new_plist"
        plutil -insert LimitLoadToSessionType -string Aqua "$new_plist"
        plutil -insert ProgramArguments -json '[]' "$new_plist"
        plutil -insert ProgramArguments.0 -string "$app/$exe_rel" "$new_plist"
        plutil -insert RunAtLoad -bool YES "$new_plist"
        plutil -insert ThrottleInterval -integer 30 "$new_plist"
        plutil -lint "$new_plist"
        /bin/ln "$new_plist" "$registration"
        /bin/rm -- "$new_plist"
        /bin/rmdir "$staging"
        archived=1
    fi
    if (( managed_service_status != 0 )); then
        if ! /bin/launchctl bootstrap "gui/$user_id" "$registration"; then
            check_service
            if (( archived == 1 && managed_service_status != 0 )) && check_registration; then
                archive_registration
            fi
            fail 'macOS 未能加载登录项。请查看系统的应用打开提示后重试。'
        fi
    fi
    check_service
    (( managed_service_status == 0 )) || fail '登录项配置存在，但系统没有登记服务。'
    check_registration || fail '登录项配置校验失败。'
    print '蓝牙唤醒恢复已设为当前用户登录后运行。'
    print "停用工具位于 $base/停用蓝牙唤醒恢复.command"
}

stop_agent() {
    check_service
    local previous_pid=''
    if (( managed_service_status == 0 )); then
        previous_pid=$(print -r -- "$service_result" | /usr/bin/awk '$1=="pid" && $2=="=" {print $3}')
    fi
    if check_registration; then archive_registration; fi
    if (( managed_service_status == 0 )); then
        /bin/launchctl bootout "$agent" || true
        check_service
        (( managed_service_status != 0 )) || fail '系统仍登记了本服务，请再次尝试停用。'
    fi
    if [[ "$previous_pid" == <-> ]]; then
        local deadline=$((SECONDS+42))
        while [[ "$(/bin/ps -ww -p "$previous_pid" -o comm= 2>/dev/null)" == "$app/$exe_rel" ]]; do
            (( SECONDS < deadline )) || fail '登录项已归档，进程仍在退出，请稍后复查。'
            /bin/sleep 1
        done
    fi
    print '蓝牙唤醒恢复已停用。应用和配置备份仍可用于重新启用。'
}

[[ "$user_id" != 0 ]] || fail '请在当前用户的桌面会话运行，无需管理员权限。'
/bin/launchctl print "gui/$user_id" >/dev/null 2>&1 || fail '请在当前用户的 macOS 桌面打开这个工具。'
case "${1:-}" in
    install) install_agent ;;
    stop) stop_agent ;;
    *) exit 64 ;;
esac
