import Foundation

public enum FileSize {
    /// Total size in bytes of the given URLs, recursing into directories.
    public static func totalBytes(of urls: [URL]) -> Int64 {
        let fm = FileManager.default
        var total: Int64 = 0
        for url in urls {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                if let e = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) {
                    for case let child as URL in e {
                        total += fileBytes(child, fm: fm)
                    }
                }
            } else {
                total += fileBytes(url, fm: fm)
            }
        }
        return total
    }

    private static func fileBytes(_ url: URL, fm: FileManager) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(values?.fileSize ?? 0)
    }
}
