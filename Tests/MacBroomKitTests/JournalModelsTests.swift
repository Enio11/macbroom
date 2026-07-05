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
