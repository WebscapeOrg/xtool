import Foundation

enum WatchApps {
    static func embedded(in app: URL) -> [URL] {
        let folder = app.appendingPathComponent("Watch")
        guard folder.dirExists else { return [] }
        return folder.implicitContents.filter { $0.pathExtension.lowercased() == "app" }
    }

    /// Names the iPhone app's signed bundle ID in a Watch app's Info.plist, which iOS checks
    /// before it installs the Watch app. Any other Info.plist is left as it is.
    static func setCompanion(_ bundleID: String, in infoPlist: NSMutableDictionary) {
        guard infoPlist["WKCompanionAppBundleIdentifier"] != nil else { return }
        infoPlist["WKCompanionAppBundleIdentifier"] = bundleID
    }
}
