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
