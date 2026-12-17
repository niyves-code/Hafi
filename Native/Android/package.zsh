#!/bin/zsh
set -eu
cd "${0:A:h:h}"
# Android Studio 2026.2 bundles JDK 25, which build-tools 34's d8 cannot read. Use JDK 17.
export JAVA_HOME="${HAFI_JAVA_HOME:-/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home}"
sdk=${ANDROID_HOME:-$HOME/Library/Android/sdk}
export PATH="$JAVA_HOME/bin:$sdk/build-tools/34.0.0:$PATH"
jar=$sdk/platforms/android-34/android.jar
out=$PWD/.build/android
mkdir -p "$out/classes"
javac -encoding UTF-8 -source 8 -target 8 -bootclasspath "$jar:$sdk/build-tools/34.0.0/core-lambda-stubs.jar" -d "$out/classes" Android/*.java
d8 --lib "$jar" --min-api 28 --output "$out" "$out"/classes/bi/hafi/nativepreview/*.class
aapt2 link -o "$out/base.apk" -I "$jar" --manifest Android/AndroidManifest.xml
if [[ -f .env.android ]]; then source .env.android; fi
export HAFI_STORE_PASSWORD="${HAFI_STORE_PASSWORD:?Provide the local Android debug signing password}"
cd "$out"
zip -q base.apk classes.dex lib/arm64-v8a/*.so
zipalign -f 4 base.apk aligned.apk
apksigner sign --ks "$HOME/.android/debug.keystore" --ks-key-alias androiddebugkey --ks-pass env:HAFI_STORE_PASSWORD --key-pass env:HAFI_STORE_PASSWORD --out Hafi.apk aligned.apk
apksigner verify Hafi.apk
