import ArgumentParser
import Foundation
import MacBroomKit

private func loadCatalog() throws -> [Action] {
    try CatalogLoader.load(directory: Environment.defaultCatalogURL())
}

private func makeSafetyKit(_ ctx: Context) -> SafetyKit {
    SafetyKit(ctx: ctx, journal: Journal(directory: ctx.dataDirectory.appendingPathComponent("journal")))
}

private func newRunID() -> String { UUID().uuidString }

private func nowTimestamp() -> String {
    ISO8601DateFormatter().string(from: Date())
}

struct List: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "List catalog actions.")

    func run() throws {
        let lang = Environment.systemLanguage()
        for action in try loadCatalog() {
            let title = (action as? DeletePathsAction)?.title.value(for: lang) ?? action.id
            print("[\(action.risk.rawValue)] \(action.id) — \(title)")
        }
    }
}

struct Preview: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show what an action WOULD do (read-only).")
    @Argument(help: "Action id.") var id: String

    func run() throws {
        let ctx = Environment.productionContext(language: Environment.systemLanguage())
        let actions = try loadCatalog().filter { $0.id == id }
        guard !actions.isEmpty else { throw ValidationError("Unknown action: \(id)") }
        for result in try makeSafetyKit(ctx).preview(actions) {
            let mb = Double(result.estimatedBytes) / 1_000_000
            print("\(result.actionID): \(result.affectedPaths.count) path(s), ~\(String(format: "%.1f", mb)) MB, reversible: \(result.reversible)")
        }
    }
}

struct Apply: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Apply an action (backs up first; asks confirmation).")
    @Argument(help: "Action id.") var id: String
    @Flag(help: "Preview only; change nothing.") var dryRun = false
    @Flag(name: .shortAndLong, help: "Skip confirmation.") var yes = false

    func run() throws {
        let ctx = Environment.productionContext(language: Environment.systemLanguage())
        let kit = makeSafetyKit(ctx)
        let actions = try loadCatalog().filter { $0.id == id }
        guard !actions.isEmpty else { throw ValidationError("Unknown action: \(id)") }

        let previews = try kit.preview(actions)
        for p in previews {
            print("Will affect \(p.affectedPaths.count) path(s); reversible: \(p.reversible)")
        }
        if dryRun { print("(dry-run: nothing changed)"); return }

        if !yes {
            print("Proceed? [y/N] ", terminator: "")
            guard let line = readLine(), line.lowercased() == "y" else {
                print("Aborted."); return
            }
        }

        let run = try kit.apply(actions, runID: newRunID(), timestamp: nowTimestamp())
        print("Applied. Run id: \(run.runID)")
        print("Undo with: macbroom undo \(run.runID)")
    }
}

struct Undo: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Undo a previous run from its backup.")
    @Argument(help: "Run id to undo.") var runID: String?
    @Flag(help: "Undo the most recent run.") var last = false

    func run() throws {
        let ctx = Environment.productionContext(language: Environment.systemLanguage())
        let kit = makeSafetyKit(ctx)
        if last {
            try kit.undoLast(); print("Undid last run."); return
        }
        guard let runID else { throw ValidationError("Provide a run id or --last.") }
        try kit.undo(runID: runID)
        print("Undid run \(runID).")
    }
}
