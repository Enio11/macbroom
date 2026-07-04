import Foundation

public enum PathResolver {
    /// Resolves a glob to existing file URLs.
    /// Supports `~` (expanded via ctx.homeDirectory) and one trailing `/*`.
    public static func resolve(_ glob: String, in ctx: Context) -> [URL] {
        let fm = FileManager.default
        let expanded = expandTilde(glob, home: ctx.homeDirectory)

        if expanded.hasSuffix("/*") {
            let dir = URL(fileURLWithPath: String(expanded.dropLast(2)))
            guard let children = try? fm.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: nil
            ) else { return [] }
            return children.sorted { $0.path < $1.path }
        }

        let url = URL(fileURLWithPath: expanded)
        return fm.fileExists(atPath: url.path) ? [url] : []
    }

    private static func expandTilde(_ path: String, home: URL) -> String {
        if path == "~" { return home.path }
        if path.hasPrefix("~/") {
            return home.appendingPathComponent(String(path.dropFirst(2))).path
        }
        return path
    }
}
