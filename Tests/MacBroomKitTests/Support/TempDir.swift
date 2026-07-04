import Foundation

/// Creates a unique temp directory for a test and deletes it on deinit.
final class TempDir {
    let url: URL

    init() {
        let raw = FileManager.default.temporaryDirectory
            .appendingPathComponent("macbroom-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: raw, withIntermediateDirectories: true)
        // On macOS, /var (and /tmp, /etc) are symlinks into /private, but
        // `URL.resolvingSymlinksInPath()` special-cases those prefixes and
        // deliberately leaves them unresolved. FileManager APIs that walk a
        // directory (e.g. `contentsOfDirectory`, `enumerator`) return the
        // fully-resolved `/private/...` form, so without canonicalizing here,
        // a path built from `url` and a path produced by listing `url`'s
        // contents would refer to the same file but compare unequal as
        // strings. Canonicalize via realpath(3) so both forms match.
        url = Self.canonicalize(raw)
    }

    private static func canonicalize(_ url: URL) -> URL {
        var buffer = [Int8](repeating: 0, count: Int(PATH_MAX))
        guard realpath(url.path, &buffer) != nil else { return url }
        return URL(fileURLWithPath: String(cString: buffer), isDirectory: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}
