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
}
