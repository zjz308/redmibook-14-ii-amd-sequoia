#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
name='RedmiBook Bluetooth Wake'
app="build/$name.app"
mkdir -p "$app/Contents/MacOS"
cp source/Info.plist "$app/Contents/Info.plist"
/usr/bin/clang -Os -Wall -Wextra -Werror -fobjc-arc -arch x86_64 -mmacosx-version-min=15.0 \
    -Isource -framework AppKit -framework IOBluetooth -framework IOKit \
    source/main.m source/RegistryProbe.m -o "$app/Contents/MacOS/RedmiBookBluetoothWake"
/usr/bin/codesign --force --sign - --identifier local.rb14.BluetoothWakeRecovery --timestamp=none "$app"
/usr/bin/codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/RedmiBookBluetoothWake" --self-test
