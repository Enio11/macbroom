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
        do {
            for action in actions {
                let outcome = try action.apply(ctx, backup: backup)
                entries.append(JournalEntry(
                    actionID: outcome.actionID,
                    summary: outcome.summary,
                    revert: outcome.revert
                ))
            }
        } catch {
            // An action failed mid-run. Actions that already completed are
            // already in `entries`. If the FAILING action made partial progress
            // (deleted+backed-up some files before throwing), journal those too
            // so nothing deleted is left unrecoverable. Then surface the error.
            if case let ActionExecutionError.partial(actionID, completed, _) = error, !completed.isEmpty {
                entries.append(JournalEntry(
                    actionID: actionID,
                    summary: "Partially applied \(completed.count) item(s) before failing",
                    revert: .restoreFromBackup(backupID: runID, files: completed)
                ))
            }
            let partial = JournalRun(runID: runID, timestamp: timestamp, entries: entries)
            try? journal.write(partial)
            throw error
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
            let backupRoot = BackupStore.rootURL(dataDirectory: ctx.dataDirectory, runID: backupID)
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
