import Foundation
import Testing
@testable import SideInstaller

@Suite("Empty folder cleanup")
struct EmptyFolderCleanupTests {
    @Test func scansNestedFoldersAndKeepsHiddenContents() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        for folder in ["Nested/Empty", "Occupied/Empty", "Signed/UserFolder", "DDI/Internal"] {
            try fm.createDirectory(at: root.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        try Data([1]).write(to: root.appendingPathComponent("Occupied/.hidden"))
        try fm.createSymbolicLink(at: root.appendingPathComponent("Alias"),
                                  withDestinationURL: root.appendingPathComponent("Nested"))

        let candidates = try AppFileLibrary.emptyFolders(in: root, documents: root)
        let relative = candidates.map {
            String($0.standardizedFileURL.path.dropFirst(root.standardizedFileURL.path.count + 1))
        }
        #expect(Set(relative) == ["Nested/Empty", "Nested", "Occupied/Empty", "Signed/UserFolder"])
        let child = try #require(relative.firstIndex(of: "Nested/Empty"))
        let parent = try #require(relative.firstIndex(of: "Nested"))
        #expect(child < parent)
    }
}
