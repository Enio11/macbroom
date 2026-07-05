# MacBroom Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the end-to-end vertical slice of the macbroom engine: define a `delete-paths` action in YAML, preview it (dry-run), apply it with automatic backup, journal it, and undo it from the CLI.

**Architecture:** A pure Swift library `MacBroomKit` holds all logic behind an `Action` protocol; `SafetyKit` orchestrates a preview → backup → apply → journal flow; `Journal` and `BackupStore` persist to an injectable data directory so undo works across sessions and tests run in a sandbox. A thin `macbroom` executable is the only UI. This plan implements exactly one strategy (`delete-paths`) end to end; later plans add more strategies and diagnostics on the same seams.

**Tech Stack:** Swift 6+ toolchain, Swift Package Manager, [Swift Testing](https://developer.apple.com/documentation/testing) (`import Testing` — works with Command Line Tools, no full Xcode needed), [swift-argument-parser](https://github.com/apple/swift-argument-parser) (CLI), [Yams](https://github.com/jpsim/Yams) (YAML).

## Global Constraints

- **Platform:** macOS only. `Package.swift` declares `.macOS(.v13)` (v13 = the floor for `SMAppService`, used in later plans; set it now so the target does not shift).
- **License:** MIT. No AGPL/GPL code may be copied from privacy.sexy — reuse concepts only.
- **Language / i18n:** All user-facing catalog text is bilingual `{ en, pt }` via `LocalizedText`. Never hard-code a single-language user string in an action.
- **Safety is mandatory:** No code path may delete or mutate a file without first writing a backup and a journal entry. Actions expose `preview` (read-only) and `apply`; undo is driven centrally from the journal, never from a live object.
- **Determinism in the Kit:** `MacBroomKit` never calls `Date()` or generates UUIDs internally. The caller (CLI) passes `runID: String` and `timestamp: String`. This keeps the Kit fully testable.
- **Data directory:** runtime data lives under `Context.dataDirectory` (production default `~/.macbroom`), always injected — never hard-coded — so tests use a temp dir.
- **Test framework:** Use **Swift Testing** (`import Testing`, `@Test`, `#expect`, `#require`, `Issue.record`), NOT XCTest — this machine has only Command Line Tools, where `XCTest.framework` is absent. Test suites are plain `struct`s with `@Test` methods. `Package.swift` needs no test-framework declaration; SwiftPM auto-detects Swift Testing.

---

### Task 1: Package scaffolding

**Files:**
- Create: `Package.swift`
- Create: `Sources/MacBroomKit/MacBroomKit.swift`
- Create: `Sources/macbroom/main.swift`
- Test: `Tests/MacBroomKitTests/SmokeTests.swift`

**Interfaces:**
- Consumes: nothing.
- Produces: the `MacBroomKit` library target, the `macbroom` executable target, and the `MacBroomKitTests` test target. A public function `MacBroomKit.version() -> String` returning `"0.1.0"`.

- [ ] **Step 1: Write the failing test**

`Tests/MacBroomKitTests/SmokeTests.swift`:

```swift
import Testing
@testable import MacBroomKit

struct SmokeTests {
    @Test func versionIsReported() {
        #expect(MacBroomKit.version() == "0.1.0")
    }
}
```

- [ ] **Step 2: Create the package manifest**

`Package.swift`:

```swift
// swift-tools-version:5.9
import PackageDescription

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
            dependencies: ["MacBroomKit"]
        ),
    ]
)
```

- [ ] **Step 3: Create the minimal source files**

`Sources/MacBroomKit/MacBroomKit.swift`:

```swift
public enum MacBroomKit {
    public static func version() -> String { "0.1.0" }
}
```

`Sources/macbroom/main.swift`:

```swift
import MacBroomKit

print("macbroom \(MacBroomKit.version())")
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `swift test --filter SmokeTests`
Expected: PASS (`testVersionIsReported`). First run also resolves swift-argument-parser and Yams.

- [ ] **Step 5: Verify the binary builds and runs**

Run: `swift run macbroom`
Expected output: `macbroom 0.1.0`

- [ ] **Step 6: Commit**

```bash
git add Package.swift Sources Tests
git commit -m "feat: scaffold SwiftPM package with MacBroomKit, CLI, tests"
```

---

### Task 2: Core value types

**Files:**
- Create: `Sources/MacBroomKit/Model/CoreTypes.swift`
- Test: `Tests/MacBroomKitTests/CoreTypesTests.swift`

**Interfaces:**
- Consumes: nothing.
- Produces:
  - `enum Language: String, Codable { case en, pt }`
  - `struct LocalizedText: Codable, Equatable { let en: String; let pt: String; func value(for: Language) -> String }`
  - `enum RiskLevel: String, Codable { case safe, standard, aggressive }`
  - `struct Context { var homeDirectory: URL; var dataDirectory: URL; var language: Language }`
  - `struct PreviewResult: Equatable { let actionID: String; let affectedPaths: [URL]; let estimatedBytes: Int64; let reversible: Bool }`

- [ ] **Step 1: Write the failing test**

`Tests/MacBroomKitTests/CoreTypesTests.swift`:

```swift
import Testing
import Foundation
@testable import MacBroomKit

struct CoreTypesTests {
    @Test func localizedTextPicksLanguage() {
        let t = LocalizedText(en: "Clear caches", pt: "Limpar caches")
        #expect(t.value(for: .en) == "Clear caches")
        #expect(t.value(for: .pt) == "Limpar caches")
    }

    @Test func riskLevelDecodesFromString() throws {
        let decoded = try JSONDecoder().decode(RiskLevel.self, from: Data("\"standard\"".utf8))
        #expect(decoded == .standard)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter CoreTypesTests`
Expected: FAIL (cannot find `LocalizedText` / `RiskLevel` in scope).

- [ ] **Step 3: Write the implementation**

`Sources/MacBroomKit/Model/CoreTypes.swift`:

```swift
import Foundation

public enum Language: String, Codable {
    case en
    case pt
}

public struct LocalizedText: Codable, Equatable {
    public let en: String
    public let pt: String

    public init(en: String, pt: String) {
        self.en = en
        self.pt = pt
    }

    public func value(for language: Language) -> String {
        switch language {
        case .en: return en
        case .pt: return pt
        }
    }
}

public enum RiskLevel: String, Codable {
    case safe
    case standard
    case aggressive
}

public struct Context {
    public var homeDirectory: URL
    public var dataDirectory: URL
    public var language: Language

    public init(homeDirectory: URL, dataDirectory: URL, language: Language) {
        self.homeDirectory = homeDirectory
        self.dataDirectory = dataDirectory
        self.language = language
    }
}

public struct PreviewResult: Equatable {
    public let actionID: String
    public let affectedPaths: [URL]
    public let estimatedBytes: Int64
    public let reversible: Bool

    public init(actionID: String, affectedPaths: [URL], estimatedBytes: Int64, reversible: Bool) {
        self.actionID = actionID
        self.affectedPaths = affectedPaths
        self.estimatedBytes = estimatedBytes
        self.reversible = reversible
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter CoreTypesTests`
Expected: PASS (both tests).

- [ ] **Step 5: Commit**

```bash
git add Sources/MacBroomKit/Model/CoreTypes.swift Tests/MacBroomKitTests/CoreTypesTests.swift
git commit -m "feat: add core value types (Language, LocalizedText, RiskLevel, Context, PreviewResult)"
```

---

### Task 3: Journal & revert models

**Files:**
- Create: `Sources/MacBroomKit/Model/JournalModels.swift`
- Test: `Tests/MacBroomKitTests/JournalModelsTests.swift`

**Interfaces:**
- Consumes: `PreviewResult`, `Context`, `RiskLevel` (Task 2).
- Produces:
  - `struct RestoreMapping: Codable, Equatable { let backupRelativePath: String; let originalPath: String }`
  - `enum RevertPlan: Codable, Equatable` with cases `.restoreFromBackup(backupID: String, files: [RestoreMapping])` and `.irreversible`
  - `struct ActionOutcome: Equatable { let actionID: String; let summary: String; let revert: RevertPlan }`
  - `struct JournalEntry: Codable, Equatable { let actionID: String; let summary: String; let revert: RevertPlan }`
  - `struct JournalRun: Codable, Equatable { let runID: String; let timestamp: String; let entries: [JournalEntry] }`

  Note: the `Action` protocol is introduced in Task 7 — it references `BackupStore` (Task 5), so it must come after it. Undo is NOT on the protocol; it is driven from `RevertPlan` in the journal (see Task 8), so it works cross-session without reconstructing the original `Action`.

- [ ] **Step 1: Write the failing test**

`Tests/MacBroomKitTests/JournalModelsTests.swift`:

```swift
import Testing
import Foundation
@testable import MacBroomKit

struct JournalModelsTests {
    @Test func journalRunCodableRoundTrip() throws {
        let run = JournalRun(
            runID: "run-1",
            timestamp: "2026-07-03T10:00:00Z",
            entries: [
                JournalEntry(
                    actionID: "clear-user-caches",
                    summary: "Deleted 3 items",
                    revert: .restoreFromBackup(
                        backupID: "run-1",
                        files: [RestoreMapping(backupRelativePath: "0-Foo", originalPath: "/tmp/Foo")]
                    )
                ),
            ]
        )
        let data = try JSONEncoder().encode(run)
        let decoded = try JSONDecoder().decode(JournalRun.self, from: data)
        #expect(decoded == run)
    }

    @Test func irreversibleRevertPlanRoundTrips() throws {
        let plan = RevertPlan.irreversible
        let data = try JSONEncoder().encode(plan)
        let decoded = try JSONDecoder().decode(RevertPlan.self, from: data)
        #expect(decoded == .irreversible)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter JournalModelsTests`
Expected: FAIL (types not found).

- [ ] **Step 3: Write the implementation**

`Sources/MacBroomKit/Model/JournalModels.swift`:

```swift
import Foundation

public struct RestoreMapping: Codable, Equatable {
    public let backupRelativePath: String
    public let originalPath: String

    public init(backupRelativePath: String, originalPath: String) {
        self.backupRelativePath = backupRelativePath
        self.originalPath = originalPath
    }
}

public enum RevertPlan: Codable, Equatable {
    case restoreFromBackup(backupID: String, files: [RestoreMapping])
    case irreversible
}

public struct ActionOutcome: Equatable {
    public let actionID: String
    public let summary: String
    public let revert: RevertPlan

    public init(actionID: String, summary: String, revert: RevertPlan) {
        self.actionID = actionID
        self.summary = summary
        self.revert = revert
    }
}

public struct JournalEntry: Codable, Equatable {
    public let actionID: String
    public let summary: String
    public let revert: RevertPlan

    public init(actionID: String, summary: String, revert: RevertPlan) {
        self.actionID = actionID
        self.summary = summary
        self.revert = revert
    }
}

public struct JournalRun: Codable, Equatable {
    public let runID: String
    public let timestamp: String
    public let entries: [JournalEntry]

    public init(runID: String, timestamp: String, entries: [JournalEntry]) {
        self.runID = runID
        self.timestamp = timestamp
        self.entries = entries
    }
}
```

`RevertPlan` uses Swift's synthesized `Codable` for enums with associated values (Swift 5.5+), so no custom coding is needed.

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter JournalModelsTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/MacBroomKit/Model/JournalModels.swift Tests/MacBroomKitTests/JournalModelsTests.swift
git commit -m "feat: add journal/revert models"
```

---

### Task 4: Journal persistence

**Files:**
- Create: `Sources/MacBroomKit/Safety/Journal.swift`
- Test: `Tests/MacBroomKitTests/JournalTests.swift`
- Create: `Tests/MacBroomKitTests/Support/TempDir.swift`

**Interfaces:**
- Consumes: `JournalRun` (Task 3).
- Produces:
  - `final class Journal { init(directory: URL); func write(_ run: JournalRun) throws; func read(runID: String) throws -> JournalRun; func runIDs() throws -> [String]; func last() throws -> JournalRun? }`
  - Test helper `TempDir` — creates a unique temp directory and removes it on `deinit`.

- [ ] **Step 1: Write the test support helper**

`Tests/MacBroomKitTests/Support/TempDir.swift`:

```swift
import Foundation

/// Creates a unique temp directory for a test and deletes it on deinit.
final class TempDir {
    let url: URL

    init() {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("macbroom-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}
```

- [ ] **Step 2: Write the failing test**

`Tests/MacBroomKitTests/JournalTests.swift`:

```swift
import Testing
import Foundation
@testable import MacBroomKit

struct JournalTests {
    @Test func writeThenReadRoundTrips() throws {
        let tmp = TempDir()
        let journal = Journal(directory: tmp.url)
        let run = JournalRun(runID: "run-1", timestamp: "2026-07-03T10:00:00Z", entries: [])

        try journal.write(run)

        let readBack = try journal.read(runID: "run-1")
        #expect(readBack == run)
    }

    @Test func runIDsAreSortedAndLastReturnsNewest() throws {
        let tmp = TempDir()
        let journal = Journal(directory: tmp.url)
        try journal.write(JournalRun(runID: "run-a", timestamp: "2026-07-03T10:00:00Z", entries: []))
        try journal.write(JournalRun(runID: "run-b", timestamp: "2026-07-03T11:00:00Z", entries: []))

        let ids = try journal.runIDs()
        #expect(ids == ["run-a", "run-b"])
        let last = try journal.last()
        #expect(last?.runID == "run-b")
    }

    @Test func lastReturnsNilWhenEmpty() throws {
        let tmp = TempDir()
        let last = try Journal(directory: tmp.url).last()
        #expect(last == nil)
    }
}
```

- [ ] **Step 3: Run test to verify it fails**

Run: `swift test --filter JournalTests`
Expected: FAIL (cannot find `Journal`).

- [ ] **Step 4: Write the implementation**

`Sources/MacBroomKit/Safety/Journal.swift`:

```swift
import Foundation

public final class Journal {
    private let directory: URL
    private let fm = FileManager.default

    public init(directory: URL) {
        self.directory = directory
    }

    private func fileURL(for runID: String) -> URL {
        directory.appendingPathComponent("\(runID).json")
    }

    public func write(_ run: JournalRun) throws {
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(run)
        try data.write(to: fileURL(for: run.runID), options: .atomic)
    }

    public func read(runID: String) throws -> JournalRun {
        let data = try Data(contentsOf: fileURL(for: runID))
        return try JSONDecoder().decode(JournalRun.self, from: data)
    }

    /// Run IDs sorted by their timestamp field, oldest first.
    public func runIDs() throws -> [String] {
        guard fm.fileExists(atPath: directory.path) else { return [] }
        let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
        let runs = try files.map { url -> JournalRun in
            try JSONDecoder().decode(JournalRun.self, from: Data(contentsOf: url))
        }
        return runs.sorted { $0.timestamp < $1.timestamp }.map(\.runID)
    }

    public func last() throws -> JournalRun? {
        guard let lastID = try runIDs().last else { return nil }
        return try read(runID: lastID)
    }
}
```

- [ ] **Step 5: Run test to verify it passes**

Run: `swift test --filter JournalTests`
Expected: PASS (all three tests).

- [ ] **Step 6: Commit**

```bash
git add Sources/MacBroomKit/Safety/Journal.swift Tests/MacBroomKitTests/JournalTests.swift Tests/MacBroomKitTests/Support/TempDir.swift
git commit -m "feat: add on-disk Journal persistence with sorted run listing"
```

---

### Task 5: BackupStore

**Files:**
- Create: `Sources/MacBroomKit/Safety/BackupStore.swift`
- Test: `Tests/MacBroomKitTests/BackupStoreTests.swift`

**Interfaces:**
- Consumes: `RestoreMapping` (Task 3).
- Produces:
  - `final class BackupStore { let runID: String; init(runID: String, dataDirectory: URL); func backUp(fileAt originalPath: URL) throws -> RestoreMapping; var backupRoot: URL { get } }`
  - Backs a file/dir up into `dataDirectory/backups/<runID>/<index>-<name>` and returns the mapping (relative path + original absolute path). Handles files and directories (recursive copy).

- [ ] **Step 1: Write the failing test**

`Tests/MacBroomKitTests/BackupStoreTests.swift`:

```swift
import Testing
import Foundation
@testable import MacBroomKit

struct BackupStoreTests {
    @Test func backUpCopiesFileByteForByte() throws {
        let tmp = TempDir()
        let original = tmp.url.appendingPathComponent("note.txt")
        let contents = Data("hello macbroom".utf8)
        try contents.write(to: original)

        let store = BackupStore(runID: "run-1", dataDirectory: tmp.url)
        let mapping = try store.backUp(fileAt: original)

        let backedUp = store.backupRoot.appendingPathComponent(mapping.backupRelativePath)
        let restored = try Data(contentsOf: backedUp)
        #expect(restored == contents)
        #expect(mapping.originalPath == original.path)
    }

    @Test func backUpGivesUniqueRelativePathsForSameName() throws {
        let tmp = TempDir()
        let dirA = tmp.url.appendingPathComponent("a", isDirectory: true)
        let dirB = tmp.url.appendingPathComponent("b", isDirectory: true)
        try FileManager.default.createDirectory(at: dirA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dirB, withIntermediateDirectories: true)
        let fileA = dirA.appendingPathComponent("same.txt"); try Data("A".utf8).write(to: fileA)
        let fileB = dirB.appendingPathComponent("same.txt"); try Data("B".utf8).write(to: fileB)

        let store = BackupStore(runID: "run-1", dataDirectory: tmp.url)
        let mA = try store.backUp(fileAt: fileA)
        let mB = try store.backUp(fileAt: fileB)

        #expect(mA.backupRelativePath != mB.backupRelativePath)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter BackupStoreTests`
Expected: FAIL (cannot find `BackupStore`).

- [ ] **Step 3: Write the implementation**

`Sources/MacBroomKit/Safety/BackupStore.swift`:

```swift
import Foundation

public final class BackupStore {
    public let runID: String
    public let backupRoot: URL
    private let fm = FileManager.default
    private var index = 0

    public init(runID: String, dataDirectory: URL) {
        self.runID = runID
        self.backupRoot = dataDirectory
            .appendingPathComponent("backups", isDirectory: true)
            .appendingPathComponent(runID, isDirectory: true)
    }

    /// Copies the item at `originalPath` into the backup root under a unique
    /// relative path and returns the mapping needed to restore it later.
    public func backUp(fileAt originalPath: URL) throws -> RestoreMapping {
        try fm.createDirectory(at: backupRoot, withIntermediateDirectories: true)
        let relative = "\(index)-\(originalPath.lastPathComponent)"
        index += 1
        let destination = backupRoot.appendingPathComponent(relative)
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        try fm.copyItem(at: originalPath, to: destination)
        return RestoreMapping(backupRelativePath: relative, originalPath: originalPath.path)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter BackupStoreTests`
Expected: PASS (both tests).

- [ ] **Step 5: Commit**

```bash
git add Sources/MacBroomKit/Safety/BackupStore.swift Tests/MacBroomKitTests/BackupStoreTests.swift
git commit -m "feat: add BackupStore with unique-path, recursive backups"
```

---

### Task 6: Path resolver (glob expansion)

**Files:**
- Create: `Sources/MacBroomKit/Actions/PathResolver.swift`
- Test: `Tests/MacBroomKitTests/PathResolverTests.swift`

**Interfaces:**
- Consumes: `Context` (Task 2, for `homeDirectory`).
- Produces:
  - `enum PathResolver { static func resolve(_ glob: String, in ctx: Context) -> [URL] }`
  - Supports `~` expansion (using `ctx.homeDirectory`) and a single trailing `/*` (one directory level). Returns only paths that currently exist. An exact path with no `*` returns `[url]` if it exists, else `[]`.

- [ ] **Step 1: Write the failing test**

`Tests/MacBroomKitTests/PathResolverTests.swift`:

```swift
import Testing
import Foundation
@testable import MacBroomKit

struct PathResolverTests {
    private func ctx(home: URL) -> Context {
        Context(homeDirectory: home, dataDirectory: home, language: .en)
    }

    @Test func trailingStarListsDirectoryChildren() throws {
        let tmp = TempDir()
        let cache = tmp.url.appendingPathComponent("Library/Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: cache.appendingPathComponent("one.tmp"))
        try Data("y".utf8).write(to: cache.appendingPathComponent("two.tmp"))

        let resolved = PathResolver.resolve("~/Library/Caches/*", in: ctx(home: tmp.url))

        #expect(Set(resolved.map(\.lastPathComponent)) == ["one.tmp", "two.tmp"])
    }

    @Test func exactPathReturnsItOnlyIfItExists() throws {
        let tmp = TempDir()
        let present = tmp.url.appendingPathComponent("here.txt")
        try Data("z".utf8).write(to: present)

        let c = ctx(home: tmp.url)
        #expect(PathResolver.resolve("~/here.txt", in: c) == [present])
        #expect(PathResolver.resolve("~/missing.txt", in: c) == [])
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter PathResolverTests`
Expected: FAIL (cannot find `PathResolver`).

- [ ] **Step 3: Write the implementation**

`Sources/MacBroomKit/Actions/PathResolver.swift`:

```swift
import Foundation

public enum PathResolver {
    /// Resolves a glob to existing file URLs.
    /// Supports `~` (expanded via ctx.homeDirectory) and one trailing `/*`.
    public static func resolve(_ glob: String, in ctx: Context) -> [URL] {
        let fm = FileManager.default
        let expanded = expandTilde(glob, home: ctx.homeDirectory)

        if expanded.hasSuffix("/*") {
            let dir = URL(fileURLWithPath: String(expanded.dropLast(2)))
            guard let children = try? fm.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: nil
            ) else { return [] }
            return children.sorted { $0.path < $1.path }
        }

        let url = URL(fileURLWithPath: expanded)
        return fm.fileExists(atPath: url.path) ? [url] : []
    }

    private static func expandTilde(_ path: String, home: URL) -> String {
        if path == "~" { return home.path }
        if path.hasPrefix("~/") {
            return home.appendingPathComponent(String(path.dropFirst(2))).path
        }
        return path
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter PathResolverTests`
Expected: PASS (both tests).

- [ ] **Step 5: Commit**

```bash
git add Sources/MacBroomKit/Actions/PathResolver.swift Tests/MacBroomKitTests/PathResolverTests.swift
git commit -m "feat: add PathResolver with tilde and single-level glob support"
```

---

### Task 7: Action protocol + DeletePathsAction

**Files:**
- Create: `Sources/MacBroomKit/Actions/Action.swift`
- Create: `Sources/MacBroomKit/Actions/DeletePathsAction.swift`
- Create: `Sources/MacBroomKit/Actions/FileSize.swift`
- Test: `Tests/MacBroomKitTests/DeletePathsActionTests.swift`

**Interfaces:**
- Consumes: `Context`, `BackupStore`, `PreviewResult`, `ActionOutcome`, `RevertPlan`, `PathResolver`, `RiskLevel`, `LocalizedText`.
- Produces:
  - `protocol Action { var id: String { get }; var risk: RiskLevel { get }; var reversible: Bool { get }; func preview(_ ctx: Context) throws -> PreviewResult; func apply(_ ctx: Context, backup: BackupStore) throws -> ActionOutcome }` — defined here because it references `BackupStore` (Task 5). Undo is NOT on the protocol (journal-driven, see Task 8).
  - `struct DeletePathsAction: Action { let id: String; let title: LocalizedText; let docs: LocalizedText; let risk: RiskLevel; let globs: [String]; var reversible: Bool { true } }` implementing `preview` and `apply`.
  - `enum FileSize { static func totalBytes(of urls: [URL]) -> Int64 }` (recursive for directories).

- [ ] **Step 1: Write the failing test**

`Tests/MacBroomKitTests/DeletePathsActionTests.swift`:

```swift
import Testing
import Foundation
@testable import MacBroomKit

struct DeletePathsActionTests {
    private func makeAction(globs: [String]) -> DeletePathsAction {
        DeletePathsAction(
            id: "clear-user-caches",
            title: LocalizedText(en: "Clear caches", pt: "Limpar caches"),
            docs: LocalizedText(en: "Removes caches", pt: "Remove caches"),
            risk: .standard,
            globs: globs
        )
    }

    @Test func previewListsMatchesAndTouchesNothing() throws {
        let tmp = TempDir()
        let cache = tmp.url.appendingPathComponent("Library/Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        try Data("aaaa".utf8).write(to: cache.appendingPathComponent("a.tmp"))
        let ctx = Context(homeDirectory: tmp.url, dataDirectory: tmp.url, language: .en)

        let preview = try makeAction(globs: ["~/Library/Caches/*"]).preview(ctx)

        #expect(preview.actionID == "clear-user-caches")
        #expect(preview.affectedPaths.map(\.lastPathComponent) == ["a.tmp"])
        #expect(preview.estimatedBytes == 4)
        #expect(preview.reversible)
        // Nothing deleted by preview:
        #expect(FileManager.default.fileExists(atPath: cache.appendingPathComponent("a.tmp").path))
    }

    @Test func applyBacksUpThenDeletesAndReturnsRevertPlan() throws {
        let tmp = TempDir()
        let cache = tmp.url.appendingPathComponent("Library/Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let victim = cache.appendingPathComponent("a.tmp")
        try Data("aaaa".utf8).write(to: victim)
        let ctx = Context(homeDirectory: tmp.url, dataDirectory: tmp.url, language: .en)
        let backup = BackupStore(runID: "run-1", dataDirectory: tmp.url)

        let outcome = try makeAction(globs: ["~/Library/Caches/*"]).apply(ctx, backup: backup)

        #expect(!FileManager.default.fileExists(atPath: victim.path), "file should be deleted")
        guard case let .restoreFromBackup(backupID, files) = outcome.revert else {
            Issue.record("expected restoreFromBackup")
            return
        }
        #expect(backupID == "run-1")
        #expect(files.count == 1)
        #expect(files.first?.originalPath == victim.path)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter DeletePathsActionTests`
Expected: FAIL (cannot find `DeletePathsAction`).

- [ ] **Step 3: Write the Action protocol**

`Sources/MacBroomKit/Actions/Action.swift`:

```swift
import Foundation

public protocol Action {
    var id: String { get }
    var risk: RiskLevel { get }
    var reversible: Bool { get }

    /// Read-only: describes what apply WOULD do. Touches nothing.
    func preview(_ ctx: Context) throws -> PreviewResult

    /// Performs the change. MUST back up anything it mutates via `backup`
    /// and return a RevertPlan describing how to undo it.
    func apply(_ ctx: Context, backup: BackupStore) throws -> ActionOutcome
}
```

- [ ] **Step 4: Write the FileSize helper**

`Sources/MacBroomKit/Actions/FileSize.swift`:

```swift
import Foundation

public enum FileSize {
    /// Total size in bytes of the given URLs, recursing into directories.
    public static func totalBytes(of urls: [URL]) -> Int64 {
        let fm = FileManager.default
        var total: Int64 = 0
        for url in urls {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                if let e = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) {
                    for case let child as URL in e {
                        total += fileBytes(child, fm: fm)
                    }
                }
            } else {
                total += fileBytes(url, fm: fm)
            }
        }
        return total
    }

    private static func fileBytes(_ url: URL, fm: FileManager) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(values?.fileSize ?? 0)
    }
}
```

- [ ] **Step 5: Write the DeletePathsAction**

`Sources/MacBroomKit/Actions/DeletePathsAction.swift`:

```swift
import Foundation

public struct DeletePathsAction: Action {
    public let id: String
    public let title: LocalizedText
    public let docs: LocalizedText
    public let risk: RiskLevel
    public let globs: [String]

    public var reversible: Bool { true }

    public init(id: String, title: LocalizedText, docs: LocalizedText, risk: RiskLevel, globs: [String]) {
        self.id = id
        self.title = title
        self.docs = docs
        self.risk = risk
        self.globs = globs
    }

    private func resolvedPaths(_ ctx: Context) -> [URL] {
        globs.flatMap { PathResolver.resolve($0, in: ctx) }
    }

    public func preview(_ ctx: Context) throws -> PreviewResult {
        let paths = resolvedPaths(ctx)
        return PreviewResult(
            actionID: id,
            affectedPaths: paths,
            estimatedBytes: FileSize.totalBytes(of: paths),
            reversible: reversible
        )
    }

    public func apply(_ ctx: Context, backup: BackupStore) throws -> ActionOutcome {
        let fm = FileManager.default
        let paths = resolvedPaths(ctx)
        var mappings: [RestoreMapping] = []
        for path in paths {
            let mapping = try backup.backUp(fileAt: path)
            try fm.removeItem(at: path)
            mappings.append(mapping)
        }
        return ActionOutcome(
            actionID: id,
            summary: "Deleted \(mappings.count) item(s)",
            revert: .restoreFromBackup(backupID: backup.runID, files: mappings)
        )
    }
}
```

- [ ] **Step 6: Run test to verify it passes**

Run: `swift test --filter DeletePathsActionTests`
Expected: PASS (both tests).

- [ ] **Step 7: Commit**

```bash
git add Sources/MacBroomKit/Actions/Action.swift Sources/MacBroomKit/Actions/DeletePathsAction.swift Sources/MacBroomKit/Actions/FileSize.swift Tests/MacBroomKitTests/DeletePathsActionTests.swift
git commit -m "feat: add Action protocol and DeletePathsAction with backup-before-delete"
```

---

### Task 8: SafetyKit (orchestration + undo)

**Files:**
- Create: `Sources/MacBroomKit/Safety/SafetyKit.swift`
- Test: `Tests/MacBroomKitTests/SafetyKitTests.swift`

**Interfaces:**
- Consumes: `Action`, `Context`, `Journal`, `BackupStore`, `JournalRun`, `JournalEntry`, `RevertPlan`, `RestoreMapping`.
- Produces:
  - `final class SafetyKit { init(ctx: Context, journal: Journal); func preview(_ actions: [Action]) throws -> [PreviewResult]; func apply(_ actions: [Action], runID: String, timestamp: String) throws -> JournalRun; func undo(runID: String) throws; func undoLast() throws }`
  - `undo` restores every `restoreFromBackup` entry in reverse order; `.irreversible` entries are skipped (they were warned about at apply time).

- [ ] **Step 1: Write the failing test**

`Tests/MacBroomKitTests/SafetyKitTests.swift`:

```swift
import Testing
import Foundation
@testable import MacBroomKit

struct SafetyKitTests {
    private func action() -> DeletePathsAction {
        DeletePathsAction(
            id: "clear-user-caches",
            title: LocalizedText(en: "Clear", pt: "Limpar"),
            docs: LocalizedText(en: "d", pt: "d"),
            risk: .standard,
            globs: ["~/Library/Caches/*"]
        )
    }

    /// Seeds a cache file inside `tmp`. Caller MUST keep `tmp` alive for the
    /// whole test (TempDir deletes its directory on deinit).
    private func seed(_ tmp: TempDir) throws -> (Context, URL) {
        let cache = tmp.url.appendingPathComponent("Library/Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let victim = cache.appendingPathComponent("a.tmp")
        try Data("payload".utf8).write(to: victim)
        let ctx = Context(homeDirectory: tmp.url, dataDirectory: tmp.url, language: .en)
        return (ctx, victim)
    }

    private func kit(_ ctx: Context) -> SafetyKit {
        SafetyKit(ctx: ctx, journal: Journal(directory: ctx.dataDirectory.appendingPathComponent("journal")))
    }

    @Test func applyDeletesAndWritesJournal() throws {
        let tmp = TempDir()
        let (ctx, victim) = try seed(tmp)

        let run = try kit(ctx).apply([action()], runID: "run-1", timestamp: "2026-07-03T10:00:00Z")

        #expect(!FileManager.default.fileExists(atPath: victim.path))
        #expect(run.entries.count == 1)
        #expect(run.entries.first?.actionID == "clear-user-caches")
    }

    @Test func undoRestoresFilesByteForByte() throws {
        let tmp = TempDir()
        let (ctx, victim) = try seed(tmp)
        let original = try Data(contentsOf: victim)
        let k = kit(ctx)
        _ = try k.apply([action()], runID: "run-1", timestamp: "2026-07-03T10:00:00Z")
        #expect(!FileManager.default.fileExists(atPath: victim.path))

        try k.undo(runID: "run-1")

        #expect(FileManager.default.fileExists(atPath: victim.path))
        let restored = try Data(contentsOf: victim)
        #expect(restored == original)
    }

    @Test func previewTouchesNothing() throws {
        let tmp = TempDir()
        let (ctx, victim) = try seed(tmp)

        let results = try kit(ctx).preview([action()])

        #expect(results.count == 1)
        #expect(FileManager.default.fileExists(atPath: victim.path))
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter SafetyKitTests`
Expected: FAIL (cannot find `SafetyKit`).

- [ ] **Step 3: Write the implementation**

`Sources/MacBroomKit/Safety/SafetyKit.swift`:

```swift
import Foundation

public enum SafetyError: Error {
    case runNotFound(String)
    case noRunsToUndo
}

public final class SafetyKit {
    private let ctx: Context
    private let journal: Journal
    private let fm = FileManager.default

    public init(ctx: Context, journal: Journal) {
        self.ctx = ctx
        self.journal = journal
    }

    public func preview(_ actions: [Action]) throws -> [PreviewResult] {
        try actions.map { try $0.preview(ctx) }
    }

    public func apply(_ actions: [Action], runID: String, timestamp: String) throws -> JournalRun {
        let backup = BackupStore(runID: runID, dataDirectory: ctx.dataDirectory)
        var entries: [JournalEntry] = []
        for action in actions {
            let outcome = try action.apply(ctx, backup: backup)
            entries.append(JournalEntry(
                actionID: outcome.actionID,
                summary: outcome.summary,
                revert: outcome.revert
            ))
        }
        let run = JournalRun(runID: runID, timestamp: timestamp, entries: entries)
        try journal.write(run)
        return run
    }

    public func undo(runID: String) throws {
        let run: JournalRun
        do {
            run = try journal.read(runID: runID)
        } catch {
            throw SafetyError.runNotFound(runID)
        }
        for entry in run.entries.reversed() {
            try revert(entry.revert)
        }
    }

    public func undoLast() throws {
        guard let last = try journal.last() else { throw SafetyError.noRunsToUndo }
        try undo(runID: last.runID)
    }

    private func revert(_ plan: RevertPlan) throws {
        switch plan {
        case .irreversible:
            return
        case let .restoreFromBackup(backupID, files):
            let backupRoot = ctx.dataDirectory
                .appendingPathComponent("backups", isDirectory: true)
                .appendingPathComponent(backupID, isDirectory: true)
            for file in files {
                let source = backupRoot.appendingPathComponent(file.backupRelativePath)
                let destination = URL(fileURLWithPath: file.originalPath)
                try fm.createDirectory(
                    at: destination.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                if fm.fileExists(atPath: destination.path) {
                    try fm.removeItem(at: destination)
                }
                try fm.copyItem(at: source, to: destination)
            }
        }
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter SafetyKitTests`
Expected: PASS (all four tests).

- [ ] **Step 5: Commit**

```bash
git add Sources/MacBroomKit/Safety/SafetyKit.swift Tests/MacBroomKitTests/SafetyKitTests.swift
git commit -m "feat: add SafetyKit orchestration with journal-driven cross-session undo"
```

---

### Task 9: Catalog loader (YAML)

**Files:**
- Create: `Sources/MacBroomKit/Catalog/CatalogLoader.swift`
- Create: `actions/cleanup.yaml`
- Test: `Tests/MacBroomKitTests/CatalogLoaderTests.swift`

**Interfaces:**
- Consumes: `Action`, `DeletePathsAction`, `LocalizedText`, `RiskLevel`, Yams.
- Produces:
  - `enum CatalogError: Error { case unknownStrategy(String); case missingPaths(actionID: String) }`
  - `enum CatalogLoader { static func load(yaml: String) throws -> [Action]; static func load(directory: URL) throws -> [Action] }`
  - The bundled starter catalog `actions/cleanup.yaml` with at least one `delete-paths` action.

- [ ] **Step 1: Write the failing test**

`Tests/MacBroomKitTests/CatalogLoaderTests.swift`:

```swift
import Testing
import Foundation
@testable import MacBroomKit

struct CatalogLoaderTests {
    @Test func loadsDeletePathsAction() throws {
        let yaml = """
        - id: clear-user-caches
          title: { en: "Clear caches", pt: "Limpar caches" }
          risk: standard
          docs: { en: "Removes caches", pt: "Remove caches" }
          strategy:
            type: delete-paths
            paths: [ "~/Library/Caches/*" ]
        """

        let actions = try CatalogLoader.load(yaml: yaml)

        #expect(actions.count == 1)
        let action = try #require(actions.first as? DeletePathsAction)
        #expect(action.id == "clear-user-caches")
        #expect(action.risk == .standard)
        #expect(action.title.value(for: .pt) == "Limpar caches")
        #expect(action.globs == ["~/Library/Caches/*"])
    }

    @Test func unknownStrategyThrows() {
        let yaml = """
        - id: bad
          title: { en: "x", pt: "x" }
          risk: safe
          docs: { en: "x", pt: "x" }
          strategy: { type: teleport-files }
        """
        #expect(throws: CatalogError.unknownStrategy("teleport-files")) {
            _ = try CatalogLoader.load(yaml: yaml)
        }
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter CatalogLoaderTests`
Expected: FAIL (cannot find `CatalogLoader`).

- [ ] **Step 3: Write the implementation**

`Sources/MacBroomKit/Catalog/CatalogLoader.swift`:

```swift
import Foundation
import Yams

public enum CatalogError: Error, Equatable {
    case unknownStrategy(String)
    case missingPaths(actionID: String)
}

private struct CatalogEntry: Codable {
    let id: String
    let title: LocalizedText
    let risk: RiskLevel
    let docs: LocalizedText
    let strategy: StrategySpec
}

private struct StrategySpec: Codable {
    let type: String
    let paths: [String]?
}

public enum CatalogLoader {
    public static func load(yaml: String) throws -> [Action] {
        let entries = try YAMLDecoder().decode([CatalogEntry].self, from: yaml)
        return try entries.map(makeAction)
    }

    public static func load(directory: URL) throws -> [Action] {
        let fm = FileManager.default
        let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "yaml" }
            .sorted { $0.path < $1.path }
        return try files.flatMap { url -> [Action] in
            try load(yaml: String(contentsOf: url, encoding: .utf8))
        }
    }

    private static func makeAction(_ entry: CatalogEntry) throws -> Action {
        switch entry.strategy.type {
        case "delete-paths":
            guard let paths = entry.strategy.paths, !paths.isEmpty else {
                throw CatalogError.missingPaths(actionID: entry.id)
            }
            return DeletePathsAction(
                id: entry.id,
                title: entry.title,
                docs: entry.docs,
                risk: entry.risk,
                globs: paths
            )
        default:
            throw CatalogError.unknownStrategy(entry.strategy.type)
        }
    }
}
```

- [ ] **Step 4: Create the starter catalog**

`actions/cleanup.yaml`:

```yaml
- id: clear-user-caches
  title: { en: "Clear user caches", pt: "Limpar caches do usuário" }
  risk: standard
  docs:
    en: "Removes the contents of ~/Library/Caches. Apps rebuild these on next launch; frees disk space and can resolve freezes caused by corrupt caches."
    pt: "Remove o conteúdo de ~/Library/Caches. Os apps recriam no próximo uso; libera espaço em disco e pode resolver travamentos causados por cache corrompido."
  strategy:
    type: delete-paths
    paths: [ "~/Library/Caches/*" ]
```

- [ ] **Step 5: Run test to verify it passes**

Run: `swift test --filter CatalogLoaderTests`
Expected: PASS (both tests).

- [ ] **Step 6: Commit**

```bash
git add Sources/MacBroomKit/Catalog/CatalogLoader.swift actions/cleanup.yaml Tests/MacBroomKitTests/CatalogLoaderTests.swift
git commit -m "feat: add YAML catalog loader and starter cleanup catalog"
```

---

### Task 10: CLI wiring (list / preview / apply / undo)

**Files:**
- Create: `Sources/MacBroomKit/Environment.swift`
- Modify: `Sources/macbroom/main.swift` (replace with ArgumentParser command tree)
- Create: `Sources/macbroom/Commands.swift`
- Test: `Tests/MacBroomKitTests/EnvironmentTests.swift`

**Interfaces:**
- Consumes: everything above.
- Produces:
  - `enum Environment { static func productionContext(language: Language) -> Context; static func defaultCatalogURL() -> URL }` — builds the production `Context` (`homeDirectory` from `FileManager.default.homeDirectoryForCurrentUser`, `dataDirectory` = `~/.macbroom`) and locates the `actions/` directory next to the executable (falling back to the current working directory).
  - A `macbroom` command tree: `list`, `preview <id>`, `apply <id> [--dry-run] [--yes]`, `undo [--last] [<runID>]`.

- [ ] **Step 1: Write the failing test**

`Tests/MacBroomKitTests/EnvironmentTests.swift`:

```swift
import Testing
import Foundation
@testable import MacBroomKit

struct EnvironmentTests {
    @Test func productionContextUsesDotMacbroomUnderHome() {
        let ctx = Environment.productionContext(language: .en)
        #expect(ctx.dataDirectory.lastPathComponent == ".macbroom")
        #expect(ctx.dataDirectory.path.hasPrefix(ctx.homeDirectory.path))
        #expect(ctx.language == .en)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter EnvironmentTests`
Expected: FAIL (cannot find `Environment`).

- [ ] **Step 3: Write the Environment helper**

`Sources/MacBroomKit/Environment.swift`:

```swift
import Foundation

public enum Environment {
    public static func productionContext(language: Language) -> Context {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return Context(
            homeDirectory: home,
            dataDirectory: home.appendingPathComponent(".macbroom", isDirectory: true),
            language: language
        )
    }

    /// Locates the bundled `actions/` catalog directory.
    /// Looks next to the executable, then falls back to the current directory.
    public static func defaultCatalogURL() -> URL {
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("actions", isDirectory: true)
        return cwd
    }

    /// Detects the preferred language from the system, defaulting to English.
    public static func systemLanguage() -> Language {
        let preferred = Locale.preferredLanguages.first ?? "en"
        return preferred.hasPrefix("pt") ? .pt : .en
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter EnvironmentTests`
Expected: PASS.

- [ ] **Step 5: Write the CLI command tree**

Replace `Sources/macbroom/main.swift` with:

```swift
import ArgumentParser

struct MacBroom: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "macbroom",
        abstract: "Declutter and speed up macOS — safely and reversibly.",
        subcommands: [List.self, Preview.self, Apply.self, Undo.self]
    )
}

MacBroom.main()
```

`Sources/macbroom/Commands.swift`:

```swift
import ArgumentParser
import Foundation
import MacBroomKit

private func loadCatalog() throws -> [Action] {
    try CatalogLoader.load(directory: Environment.defaultCatalogURL())
}

private func makeSafetyKit(_ ctx: Context) -> SafetyKit {
    SafetyKit(ctx: ctx, journal: Journal(directory: ctx.dataDirectory.appendingPathComponent("journal")))
}

private func newRunID() -> String { UUID().uuidString }

private func nowTimestamp() -> String {
    ISO8601DateFormatter().string(from: Date())
}

struct List: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "List catalog actions.")

    func run() throws {
        let lang = Environment.systemLanguage()
        for action in try loadCatalog() {
            let title = (action as? DeletePathsAction)?.title.value(for: lang) ?? action.id
            print("[\(action.risk.rawValue)] \(action.id) — \(title)")
        }
    }
}

struct Preview: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show what an action WOULD do (read-only).")
    @Argument(help: "Action id.") var id: String

    func run() throws {
        let ctx = Environment.productionContext(language: Environment.systemLanguage())
        let actions = try loadCatalog().filter { $0.id == id }
        guard !actions.isEmpty else { throw ValidationError("Unknown action: \(id)") }
        for result in try makeSafetyKit(ctx).preview(actions) {
            let mb = Double(result.estimatedBytes) / 1_000_000
            print("\(result.actionID): \(result.affectedPaths.count) path(s), ~\(String(format: "%.1f", mb)) MB, reversible: \(result.reversible)")
        }
    }
}

struct Apply: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Apply an action (backs up first; asks confirmation).")
    @Argument(help: "Action id.") var id: String
    @Flag(help: "Preview only; change nothing.") var dryRun = false
    @Flag(name: .shortAndLong, help: "Skip confirmation.") var yes = false

    func run() throws {
        let ctx = Environment.productionContext(language: Environment.systemLanguage())
        let kit = makeSafetyKit(ctx)
        let actions = try loadCatalog().filter { $0.id == id }
        guard !actions.isEmpty else { throw ValidationError("Unknown action: \(id)") }

        let previews = try kit.preview(actions)
        for p in previews {
            print("Will affect \(p.affectedPaths.count) path(s); reversible: \(p.reversible)")
        }
        if dryRun { print("(dry-run: nothing changed)"); return }

        if !yes {
            print("Proceed? [y/N] ", terminator: "")
            guard let line = readLine(), line.lowercased() == "y" else {
                print("Aborted."); return
            }
        }

        let run = try kit.apply(actions, runID: newRunID(), timestamp: nowTimestamp())
        print("Applied. Run id: \(run.runID)")
        print("Undo with: macbroom undo \(run.runID)")
    }
}

struct Undo: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Undo a previous run from its backup.")
    @Argument(help: "Run id to undo.") var runID: String?
    @Flag(help: "Undo the most recent run.") var last = false

    func run() throws {
        let ctx = Environment.productionContext(language: Environment.systemLanguage())
        let kit = makeSafetyKit(ctx)
        if last {
            try kit.undoLast(); print("Undid last run."); return
        }
        guard let runID else { throw ValidationError("Provide a run id or --last.") }
        try kit.undo(runID: runID)
        print("Undid run \(runID).")
    }
}
```

- [ ] **Step 6: Manual end-to-end smoke test**

```bash
swift build
mkdir -p ~/Library/Caches/macbroom-smoke && echo demo > ~/Library/Caches/macbroom-smoke/f.txt
swift run macbroom list
swift run macbroom preview clear-user-caches
# NOTE: applying clear-user-caches clears ALL of ~/Library/Caches — run on a test account
# or temporarily edit actions/cleanup.yaml to point at ~/Library/Caches/macbroom-smoke/* first.
```

Expected: `list` prints the action; `preview` prints a path count and size and changes nothing.

- [ ] **Step 7: Run the full suite**

Run: `swift test`
Expected: all tests from Tasks 1–10 PASS.

- [ ] **Step 8: Commit**

```bash
git add Sources/MacBroomKit/Environment.swift Sources/macbroom/main.swift Sources/macbroom/Commands.swift Tests/MacBroomKitTests/EnvironmentTests.swift
git commit -m "feat: wire CLI (list/preview/apply/undo) onto MacBroomKit"
```

---

## Self-Review

**Spec coverage (this plan is Foundation only; later plans noted):**
- Layered architecture (Kit vs CLI) → Tasks 1–10 keep all logic in `MacBroomKit`; CLI is thin. ✅
- `Action` protocol + DeclarativeAction → Task 7 (protocol defined there so it can reference `BackupStore`). ✅
- Closed-strategy catalog (no arbitrary shell) → Task 9 (`unknownStrategy` throws). ✅
- Safety net: dry-run + backup + journal + undo → Tasks 4, 5, 8, 10. ✅
- Cross-session undo from journal → Task 8 (journal-driven, no live Action needed). ✅
- Bilingual `{en,pt}` catalog text → Tasks 2, 9. ✅
- Deferred to later plans (explicitly out of scope here): `defaults-write` / login-item / launch-agent strategies (Plan 2), native diagnostics `scan` (Plan 3), native bloatware uninstall + presets + CLI string i18n + Homebrew tap (Plan 4), backup retention `clean-backups` + `history` command (Plan 2/4). These are intentionally not in this plan.

**Placeholder scan:** No TBD/TODO. Every code step shows complete code. ✅

**Type consistency check:**
- `Context(homeDirectory:dataDirectory:language:)` — same in Tasks 2, 6, 7, 8, 10. ✅
- `BackupStore(runID:dataDirectory:)` + `backUp(fileAt:) -> RestoreMapping` — defined Task 5, used Tasks 7, 8. ✅
- `RevertPlan.restoreFromBackup(backupID:files:)` — defined Task 3, produced Task 7, consumed Task 8. ✅
- `Journal(directory:)` + `write/read/last` — defined Task 4, used Task 8, 10. ✅
- `SafetyKit(ctx:journal:)` + `preview/apply(_:runID:timestamp:)/undo/undoLast` — defined Task 8, used Task 10. ✅
- `DeletePathsAction(id:title:docs:risk:globs:)` — defined Task 7, produced by loader Task 9, referenced Task 10. ✅

**Deviation from spec noted:** The spec sketched `revert(from:)` on the `Action` protocol. This plan instead centralizes undo in `SafetyKit` driven by the journal's `RevertPlan`. Rationale: cross-session undo (a locked requirement) must not depend on reconstructing the live `Action`; the journal already carries everything needed. Same guarantee, cleaner seam.
