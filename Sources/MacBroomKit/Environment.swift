import Foundation

public enum Environment {
    public static func productionContext(language: Language) -> Context {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return Context(
            homeDirectory: home,
            dataDirectory: home.appendingPathComponent(".macbroom", isDirectory: true),
            language: language
        )
    }

    /// Locates the bundled `actions/` catalog directory.
    /// Looks next to the executable, then falls back to the current directory.
    public static func defaultCatalogURL() -> URL {
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("actions", isDirectory: true)
        return cwd
    }

    /// Detects the preferred language from the system, defaulting to English.
    public static func systemLanguage() -> Language {
        let preferred = Locale.preferredLanguages.first ?? "en"
        return preferred.hasPrefix("pt") ? .pt : .en
    }
}
