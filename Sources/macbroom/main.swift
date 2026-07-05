import ArgumentParser

struct MacBroom: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "macbroom",
        abstract: "Declutter and speed up macOS — safely and reversibly.",
        subcommands: [List.self, Preview.self, Apply.self, Undo.self]
    )
}

MacBroom.main()
