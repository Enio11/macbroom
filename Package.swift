// swift-tools-version:5.9
import PackageDescription
import Foundation

// Swift Testing's bundled framework (Testing.framework) is not on the default
// runtime search path on hosts that have only the Command Line Tools (no full
// Xcode). Derive the active developer directory from `xcode-select -p` and add
// rpaths so `swift test` can load it at runtime. This is scoped to the test
// target ONLY — the shipped `macbroom` binary and the MacBroomKit library carry
// no such flag. On hosts where these directories don't exist (e.g. full Xcode /
// CI), the extra rpaths are harmless no-ops.
func testTargetRPathFlags() -> [String] {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select")
    process.arguments = ["-p"]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = Pipe()
    guard (try? process.run()) != nil else { return [] }
    process.waitUntilExit()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    guard let dir = String(data: data, encoding: .utf8)?
        .trimmingCharacters(in: .whitespacesAndNewlines), !dir.isEmpty else { return [] }
    let searchPaths = [
        "\(dir)/Library/Developer/Frameworks",
        "\(dir)/Library/Developer/usr/lib",
    ]
    return searchPaths.flatMap { ["-Xlinker", "-rpath", "-Xlinker", $0] }
}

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
            linkerSettings: [.unsafeFlags(testTargetRPathFlags())]
        ),
    ]
)
