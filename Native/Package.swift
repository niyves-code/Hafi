// swift-tools-version:6.0
import PackageDescription

// One package for both apps (docs/modular-monolith-plan.md). Phase 1 has the kernel and one temporary
// target, HafiLegacy, with the rest of Shared/. Until the modules get public APIs, the iOS app, the
// Android bridge and the test runners reach HafiLegacy through @testable import, so the legacy and
// bridge targets are always built with testing enabled.
let testable: [SwiftSetting] = [.unsafeFlags(["-enable-testing"])]
// Android/ also holds the Java app and its build scripts, which the APK build compiles separately.
let androidOnly = [
    "AndroidManifest.xml", "DocumentProvider.java", "HafiNavigationBar.java", "MainActivity.java", "MediaService.java",
    "ReplyBadges.java", "SettingsControls.java", "package.zsh", "swift-build.zsh",
]

let package = Package(
    name: "Hafi",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HafiLegacy", targets: ["HafiLegacy"]),
        // libhafi.so for Android: the Swift bridge and its JNI entry point.
        .library(name: "hafi", type: .dynamic, targets: ["HafiAndroid", "CBridge"]),
    ],
    targets: [
        .target(name: "HafiKernel"),
        .target(name: "HafiLegacy", dependencies: ["HafiKernel"], path: "Shared", swiftSettings: testable),
        .target(
            name: "HafiAndroid", dependencies: ["HafiLegacy"], path: "Android", exclude: androidOnly + ["bridge.c"],
            sources: ["Bridge.swift"], swiftSettings: testable),
        .target(
            name: "CBridge", path: "Android", exclude: androidOnly + ["Bridge.swift"], sources: ["bridge.c"],
            publicHeadersPath: "."),
        .executableTarget(name: "FlowTests", dependencies: ["HafiLegacy"], path: "Tests/Flow"),
        .executableTarget(name: "AndroidFlowTests", dependencies: ["HafiAndroid"], path: "Tests/AndroidFlow"),
        .executableTarget(
            name: "SnapshotTests", dependencies: ["HafiAndroid"], path: "Tests/Snapshot", exclude: ["fixed_clock.c"]),
    ],
    swiftLanguageModes: [.v5]
)
