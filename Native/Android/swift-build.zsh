#!/bin/zsh
set -eu
cd "${0:A:h:h}"
./prepare.zsh
export ANDROID_NDK_HOME=$PWD/.tools/android-ndk-r30
sdk=$PWD/.tools/swift-6.4.3-RELEASE_android.artifactbundle/swift-android
bin=$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/darwin-x86_64/bin
compiler=$PWD/.tools/compiler/swift-6.4.3-RELEASE-osx-package.pkg/Payload/usr/bin
export PATH="$compiler:$bin:$PATH"
out=$PWD/.build/android/lib/arm64-v8a
mkdir -p "$out"
[[ -d "$sdk/ndk-sysroot" ]] || bash "$sdk/scripts/setup-android-sdk.sh"
"$bin/aarch64-linux-android28-clang" -fPIC -c Android/bridge.c -o .build/bridge.o
swiftc -target aarch64-unknown-linux-android28 -sdk "$sdk/ndk-sysroot" -resource-dir "$sdk/swift-resources/usr/lib/swift_static-aarch64" -tools-directory "$bin" -static-stdlib -emit-library -module-name Hafi -Xclang-linker -fuse-ld=lld -Xlinker -z -Xlinker max-page-size=16384 -Xlinker --gc-sections -module-cache-path "$PWD/.build/androidCache" Shared/*.swift Android/Bridge.swift .build/bridge.o -o "$out/libhafi.so"
"$bin/llvm-strip" --strip-unneeded "$out/libhafi.so"
cp "$bin/../sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" "$out/"
"$bin/llvm-readelf" -d "$out/libhafi.so" | grep NEEDED
