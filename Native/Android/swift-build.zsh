#!/bin/zsh
set -eu
cd "${0:A:h:h}"
./prepare.zsh
export ANDROID_NDK_HOME=$PWD/.tools/android-ndk-r30
sdk=$PWD/.tools/swift-6.4.3-RELEASE_android.artifactbundle/swift-android
bin=$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/darwin-x86_64/bin
compiler=$PWD/.tools/compiler/swift-6.4.3-RELEASE-osx-package.pkg/Payload/usr/bin
# The host side of the package build (its manifest) links with Xcode, so the NDK's ELF ld stays off PATH.
# The Android SDK's toolset names its own linker.
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
export PATH="$compiler:$PATH"
out=$PWD/.build/android/lib/arm64-v8a
mkdir -p "$out"
[[ -d "$sdk/ndk-sysroot" ]] || bash "$sdk/scripts/setup-android-sdk.sh"
# One package build: HafiKernel, HafiLegacy, the Swift bridge and the C JNI entry point (Package.swift).
args=(--scratch-path "$PWD/.build/android-spm" --swift-sdks-path "$PWD/.tools"
    --swift-sdk aarch64-unknown-linux-android28 -c debug)
"$compiler/swift-build" $args --static-swift-stdlib --product hafi -Xlinker -z -Xlinker max-page-size=16384 -Xlinker --gc-sections
cp "$("$compiler/swift-build" $args --show-bin-path)/libhafi.so" "$out/libhafi.so"
"$bin/llvm-strip" --strip-unneeded "$out/libhafi.so"
cp "$bin/../sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" "$out/"
"$bin/llvm-readelf" -d "$out/libhafi.so" | grep NEEDED
