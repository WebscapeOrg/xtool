import Foundation
import Testing
@testable import XToolSupport

@Test func aBuildIsCancelledBySIGTERMAndThenEndsByIt() async throws {
    let result = await #expect(processExitsWith: .signal(SIGTERM), observing: [\.standardOutputContent]) {
        let (cancelled, cancel) = AsyncStream.makeStream(of: Void.self)
        BuildTermination.shared.setRoot { cancel.finish() }
        BuildTermination.shared.buildStarting()
        kill(getpid(), SIGTERM)
        for await _ in cancelled {}
        FileHandle.standardOutput.write(Data("the build was cancelled".utf8))
        BuildTermination.shared.endIfReceived()
        exit(EXIT_FAILURE)
    }
    let output = try #require(result).standardOutputContent
    #expect(String(decoding: output, as: UTF8.self).contains("the build was cancelled"))
}

@Test func aSecondSIGTERMEndsABuildThatIsStillCancelling() async {
    await #expect(processExitsWith: .signal(SIGTERM)) {
        let (cancelled, cancel) = AsyncStream.makeStream(of: Void.self)
        BuildTermination.shared.setRoot { cancel.finish() }
        BuildTermination.shared.buildStarting()
        kill(getpid(), SIGTERM)
        for await _ in cancelled {}
        kill(getpid(), SIGTERM)
        try await Task.sleep(for: .seconds(5))
        exit(EXIT_FAILURE)
    }
}
