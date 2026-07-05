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

    private struct IrreversibleAction: Action {
        let id = "irreversible"
        var risk: RiskLevel { .aggressive }
        var reversible: Bool { false }
        func preview(_ ctx: Context) throws -> PreviewResult {
            PreviewResult(actionID: id, affectedPaths: [], estimatedBytes: 0, reversible: false)
        }
        func apply(_ ctx: Context, backup: BackupStore) throws -> ActionOutcome {
            ActionOutcome(actionID: id, summary: "did irreversible thing", revert: .irreversible)
        }
    }

    private struct FailingAction: Action {
        let id = "failing"
        var risk: RiskLevel { .standard }
        var reversible: Bool { true }
        func preview(_ ctx: Context) throws -> PreviewResult {
            PreviewResult(actionID: id, affectedPaths: [], estimatedBytes: 0, reversible: true)
        }
        func apply(_ ctx: Context, backup: BackupStore) throws -> ActionOutcome {
            struct Boom: Error {}
            throw Boom()
        }
    }

    @Test func undoLastRevertsMostRecentRun() throws {
        let tmp = TempDir()
        let (ctx, victim) = try seed(tmp)
        let original = try Data(contentsOf: victim)
        let k = kit(ctx)
        _ = try k.apply([action()], runID: "run-1", timestamp: "2026-07-03T10:00:00Z")
        #expect(!FileManager.default.fileExists(atPath: victim.path))

        try k.undoLast()

        let restored = try Data(contentsOf: victim)
        #expect(restored == original)
    }

    @Test func undoUnknownRunThrows() throws {
        let tmp = TempDir()
        let ctx = Context(homeDirectory: tmp.url, dataDirectory: tmp.url, language: .en)
        let k = kit(ctx)
        #expect(throws: SafetyError.self) {
            try k.undo(runID: "does-not-exist")
        }
    }

    @Test func irreversibleEntryIsSkippedOnUndo() throws {
        let tmp = TempDir()
        let ctx = Context(homeDirectory: tmp.url, dataDirectory: tmp.url, language: .en)
        let k = kit(ctx)
        _ = try k.apply([IrreversibleAction()], runID: "run-1", timestamp: "2026-07-03T10:00:00Z")
        // Must not throw on an irreversible entry — undo skips it.
        try k.undo(runID: "run-1")
    }

    @Test func undoRestoresAllFilesFromMultiActionRun() throws {
        let tmp = TempDir()
        let fm = FileManager.default
        let caches = tmp.url.appendingPathComponent("Library/Caches", isDirectory: true)
        try fm.createDirectory(at: caches, withIntermediateDirectories: true)
        let a = caches.appendingPathComponent("a.tmp"); try Data("AAA".utf8).write(to: a)
        let logs = tmp.url.appendingPathComponent("Library/Logs", isDirectory: true)
        try fm.createDirectory(at: logs, withIntermediateDirectories: true)
        let b = logs.appendingPathComponent("b.log"); try Data("BBB".utf8).write(to: b)
        let ctx = Context(homeDirectory: tmp.url, dataDirectory: tmp.url, language: .en)
        let k = kit(ctx)
        let clearCaches = DeletePathsAction(id: "clear-caches", title: LocalizedText(en: "c", pt: "c"), docs: LocalizedText(en: "d", pt: "d"), risk: .standard, globs: ["~/Library/Caches/*"])
        let clearLogs = DeletePathsAction(id: "clear-logs", title: LocalizedText(en: "l", pt: "l"), docs: LocalizedText(en: "d", pt: "d"), risk: .standard, globs: ["~/Library/Logs/*"])

        _ = try k.apply([clearCaches, clearLogs], runID: "run-1", timestamp: "2026-07-03T10:00:00Z")
        #expect(!fm.fileExists(atPath: a.path))
        #expect(!fm.fileExists(atPath: b.path))

        try k.undo(runID: "run-1")

        let restoredA = try Data(contentsOf: a)
        let restoredB = try Data(contentsOf: b)
        #expect(restoredA == Data("AAA".utf8))
        #expect(restoredB == Data("BBB".utf8))
    }

    @Test func partialApplyFailureStillJournalsCompletedActionsAndIsUndoable() throws {
        let tmp = TempDir()
        let (ctx, victim) = try seed(tmp)
        let original = try Data(contentsOf: victim)
        let k = kit(ctx)

        // First action deletes the cache file; second action throws.
        #expect(throws: (any Error).self) {
            _ = try k.apply([action(), FailingAction()], runID: "run-1", timestamp: "2026-07-03T10:00:00Z")
        }
        #expect(!FileManager.default.fileExists(atPath: victim.path))

        // The completed first action was journaled despite the later failure,
        // so undo can still recover it.
        try k.undo(runID: "run-1")
        let restored = try Data(contentsOf: victim)
        #expect(restored == original)
    }

    private struct PartialThenFailAction: Action {
        let id = "partial-fail"
        var risk: RiskLevel { .standard }
        var reversible: Bool { true }
        func preview(_ ctx: Context) throws -> PreviewResult {
            PreviewResult(actionID: id, affectedPaths: [], estimatedBytes: 0, reversible: true)
        }
        func apply(_ ctx: Context, backup: BackupStore) throws -> ActionOutcome {
            struct Boom: Error {}
            // Back up + delete one real file, then fail — simulating a mid-loop throw.
            let victim = ctx.homeDirectory
                .appendingPathComponent("Library/Caches/partial.tmp")
            let mapping = try backup.backUp(fileAt: victim)
            try FileManager.default.removeItem(at: victim)
            throw ActionExecutionError.partial(actionID: id, completed: [mapping], underlying: Boom())
        }
    }

    @Test func partialActionFailureStillJournalsAndUndoRestores() throws {
        let tmp = TempDir()
        let fm = FileManager.default
        let caches = tmp.url.appendingPathComponent("Library/Caches", isDirectory: true)
        try fm.createDirectory(at: caches, withIntermediateDirectories: true)
        let victim = caches.appendingPathComponent("partial.tmp")
        try Data("half-done".utf8).write(to: victim)
        let ctx = Context(homeDirectory: tmp.url, dataDirectory: tmp.url, language: .en)
        let k = kit(ctx)

        #expect(throws: (any Error).self) {
            _ = try k.apply([PartialThenFailAction()], runID: "run-1", timestamp: "2026-07-03T10:00:00Z")
        }
        #expect(!fm.fileExists(atPath: victim.path))

        // The partial progress was journaled, so undo can recover the deleted file.
        try k.undo(runID: "run-1")
        let restored = try Data(contentsOf: victim)
        #expect(restored == Data("half-done".utf8))
    }
}
