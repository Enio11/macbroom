import Foundation
import Yams

public enum CatalogError: Error, Equatable {
    case unknownStrategy(String)
    case missingPaths(actionID: String)
}

private struct CatalogEntry: Codable {
    let id: String
    let title: LocalizedText
    let risk: RiskLevel
    let docs: LocalizedText
    let strategy: StrategySpec
}

private struct StrategySpec: Codable {
    let type: String
    let paths: [String]?
}

public enum CatalogLoader {
    public static func load(yaml: String) throws -> [Action] {
        let entries = try YAMLDecoder().decode([CatalogEntry].self, from: yaml)
        return try entries.map(makeAction)
    }

    public static func load(directory: URL) throws -> [Action] {
        let fm = FileManager.default
        let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "yaml" }
            .sorted { $0.path < $1.path }
        return try files.flatMap { url -> [Action] in
            try load(yaml: String(contentsOf: url, encoding: .utf8))
        }
    }

    private static func makeAction(_ entry: CatalogEntry) throws -> Action {
        switch entry.strategy.type {
        case "delete-paths":
            guard let paths = entry.strategy.paths, !paths.isEmpty else {
                throw CatalogError.missingPaths(actionID: entry.id)
            }
            return DeletePathsAction(
                id: entry.id,
                title: entry.title,
                docs: entry.docs,
                risk: entry.risk,
                globs: paths
            )
        default:
            throw CatalogError.unknownStrategy(entry.strategy.type)
        }
    }
}
