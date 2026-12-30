import Foundation
import Testing
import ConcurrencyExtras
import Dependencies
import XKit

struct DirectoryStorageTests {
    private let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("DirectoryStorageTests-\(UUID().uuidString)")

    private var dataDirectory: URL { root.appendingPathComponent("data") }

    private func withStorage<T>(_ body: (DirectoryStorage) throws -> T) rethrows -> T {
        try withDependencies {
            $0.persistentDirectory = root
        } operation: {
            try body(DirectoryStorage())
        }
    }

    private func permissions(_ url: URL) throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
    }

    @Test
    func newValuesArePrivate() throws {
        defer { try? FileManager.default.removeItem(at: root) }

        try withStorage { (storage: DirectoryStorage) throws in
            try storage.setString("secret", forKey: "token")
            #expect(try storage.string(forKey: "token") == "secret")

            try storage.setString("updated", forKey: "token")
            #expect(try storage.string(forKey: "token") == "updated")
        }

        #expect(try permissions(dataDirectory) == 0o700)
        #expect(try permissions(dataDirectory.appendingPathComponent("token")) == 0o600)
        #expect(try FileManager.default.contentsOfDirectory(atPath: dataDirectory.path) == ["token"])
    }

    @Test
    func existingValuesAreMadePrivateOnRead() throws {
        defer { try? FileManager.default.removeItem(at: root) }

        // simulate a directory written by an older version of xtool with umask 022
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dataDirectory.path)
        let file = dataDirectory.appendingPathComponent("token")
        try Data("secret".utf8).write(to: file)
        try fileManager.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)

        let value = try withStorage { try $0.string(forKey: "token") }
        #expect(value == "secret")

        #expect(try permissions(dataDirectory) == 0o700)
        #expect(try permissions(file) == 0o600)
    }

    @Test
    func filesThatAnotherXtoolTakesAwayAreNoError() throws {
        defer { try? FileManager.default.removeItem(at: root) }

        for round in 0..<20 {
            let directory = root.appendingPathComponent("\(round)")
            let data = directory.appendingPathComponent("data")
            try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
            let paths = (0..<100).map { data.appendingPathComponent(".other.\($0).tmp").path }

            let (isOver, hasBegun, hasEnded) = (LockIsolated(false), DispatchSemaphore(value: 0), DispatchSemaphore(value: 0))
            Thread.detachNewThread {
                for path in paths { FileManager.default.createFile(atPath: path, contents: nil) }
                hasBegun.signal()
                while !isOver.value {
                    for path in paths { unlink(path) }
                    for path in paths { FileManager.default.createFile(atPath: path, contents: nil) }
                }
                hasEnded.signal()
            }
            hasBegun.wait()
            defer {
                isOver.setValue(true)
                hasEnded.wait()
            }

            try withDependencies {
                $0.persistentDirectory = directory
            } operation: {
                try DirectoryStorage().setString("secret", forKey: "token")
            }
            #expect(try permissions(data.appendingPathComponent("token")) == 0o600)
        }
    }

    @Test
    func removingValueDeletesFile() throws {
        defer { try? FileManager.default.removeItem(at: root) }

        try withStorage { (storage: DirectoryStorage) throws in
            try storage.setString("secret", forKey: "token")
            try storage.setString(nil, forKey: "token")
            #expect(try storage.string(forKey: "token") == nil)
        }
    }
}
