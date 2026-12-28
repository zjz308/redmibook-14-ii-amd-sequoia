#!/bin/zsh -f
cd -- "${0:A:h}" || exit 1
/bin/zsh ./manage-login.zsh install
result=$?
if [[ -t 0 ]]; then
    print '按回车键结束。'
    read -r _
fi
exit "$result"
