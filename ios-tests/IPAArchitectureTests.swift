import Foundation
import Testing
@testable import SideInstaller

@Suite("IPA executable architecture")
struct IPAArchitectureTests {
    @Test func thinARM64() {
        let header = Data([0xcf, 0xfa, 0xed, 0xfe, 0x0c, 0x00, 0x00, 0x01])
        #expect(IPALibrary.executableCPUTypes(header) == [0x0100_000c])
    }

    @Test func universalHeaderAndTruncation() {
        var header = Data([0xca, 0xfe, 0xba, 0xbf, 0, 0, 0, 2])
        header.append(contentsOf: [0x01, 0x00, 0x00, 0x07])
        header.append(Data(repeating: 0, count: 28))
        header.append(contentsOf: [0x01, 0x00, 0x00, 0x0c])
        header.append(Data(repeating: 0, count: 28))
        #expect(IPALibrary.executableCPUTypes(header) == [0x0100_0007, 0x0100_000c])
        #expect(IPALibrary.executableCPUTypes(header.dropLast()) == nil)
    }
}
