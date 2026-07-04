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
