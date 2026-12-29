import Foundation
import XKit
import XUtils

enum Console {
    /// Asks for one line. An error names `question`, or the last line of the message.
    static func prompt(_ message: String, asking question: String? = nil) async throws -> String {
        print(message, terminator: "")
        fflush(stdoutSafe)

        guard let answer = try await nextLine() else {
            print()
            let ends = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ":"))
            let asked = (question ?? message).trimmingCharacters(in: ends).components(separatedBy: .newlines).last ?? ""
            throw Error("Cannot ask \"\(asked)\": standard input ended without an answer.")
        }
        return answer
    }

    /// The next line of standard input, or nil if it ended. Reading blocks, so it gets a thread of its own, which a cancelled question
    /// leaves behind.
    private static func nextLine() async throws -> String? {
        let answers = AsyncStream<String?> { answers in
            Thread.detachNewThread {
                answers.yield(readOneLine())
                answers.finish()
            }
        }
        for await answer in answers { return answer }
        throw CancellationError()
    }

    /// `readLine()` holds a lock that `exit()` waits for, so a cancelled question would keep the process from ending.
    private static func readOneLine() -> String? {
        var line = Data()
        var byte: UInt8 = 0
        while true {
            let count = read(STDIN_FILENO, &byte, 1)
            if count == 1, byte != UInt8(ascii: "\n") {
                line.append(byte)
            } else if count == 1 || count == 0 && !line.isEmpty {
                if line.last == UInt8(ascii: "\r") { line.removeLast() }
                return String(decoding: line, as: UTF8.self)
            } else if count == 0 || errno != EINTR {
                return nil
            }
        }
    }

    static func promptRequired(_ message: String, existing: String?) async throws -> String {
        let value: String
        if let existing {
            value = existing
        } else {
            value = try await Console.prompt(message)
        }
        guard !value.isEmpty else {
            throw Console.Error("Input cannot be empty.")
        }
        return value
    }

    static func getPassword(_ message: String) async throws -> String {
        let password = try await withoutEcho { try await prompt(message) }
        print()
        return password
    }

    private static func withoutEcho<T>(_ action: () async throws -> T) async rethrows -> T {
        #if os(Windows)
        // based on https://stackoverflow.com/a/4497117/3769927
        // TODO: Confirm that this works (or even compiles)

        let hConsole = CreateFileA("CONIN$", GENERIC_WRITE | GENERIC_READ, FILE_SHARE_READ, 0, OPEN_EXISTING, 0, 0)
        var dwOldMode: DWORD = 0
        GetConsoleMode(hConsole, &dwOldMode)

        let dwNewMode = dwOldMode & ~ENABLE_ECHO_INPUT
        SetConsoleMode(hConsole, dwNewMode)
        defer { SetConsoleMode(hConsole, dwOldMode) }

        return try action()
        #else
        var origAttr = termios()
        tcgetattr(STDIN_FILENO, &origAttr)

        var newAttr = origAttr
        newAttr.c_lflag = newAttr.c_lflag & ~tcflag_t(ECHO)
        tcsetattr(STDIN_FILENO, TCSANOW, &newAttr)
        defer { tcsetattr(STDIN_FILENO, TCSANOW, &origAttr) }

        return try await action()
        #endif
    }

    static func chooseNumber(in range: Range<Int>, asking question: String? = nil) async throws -> Int {
        let message = "Choice (\(range.lowerBound)-\(range.upperBound - 1)): "
        while true {
            if let choice = try await Int(prompt(message, asking: question)), range.contains(choice) {
                return choice
            }
        }
    }

    static func choose<T>(
        from elements: [T],
        onNoElement: () throws -> T,
        multiPrompt: @autoclosure () -> String,
        formatter: (T) throws -> String
    ) async throws -> T {
        switch elements.count {
        case 0:
            return try onNoElement()
        case 1:
            return elements[0]
        default:
            let question = multiPrompt()
            print(question)
            try elements.enumerated().forEach { index, element in
                try print("\(index): \(formatter(element))")
            }
            let choice = try await chooseNumber(in: elements.indices, asking: question)
            return elements[choice]
        }
    }

    private static let yesSet: Set<String> = ["yes", "y"]
    private static let noSet: Set<String> = ["no", "n"]

    static func confirm(_ message: String) async throws -> Bool {
        while true {
            let resp = try await prompt("\(message) (yes/no): ").lowercased()
            if yesSet.contains(resp) {
                return true
            } else if noSet.contains(resp) {
                return false
            }
        }
    }

    struct Error: Swift.Error, CustomStringConvertible {
        let description: String
        init(_ description: String) {
            self.description = description
        }
    }
}
