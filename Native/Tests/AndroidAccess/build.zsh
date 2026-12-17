#!/bin/zsh
# Build the optional instrumentation APK with the same debug key as Android/package.zsh.
set -eu
cd "${0:A:h:h:h}"
mkdir -p .build/accessRunner/classes
cp Tests/AndroidAccess/{AccessRunner.java,AndroidManifest.xml} .build/accessRunner/
# Android Studio 2026.2 bundles JDK 25, which build-tools 34's d8 cannot read. Use JDK 17.
export JAVA_HOME="${HAFI_JAVA_HOME:-/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home}"
sdk=$HOME/Library/Android/sdk
export PATH="$JAVA_HOME/bin:$sdk/build-tools/34.0.0:$PATH"
jar=$sdk/platforms/android-34/android.jar
if [[ -f .env.android ]];then source .env.android;fi
export HAFI_STORE_PASSWORD
cd .build/accessRunner
javac -encoding UTF-8 -source 8 -target 8 -bootclasspath "$jar:$sdk/build-tools/34.0.0/core-lambda-stubs.jar" -classpath ../android/classes -d classes AccessRunner.java
d8 --lib "$jar" --classpath ../android/classes --min-api 28 --output . classes/bi/hafi/nativepreview/*.class
aapt2 link -o runner.apk -I "$jar" --manifest AndroidManifest.xml
zip -q runner.apk classes.dex
zipalign -f 4 runner.apk aligned.apk
apksigner sign --ks "$HOME/.android/debug.keystore" --ks-key-alias androiddebugkey --ks-pass env:HAFI_STORE_PASSWORD --key-pass env:HAFI_STORE_PASSWORD --out checks.apk aligned.apk
