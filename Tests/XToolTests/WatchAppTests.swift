import Foundation
import Testing
@testable import PackLib
@testable import XKit

private func withApp(watchApp: Bool, _ body: (URL) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("watch-app-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let app = folder.appendingPathComponent("Sample.app")
    try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
    if watchApp {
        for name in ["Watch/SampleWatch.app", "Watch/Notes"] {
            try FileManager.default.createDirectory(
                at: app.appendingPathComponent(name), withIntermediateDirectories: true
            )
        }
    }
    try body(app)
}

@Test func onlyAppsInTheWatchFolderAreWatchApps() throws {
    try withApp(watchApp: true) { app in
        #expect(WatchApps.embedded(in: app).map(\.lastPathComponent) == ["SampleWatch.app"])
    }
    try withApp(watchApp: false) { app in
        #expect(WatchApps.embedded(in: app).isEmpty)
    }
}

@Test func anAppWithAWatchAppIsSignedPerBundle() async throws {
    var names: [Bool: Signer] = [:]
    for watchApp in [false, true] {
        try withApp(watchApp: watchApp) { names[watchApp] = try Signer.first(for: $0) }
    }
    #expect(await names[true]?.name == "zsign-per-bundle")
    #expect(await names[false]?.name == "zsign")
}

@Test func theCompanionIsNamedOnlyInAWatchAppsInfoPlist() {
    let watch = NSMutableDictionary(dictionary: ["WKCompanionAppBundleIdentifier": "example.app"])
    WatchApps.setCompanion("XTL-TEAM.example.app", in: watch)
    #expect(watch["WKCompanionAppBundleIdentifier"] as? String == "XTL-TEAM.example.app")

    let phone = NSMutableDictionary(dictionary: ["CFBundleIdentifier": "example.app"])
    WatchApps.setCompanion("XTL-TEAM.example.app", in: phone)
    #expect(phone.count == 1)
}

@Test func aWatchAppIsPackedInTheWatchFolder() {
    let watchApp = PackSchema.WatchApp(path: "Watch/build/SampleWatch.app", entitlementsPath: nil)
    let directory = watchApp.directory(inApp: URL(fileURLWithPath: "/Sample.app"))
    #expect(directory.path == "/Sample.app/Watch/SampleWatch.app")
}
