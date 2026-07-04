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
