import Foundation

public final class Journal {
    private let directory: URL
    private let fm = FileManager.default

    public init(directory: URL) {
        self.directory = directory
    }

    private func fileURL(for runID: String) -> URL {
        directory.appendingPathComponent("\(runID).json")
    }

    public func write(_ run: JournalRun) throws {
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(run)
        try data.write(to: fileURL(for: run.runID), options: .atomic)
    }

    public func read(runID: String) throws -> JournalRun {
        let data = try Data(contentsOf: fileURL(for: runID))
        return try JSONDecoder().decode(JournalRun.self, from: data)
    }

    /// Run IDs sorted by their timestamp field, oldest first.
    public func runIDs() throws -> [String] {
        guard fm.fileExists(atPath: directory.path) else { return [] }
        let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
        let runs = try files.map { url -> JournalRun in
            try JSONDecoder().decode(JournalRun.self, from: Data(contentsOf: url))
        }
        return runs.sorted { $0.timestamp < $1.timestamp }.map(\.runID)
    }

    public func last() throws -> JournalRun? {
        guard let lastID = try runIDs().last else { return nil }
        return try read(runID: lastID)
    }
}
