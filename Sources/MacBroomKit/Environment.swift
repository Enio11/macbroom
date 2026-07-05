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

    /// Locates the catalog directory. Prefers an `actions/` directory in the
    /// current working directory (so users/devs can override with their own
    /// catalog), and otherwise falls back to the catalog bundled with the
    /// binary as a resource — so `macbroom` works when installed and run from
    /// any directory (e.g. via Homebrew), not only from the source tree.
    public static func defaultCatalogURL() -> URL {
        let cwdCatalog = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("actions", isDirectory: true)
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: cwdCatalog.path, isDirectory: &isDir), isDir.boolValue {
            return cwdCatalog
        }
        if let bundled = Bundle.module.url(forResource: "actions", withExtension: nil) {
            return bundled
        }
        // Last resort: return the cwd path (may not exist) so callers get a
        // clear "catalog not found" error rather than a silent empty list.
        return cwdCatalog
    }

    /// Detects the preferred language from the system, defaulting to English.
    public static func systemLanguage() -> Language {
        let preferred = Locale.preferredLanguages.first ?? "en"
        return preferred.hasPrefix("pt") ? .pt : .en
    }
}
