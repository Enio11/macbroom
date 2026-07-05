import Testing
import Foundation
@testable import MacBroomKit

struct BackupStoreTests {
    @Test func backUpCopiesFileByteForByte() throws {
        let tmp = TempDir()
        let original = tmp.url.appendingPathComponent("note.txt")
        let contents = Data("hello macbroom".utf8)
        try contents.write(to: original)

        let store = BackupStore(runID: "run-1", dataDirectory: tmp.url)
        let mapping = try store.backUp(fileAt: original)

        let backedUp = store.backupRoot.appendingPathComponent(mapping.backupRelativePath)
        let restored = try Data(contentsOf: backedUp)
        #expect(restored == contents)
        #expect(mapping.originalPath == original.path)
    }

    @Test func backUpGivesUniqueRelativePathsForSameName() throws {
        let tmp = TempDir()
        let dirA = tmp.url.appendingPathComponent("a", isDirectory: true)
        let dirB = tmp.url.appendingPathComponent("b", isDirectory: true)
        try FileManager.default.createDirectory(at: dirA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dirB, withIntermediateDirectories: true)
        let fileA = dirA.appendingPathComponent("same.txt"); try Data("A".utf8).write(to: fileA)
        let fileB = dirB.appendingPathComponent("same.txt"); try Data("B".utf8).write(to: fileB)

        let store = BackupStore(runID: "run-1", dataDirectory: tmp.url)
        let mA = try store.backUp(fileAt: fileA)
        let mB = try store.backUp(fileAt: fileB)

        #expect(mA.backupRelativePath != mB.backupRelativePath)
    }

    @Test func backUpLeavesOriginalInPlace() throws {
        let tmp = TempDir()
        let original = tmp.url.appendingPathComponent("keep.txt")
        try Data("stay".utf8).write(to: original)
        let store = BackupStore(runID: "run-1", dataDirectory: tmp.url)

        _ = try store.backUp(fileAt: original)

        #expect(FileManager.default.fileExists(atPath: original.path))
    }

    @Test func backUpCopiesDirectoryRecursively() throws {
        let tmp = TempDir()
        let dir = tmp.url.appendingPathComponent("cachedir", isDirectory: true)
        let nested = dir.appendingPathComponent("sub", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data("deep".utf8).write(to: nested.appendingPathComponent("deep.txt"))
        let store = BackupStore(runID: "run-1", dataDirectory: tmp.url)

        let mapping = try store.backUp(fileAt: dir)

        let backedLeaf = store.backupRoot
            .appendingPathComponent(mapping.backupRelativePath)
            .appendingPathComponent("sub/deep.txt")
        let restored = try Data(contentsOf: backedLeaf)
        #expect(restored == Data("deep".utf8))
    }
}
