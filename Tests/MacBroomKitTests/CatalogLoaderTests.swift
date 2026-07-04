import Testing
import Foundation
@testable import MacBroomKit

struct CatalogLoaderTests {
    @Test func loadsDeletePathsAction() throws {
        let yaml = """
        - id: clear-user-caches
          title: { en: "Clear caches", pt: "Limpar caches" }
          risk: standard
          docs: { en: "Removes caches", pt: "Remove caches" }
          strategy:
            type: delete-paths
            paths: [ "~/Library/Caches/*" ]
        """

        let actions = try CatalogLoader.load(yaml: yaml)

        #expect(actions.count == 1)
        let action = try #require(actions.first as? DeletePathsAction)
        #expect(action.id == "clear-user-caches")
        #expect(action.risk == .standard)
        #expect(action.title.value(for: .pt) == "Limpar caches")
        #expect(action.globs == ["~/Library/Caches/*"])
    }

    @Test func unknownStrategyThrows() {
        let yaml = """
        - id: bad
          title: { en: "x", pt: "x" }
          risk: safe
          docs: { en: "x", pt: "x" }
          strategy: { type: teleport-files }
        """
        #expect(throws: CatalogError.unknownStrategy("teleport-files")) {
            _ = try CatalogLoader.load(yaml: yaml)
        }
    }
}
