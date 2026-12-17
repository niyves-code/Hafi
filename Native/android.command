#!/bin/zsh
set -eu
cd "${0:A:h}"
./prepare.zsh
sdk=${ANDROID_HOME:-$HOME/Library/Android/sdk}
export PATH="$sdk/platform-tools:$PATH"
serial=${HAFI_DEVICE:-emulator-5554}
if ! adb -s "$serial" get-state >/dev/null 2>&1; then
    nohup "$sdk/emulator/emulator" -avd Pixel_3a_API_34_extension_level_7_arm64-v8a -no-snapshot-save -no-audio >.build/pixel.log 2>&1 &
fi
apk=.build/android/Hafi.apk
sources=(Package.swift Sources/*/*.swift Shared/*.swift Android/*.swift Android/*.java Android/bridge.c Android/AndroidManifest.xml Android/*.zsh)
rebuild=0
for file in $sources; do
    if [[ ! -f $apk || $file -nt $apk ]]; then rebuild=1; fi
done
if (( rebuild )); then
    Android/swift-build.zsh
    Android/package.zsh
fi
adb -s "$serial" wait-for-device
until [[ $(adb -s "$serial" shell getprop sys.boot_completed | tr -d '\r') == 1 ]]; do sleep 1; done
until adb -s "$serial" shell service check package | grep -q 'package: found'; do sleep 1; done
adb -s "$serial" install --no-incremental -r "$apk"
adb -s "$serial" shell am start -W -n bi.hafi.nativepreview/.MainActivity
