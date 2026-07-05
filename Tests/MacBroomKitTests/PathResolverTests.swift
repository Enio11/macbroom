import Testing
import Foundation
@testable import MacBroomKit

struct PathResolverTests {
    private func ctx(home: URL) -> Context {
        Context(homeDirectory: home, dataDirectory: home, language: .en)
    }

    @Test func trailingStarListsDirectoryChildren() throws {
        let tmp = TempDir()
        let cache = tmp.url.appendingPathComponent("Library/Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: cache.appendingPathComponent("one.tmp"))
        try Data("y".utf8).write(to: cache.appendingPathComponent("two.tmp"))

        let resolved = PathResolver.resolve("~/Library/Caches/*", in: ctx(home: tmp.url))

        #expect(Set(resolved.map(\.lastPathComponent)) == ["one.tmp", "two.tmp"])
    }

    @Test func exactPathReturnsItOnlyIfItExists() throws {
        let tmp = TempDir()
        let present = tmp.url.appendingPathComponent("here.txt")
        try Data("z".utf8).write(to: present)

        let c = ctx(home: tmp.url)
        #expect(PathResolver.resolve("~/here.txt", in: c) == [present])
        #expect(PathResolver.resolve("~/missing.txt", in: c) == [])
    }
}
