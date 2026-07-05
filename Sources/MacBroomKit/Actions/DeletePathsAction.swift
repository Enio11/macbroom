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
        do {
            for path in paths {
                let mapping = try backup.backUp(fileAt: path)
                try fm.removeItem(at: path)
                mappings.append(mapping)
            }
        } catch {
            // Preserve undo-ability of everything already deleted: surface the
            // completed mappings so the orchestrator can journal them.
            throw ActionExecutionError.partial(actionID: id, completed: mappings, underlying: error)
        }
        return ActionOutcome(
            actionID: id,
            summary: "Deleted \(mappings.count) item(s)",
            revert: .restoreFromBackup(backupID: backup.runID, files: mappings)
        )
    }
}
