import Foundation

public enum BackupError: Error, Equatable {
    /// A backup destination already exists — refusing to overwrite an existing
    /// backup. Indicates a reused runID or more than one BackupStore per run.
    case destinationExists(String)
}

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

    /// Copies the item at `originalPath` (file or directory, recursively) into
    /// the backup root under a unique relative path, leaving the original in
    /// place, and returns the mapping needed to restore it later.
    /// Throws `BackupError.destinationExists` rather than overwriting an
    /// existing backup — protecting earlier backups of the same run.
    public func backUp(fileAt originalPath: URL) throws -> RestoreMapping {
        try fm.createDirectory(at: backupRoot, withIntermediateDirectories: true)
        let relative = "\(index)-\(originalPath.lastPathComponent)"
        index += 1
        let destination = backupRoot.appendingPathComponent(relative)
        guard !fm.fileExists(atPath: destination.path) else {
            throw BackupError.destinationExists(relative)
        }
        try fm.copyItem(at: originalPath, to: destination)
        return RestoreMapping(backupRelativePath: relative, originalPath: originalPath.path)
    }
}
