import Foundation
import Testing
@testable import SideInstaller

@Suite("Preview updates")
struct PreviewUpdateTests {
    private func release(prerelease: Bool = true, marker: Int = 372,
                         digest: String = "sha256:" + String(repeating: "a", count: 64)) throws -> Data {
        let payload: [String: Any] = [
            "tag_name": "ui-preview",
            "draft": false,
            "prerelease": prerelease,
            "body": "Unsigned SideInstaller 0.9.243 (372). Sign the IPA before installing.\n\n<!-- sideinstaller-preview-build: \(marker) -->",
            "assets": [[
                "name": "SideInstaller-unsigned.ipa",
                "browser_download_url": UpdateChecker.previewDownloadURL,
                "state": "uploaded",
                "size": 12_000_000,
                "digest": digest
            ]]
        ]
        return try JSONSerialization.data(withJSONObject: payload)
    }

    @Test("The same marketing version can update to a higher build")
    func previewBuildComparison() throws {
        let data = try release()
        let update = try #require(UpdateChecker.PreviewUpdate.read(data))
        #expect(update.isNewer(than: "0.9.243", build: 371))
        #expect(!update.isNewer(than: "0.9.243", build: 372))
        #expect(!update.isNewer(than: "0.9.244", build: 1))
        #expect(update.isNewer(than: "0.9.242", build: 999))
    }

    @Test("A conflicting build, invalid digest or formal release is rejected")
    func invalidPreviewMetadata() throws {
        let wrongBuild = try release(marker: 371)
        let wrongDigest = try release(digest: "sha256:invalid")
        let wrongChannel = try release(prerelease: false)
        #expect(UpdateChecker.PreviewUpdate.read(wrongBuild) == nil)
        #expect(UpdateChecker.PreviewUpdate.read(wrongDigest) == nil)
        #expect(UpdateChecker.PreviewUpdate.read(wrongChannel) == nil)
    }
}
