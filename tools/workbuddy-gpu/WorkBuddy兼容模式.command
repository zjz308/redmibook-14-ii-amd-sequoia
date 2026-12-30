#!/bin/zsh -f
set -eu

app=/Applications/WorkBuddy.app
executable="$app/Contents/MacOS/Electron"
flags=(
  --disable-gpu
  --disable-gpu-compositing
  --disable-gpu-rasterization
  --disable-accelerated-video-decode
  --disable-accelerated-video-encode
)

fail() {
  print -u2 -- "$1"
  exit 1
}

if (( $# > 1 )) || [[ "${1:-}" != (''|--status) ]]; then
  print -u2 -- "用法：$0 [--status]"
  exit 2
fi

[[ -x "$executable" ]] || fail "未找到 /Applications/WorkBuddy.app。"
plist="$app/Contents/Info.plist"
bundle_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")
bundle_executable=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$plist")
[[ "$bundle_id" == com.tencent.workbuddy.mac && "$bundle_executable" == Electron ]] ||
  fail "应用标识与已验证的 WorkBuddy 版本不符。"

process_list=$(/bin/ps -ww -U "$(/usr/bin/id -u)" -o pid=,ppid=,comm=)
if [[ "${1:-}" == --status ]]; then
  main_pid=$(print -r -- "$process_list" | /usr/bin/awk -v app="$app" -v executable="$executable" '
    {
      path = $0
      sub(/^[[:space:]]*[0-9]+[[:space:]]+[0-9]+[[:space:]]+/, "", path)
      if (path == executable) parent[$1] = $2
      if (path == executable || index(path, app "/Contents/Frameworks/") == 1) related[$1] = 1
    }
    END {
      for (pid in parent) if (!(parent[pid] in related)) {
        found = pid
        count++
      }
      if (count == 1) print found
    }')
  [[ -n "$main_pid" ]] || fail "未找到唯一的 WorkBuddy 主进程。"
  main_command=$(/bin/ps -ww -p "$main_pid" -o command=) ||
    fail "WorkBuddy 已退出，请重试。"
  for flag in "${flags[@]}"; do
    [[ " $main_command " == *" $flag "* ]] ||
      fail "当前 WorkBuddy 主进程未带齐兼容模式参数。"
  done
  print -- "WorkBuddy 主进程收到全部 ${#flags} 个兼容模式参数。"
  exit 0
fi

(( EUID != 0 )) || fail "请以登录桌面的普通用户身份运行。"
if print -r -- "$process_list" | /usr/bin/awk -v app="$app" -v executable="$executable" '
  {
    path = $0
    sub(/^[[:space:]]*[0-9]+[[:space:]]+[0-9]+[[:space:]]+/, "", path)
    if (path == executable ||
        (index(path, app "/Contents/Frameworks/") == 1 && path !~ /\/chrome_crashpad_handler$/)) {
      running = 1
    }
  }
  END { exit !running }'; then
  fail "WorkBuddy 或其辅助进程正在运行。请保存后按 ⌘Q 完全退出，再试一次。"
fi

version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")
if [[ "$version" != 5.13.2 ]]; then
  print -u2 -- "实测版本为 5.13.2，当前版本为 $version。可用 --status 查看启动参数。"
fi

/usr/bin/open -a "$app" --args "${flags[@]}"
print -- "已请求以兼容模式启动 WorkBuddy。"
