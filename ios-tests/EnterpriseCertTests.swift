import Foundation
import Testing
@testable import SideInstaller

@Suite("Enterprise credential parsing")
struct EnterpriseCertTests {
    @Test("An early closing marker cannot crash provisioning profile parsing")
    func reversedProvisionMarkers() throws {
        let input = Data("</plist>\u{0}<?xml version=\"1.0\"?><plist><dict>".utf8)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try input.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(EnterpriseCertStore.provisionInfo(at: url) == nil)
    }

    @Test("A wrapped provisioning profile still parses after a stray closing marker")
    func wrappedProvision() throws {
        let document = try PropertyListSerialization.data(
            fromPropertyList: ["Name": "Example"], format: .xml, options: 0)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try (Data("</plist>\u{0}".utf8) + document).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(EnterpriseCertStore.provisionInfo(at: url)?.name == "Example")
    }
}
