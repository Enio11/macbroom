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
