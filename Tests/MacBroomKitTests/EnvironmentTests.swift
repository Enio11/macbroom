import Testing
import Foundation
@testable import MacBroomKit

struct EnvironmentTests {
    @Test func productionContextUsesDotMacbroomUnderHome() {
        let ctx = Environment.productionContext(language: .en)
        #expect(ctx.dataDirectory.lastPathComponent == ".macbroom")
        #expect(ctx.dataDirectory.path.hasPrefix(ctx.homeDirectory.path))
        #expect(ctx.language == .en)
    }
}
