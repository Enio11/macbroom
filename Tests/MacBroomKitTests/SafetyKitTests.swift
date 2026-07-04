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
