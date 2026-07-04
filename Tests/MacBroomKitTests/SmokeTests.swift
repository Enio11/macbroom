import Testing
@testable import MacBroomKit

struct SmokeTests {
    @Test func versionIsReported() {
        #expect(MacBroomKit.version() == "0.1.0")
    }
}
