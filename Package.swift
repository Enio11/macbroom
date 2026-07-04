// swift-tools-version:5.9
import PackageDescription
import Foundation

// Swift Testing's bundled framework (Testing.framework) is not on the default
// runtime search path on hosts that have only the Command Line Tools (no full
// Xcode). Add rpaths to the toolchain's Frameworks/lib dirs so `swift test` can
// load it — WITHOUT this, the build fails with "plugin for module
// 'TestingMacros' not found". Scoped to the test target ONLY: the shipped
// `macbroom` binary and the MacBroomKit library carry no such flag.
//
// The developer dir is read from the DEVELOPER_DIR environment variable when
// set (CI / full Xcode), falling back to the standard fixed Command Line Tools
// location. We read an env var rather than spawning `xcode-select` because
// SwiftPM may evaluate this manifest in a sandbox that blocks subprocesses,
// which would silently drop the rpath and break `swift test`. On hosts where
// these directories don't exist, the extra rpaths are harmless no-ops.
// Treat an unset OR empty DEVELOPER_DIR as "use the default CLT location" —
// some shells export it as an empty string, which must not defeat the fallback.
let envDeveloperDir = ProcessInfo.processInfo.environment["DEVELOPER_DIR"]
let developerDir = (envDeveloperDir?.isEmpty == false)
    ? envDeveloperDir!
    : "/Library/Developer/CommandLineTools"
let testTargetRPathFlags: [String] = [
    "\(developerDir)/Library/Developer/Frameworks",
    "\(developerDir)/Library/Developer/usr/lib",
].flatMap { ["-Xlinker", "-rpath", "-Xlinker", $0] }

let package = Package(
    name: "macbroom",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.3.0"),
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.0.0"),
    ],
    targets: [
        .target(
            name: "MacBroomKit",
            dependencies: [.product(name: "Yams", package: "Yams")]
        ),
        .executableTarget(
            name: "macbroom",
            dependencies: [
                "MacBroomKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "MacBroomKitTests",
            dependencies: ["MacBroomKit"],
            linkerSettings: [.unsafeFlags(testTargetRPathFlags)]
        ),
    ]
)
