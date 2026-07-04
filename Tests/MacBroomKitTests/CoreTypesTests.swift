import Testing
import Foundation
@testable import MacBroomKit

struct CoreTypesTests {
    @Test func localizedTextPicksLanguage() {
        let t = LocalizedText(en: "Clear caches", pt: "Limpar caches")
        #expect(t.value(for: .en) == "Clear caches")
        #expect(t.value(for: .pt) == "Limpar caches")
    }

    @Test func riskLevelDecodesFromString() throws {
        let decoded = try JSONDecoder().decode(RiskLevel.self, from: Data("\"standard\"".utf8))
        #expect(decoded == .standard)
    }
}
