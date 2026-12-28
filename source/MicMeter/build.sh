#!/bin/zsh
set -e
cd "${0:a:h}"
app="麦克风自检.app"
mkdir -p "$app/Contents/MacOS"
plutil -lint Info.plist
cp Info.plist "$app/Contents/Info.plist"
xcrun clang -mmacosx-version-min=14.0 -fobjc-arc -std=gnu17 -Wall -Wextra -Wno-unused-parameter -O2 -o "$app/Contents/MacOS/MicMeter" MicMeter.m -framework AppKit -framework AVFoundation -framework AVFAudio -framework CoreAudio -framework AudioToolbox -framework Foundation
/usr/bin/python3 make-probe.py
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict --verbose=2 "$app"
