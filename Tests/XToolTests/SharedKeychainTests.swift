import Foundation
import Testing
@testable import XKit
@testable import XToolSupport

@Test func sharedKeychainKeepsTheDefaultFirstAndDoesNotPersistWhenResigning() throws {
    var claims = try Entitlements(entitlements: [KeychainAccessGroupsEntitlement(rawValue: ["OLD.app"])])
    try claims.update(teamID: .init(rawValue: "TEAM"), bundleID: "example.app", sharedGroup: "TEAM.example.shared")
    let main = try ProfileReuse.dictionary(claims)
    #expect(main["keychain-access-groups"] as? [String] == ["TEAM.example.app", "TEAM.example.shared"])
    #expect(ProfileReuse.grants(["TEAM.*"], main["keychain-access-groups"]))
    #expect(!ProfileReuse.grants(["TEAM.example.app"], main["keychain-access-groups"]))
    try claims.update(teamID: .init(rawValue: "TEAM"), bundleID: "example.app.share")
    let nested = try ProfileReuse.dictionary(claims)
    #expect(nested["application-identifier"] as? String == "TEAM.example.app.share")
    #expect(nested["keychain-access-groups"] as? [String] == ["TEAM.example.app.share"])
}

@Test(arguments: ["", "OTHER.shared", "TEAM.", "TEAM.*", "TEAM.a..b", "TEAM.example.app"])
func sharedKeychainRejectsInvalidOrDuplicateGroups(_ group: String) throws {
    var claims = try Entitlements(entitlements: [])
    #expect(throws: Signer.Error.self) {
        try claims.update(teamID: .init(rawValue: "TEAM"), bundleID: "example.app", sharedGroup: group)
    }
}

@Test func sharedGroupIsOnlyForTheRootApplication() {
    let root = URL(fileURLWithPath: "/sample.app")
    let dotted = root.appendingPathComponent(".", isDirectory: true)
    #expect(DeveloperServicesAddAppOperation.keychainGroup("TEAM.shared", for: dotted, root: root) == "TEAM.shared")
    let nested = root.appendingPathComponent("PlugIns/Example.appex")
    let group = "TEAM.example.shared"
    #expect(DeveloperServicesAddAppOperation.keychainGroup(group, for: root, root: root) == group)
    #expect(DeveloperServicesAddAppOperation.keychainGroup(group, for: nested, root: root) == nil)
    #expect(DeveloperServicesAddAppOperation.keychainGroup(group, for: nested, root: nested) == nil)
    #expect(DeveloperServicesAddAppOperation.keychainGroup(nil, for: root, root: root) == nil)
}

@Test func separateSigningRequiresAnExplicitRequest() async throws {
    let standard = try Signer.selected(perBundle: false)
    let separate = try Signer.selected(perBundle: true)
    #expect(await standard.name != "zsign-per-bundle")
    #expect(await separate.name == "zsign-per-bundle")
}

@Test func signingTargetsUseUniquePathsAndFillMissingAdHocClaims() throws {
    let root = URL(fileURLWithPath: "/sample.app")
    let dotted = root.appendingPathComponent(".", isDirectory: true)
    let nested = root.appendingPathComponent("PlugIns/Example.appex")
    let empty = try Entitlements(entitlements: [])
    var mapping = [nested: empty]
    try PackOperation.complete(&mapping, missing: [dotted])
    let main = try Signer.targets(app: root, claims: mapping, separate: false)
    #expect(main.count == 1)
    #expect(main[dotted] != nil)
    #expect(try Signer.targets(app: root, claims: mapping, separate: true).count == 2)
    mapping[root] = empty
    #expect(throws: Signer.Error.self) { try Signer.targets(app: root, claims: mapping, separate: true) }
    #expect(throws: Signer.Error.self) { try Signer.targets(app: root, claims: [:], separate: true) }
}
