#if os(macOS) || os(Linux)
import Foundation
import Testing
@testable import XToolSupport

private let answered: Int32 = 20
private let unanswered: Int32 = 21

/// Each question is asked in a process of its own, with a standard input of its own.
@Suite struct ConsoleTests {
    @Test func theNullDeviceAnswersNothing() async throws {
        let result = try #require(await #expect(processExitsWith: .exitCode(unanswered), observing: [\.standardErrorContent]) {
            useAsStandardInput(open("/dev/null", O_RDONLY))
            await report { try await Console.prompt("Package name: ") }
        })
        #expect(result.told == "Cannot ask \"Package name\": standard input is not a terminal or a pipe, so nobody can answer.")
    }

    @Test func aFileAnswersNothing() async throws {
        let result = try #require(await #expect(processExitsWith: .exitCode(unanswered), observing: [\.standardErrorContent]) {
            useAsStandardInput(fileno(tmpfile()))
            await report { try await Console.prompt("Package name: ") }
        })
        #expect(result.told.contains("Package name"))
        #expect(result.told.contains("nobody can answer"))
    }

    @Test func aClosedInputAnswersNothing() async throws {
        let result = try #require(await #expect(processExitsWith: .exitCode(unanswered), observing: [\.standardErrorContent]) {
            close(STDIN_FILENO)
            await report { try await Console.prompt("Package name: ") }
        })
        #expect(result.told.contains("Package name"))
        #expect(result.told.contains("nobody can answer"))
    }

    @Test func aPipeThatEndsAnswersNothing() async throws {
        let result = try #require(await #expect(processExitsWith: .exitCode(unanswered), observing: [\.standardErrorContent]) {
            useAsStandardInput(pipe(holding: ""))
            await report { try await Console.confirm("Continue?") }
        })
        #expect(result.told == "Cannot ask \"Continue? (yes/no)\": standard input ended without an answer.")
    }

    @Test func aChoiceIsNamedByItsQuestion() async throws {
        let result = try #require(await #expect(processExitsWith: .exitCode(unanswered), observing: [\.standardErrorContent]) {
            useAsStandardInput(open("/dev/null", O_RDONLY))
            await report {
                try await Console.choose(from: ["one", "two"], onNoElement: { "" }, multiPrompt: "\nSelect one", formatter: { $0 })
            }
        })
        #expect(result.told.contains("\"Select one\""))
    }

    @Test func aLongMessageIsNamedByItsLastLine() async throws {
        let result = try #require(await #expect(processExitsWith: .exitCode(unanswered), observing: [\.standardErrorContent]) {
            useAsStandardInput(open("/dev/null", O_RDONLY))
            await report { try await Console.prompt("Please download the sample.\n\nPath to the sample: ") }
        })
        #expect(result.told.contains("\"Path to the sample\""))
    }

    @Test func aSignInCodeThatNobodyCanEnterIsReported() async throws {
        let result = try #require(await #expect(
            processExitsWith: .exitCode(answered), observing: [\.standardErrorContent, \.standardOutputContent]
        ) {
            useAsStandardInput(open("/dev/null", O_RDONLY))
            await report { await XToolAuthDelegate().fetchCode() ?? "no code" }
        })
        #expect(result.told == "no code")
        #expect(String(decoding: result.standardOutputContent, as: UTF8.self).contains("Cannot ask \"Code\""))
    }

    @Test func aRevocationThatNobodyCanConfirmIsRefusedAndReported() async throws {
        let result = try #require(await #expect(
            processExitsWith: .exitCode(answered), observing: [\.standardErrorContent, \.standardOutputContent]
        ) {
            useAsStandardInput(open("/dev/null", O_RDONLY))
            await report { await XToolInstallerDelegate().confirmRevocation(of: []) }
        })
        #expect(result.told == "false")
        #expect(String(decoding: result.standardOutputContent, as: UTF8.self).contains("Cannot ask \"Continue? (yes/no)\""))
    }

    @Test func aPasswordIsNamedByItsQuestion() async throws {
        let result = try #require(await #expect(processExitsWith: .exitCode(unanswered), observing: [\.standardErrorContent]) {
            useAsStandardInput(open("/dev/null", O_RDONLY))
            await report { try await Console.getPassword("Password: ") }
        })
        #expect(result.told.contains("\"Password\""))
    }

    @Test func aPipeAnswers() async throws {
        let result = try #require(await #expect(
            processExitsWith: .exitCode(answered), observing: [\.standardErrorContent, \.standardOutputContent]
        ) {
            useAsStandardInput(pipe(holding: "Sample\n"))
            print("Planning...")
            await report { try await Console.prompt("Package name: ") }
        })
        #expect(result.told == "Sample")
        #expect(String(decoding: result.standardOutputContent, as: UTF8.self).contains("Planning...\nPackage name: "))
    }

    @Test func aPipeAnswersSeveralQuestionsAtOnce() async throws {
        let result = try #require(await #expect(processExitsWith: .exitCode(answered), observing: [\.standardErrorContent]) {
            useAsStandardInput(pipe(holding: "Sample\nyes\n"))
            await report { try await (Console.prompt("Package name: "), Console.confirm("Continue?")) }
        })
        #expect(result.told == "(\"Sample\", true)")
    }

    @Test func aPipeAnswersWithoutANewline() async throws {
        let result = try #require(await #expect(processExitsWith: .exitCode(answered), observing: [\.standardErrorContent]) {
            useAsStandardInput(pipe(holding: "1"))
            await report {
                try await Console.choose(from: ["one", "two"], onNoElement: { "" }, multiPrompt: "Select a sample", formatter: { $0 })
            }
        })
        #expect(result.told == "two")
    }

    @Test func anEmptyLineIsAnAnswer() async throws {
        let result = try #require(await #expect(processExitsWith: .exitCode(answered), observing: [\.standardErrorContent]) {
            useAsStandardInput(pipe(holding: "\n"))
            await report { try await Console.prompt("Team ID (blank for none): ") }
        })
        #expect(result.told.isEmpty)
    }

    @Test func aPipeAnswersWhileTheOutputGoesToAFile() async throws {
        let result = try #require(await #expect(processExitsWith: .exitCode(answered), observing: [\.standardErrorContent]) {
            useAsStandardInput(pipe(holding: "Sample\n"))
            dup2(fileno(tmpfile()), STDOUT_FILENO)
            await report { try await Console.prompt("Package name: ") }
        })
        #expect(result.told == "Sample")
    }
}

extension ExitTest.Result {
    fileprivate var told: String {
        String(decoding: standardErrorContent, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private func report(_ question: () async throws -> some Any) async -> Never {
    do {
        let answer = try await question()
        FileHandle.standardError.write(Data("\(answer)".utf8))
        exit(answered)
    } catch {
        FileHandle.standardError.write(Data("\(error)".utf8))
        exit(unanswered)
    }
}

private func useAsStandardInput(_ descriptor: Int32) {
    precondition(dup2(descriptor, STDIN_FILENO) == STDIN_FILENO)
}

/// The reading end of a pipe whose writing end is closed.
private func pipe(holding text: String) -> Int32 {
    let pipe = Pipe()
    pipe.fileHandleForWriting.write(Data(text.utf8))
    try? pipe.fileHandleForWriting.close()
    return dup(pipe.fileHandleForReading.fileDescriptor)
}
#endif
