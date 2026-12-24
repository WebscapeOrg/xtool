import Foundation
import Testing
@testable import XKit

@Test(arguments: [false, true])
func aSignedUniversalBinaryEndsWithItsLastSlice(perBundle: Bool) async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("universal-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let app = folder.appendingPathComponent("Sample.app")
    try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
    let info = ["CFBundleExecutable": "Sample", "CFBundleIdentifier": "example.sample", "CFBundlePackageType": "APPL"]
    try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        .write(to: app.appendingPathComponent("Info.plist"))
    let fixture = try #require(Bundle.module.resourceURL?.appendingPathComponent("Fixtures/TwoProcessors"))
    let binary = app.appendingPathComponent("Sample")
    try FileManager.default.copyItem(at: fixture, to: binary)
    let unsigned = try Data(contentsOf: binary)

    try await Signer.selected(perBundle: perBundle).sign(
        app: app,
        identity: .adhoc,
        entitlementMapping: [app: Entitlements(entitlements: [])],
        progress: { _ in }
    )

    let signed = try Data(contentsOf: binary)
    #expect(signed != unsigned)
    let slices = slices(of: signed)
    #expect(slices.count == 2)
    #expect(slices.allSatisfy { $0.lowerBound.isMultiple(of: 16384) })
    #expect(slices.last?.upperBound == signed.count)
}

private func slices(of file: Data) -> [Range<Int>] {
    func number(at offset: Int) -> Int { file[offset..<offset + 4].reduce(0) { $0 << 8 | Int($1) } }
    return (0..<number(at: 4)).map { index in
        let entry = 8 + index * 20
        let start = number(at: entry + 8)
        return start..<start + number(at: entry + 12)
    }
}
