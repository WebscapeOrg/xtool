#if os(macOS) || os(Linux)
import Foundation
import Subprocess
import Testing
@testable import XToolSupport

/// `cat` stands in for the build server, so each message comes back as its own answer.
@Test func theProxyPassesMessagesOnAndEndsWithItsClient() async throws {
    let result = try #require(await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
        alarm(20)
        let message = #"{"jsonrpc":"2.0","method":"build/initialized","params":{}}"#
        let client = Pipe()
        client.fileHandleForWriting.write(Data("Content-Length: \(message.utf8.count)\r\n\r\n\(message)".utf8))
        try client.fileHandleForWriting.close()
        dup2(client.fileHandleForReading.fileDescriptor, STDIN_FILENO)
        try await BSPSourcePathProxy().run(Configuration(executable: .name("cat")))
    })
    var parser = LSPFrameParser()
    parser.feed(result.standardOutputContent)
    let answers = parser.popFrames().compactMap(\.parsedObject)
    #expect(answers.compactMap { $0["method"] as? String } == ["build/initialized"])
}

@Test func aLinkedSourceIsNamedByItsRealPathAndBack() throws {
    let folder = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
        .appendingPathComponent("bsp-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let real = folder.appendingPathComponent("iOS")
    try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
    let file = real.appendingPathComponent("App.swift")
    try Data().write(to: file)
    let link = folder.appendingPathComponent("linked")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
    let linked = link.appendingPathComponent("App.swift")

    #expect(BSPSourcePathProxy.resolvedURI(linked.absoluteString) == file.absoluteString)
    #expect(BSPSourcePathProxy.resolvedURI(file.absoluteString) == nil)

    let map = BSPPathMap()
    map.record(symlinkURI: linked.absoluteString, realURI: file.absoluteString)
    #expect(map.symlinkURI(forRealPath: file.path) == linked.absoluteString)
    #expect(map.resolvePathReferences("-primary-file \(linked.path)") == "-primary-file \(file.path)")
}

@Test func framesAreReadAcrossChunks() {
    var parser = LSPFrameParser()
    parser.feed(Array("Content-Length: 2\r\n\r\n{}Content-Le".utf8))
    #expect(parser.popFrames() == [Array("{}".utf8)])
    parser.feed(Array("ngth: 4\r\n\r\n[1]".utf8))
    #expect(parser.popFrames().isEmpty)
    parser.feed(Array("\n".utf8))
    #expect(parser.popFrames() == [Array("[1]\n".utf8)])
}
#endif
