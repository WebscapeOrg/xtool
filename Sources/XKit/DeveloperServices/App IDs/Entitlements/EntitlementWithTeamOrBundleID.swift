//
//  EntitlementWithTeamOrBundleID.swift
//  XKit
//
//  Created by Kabir Oberai on 12/10/19.
//  Copyright © 2019 Kabir Oberai. All rights reserved.
//

import Foundation

var sharedKeychainGroup: String? {
    ProcessInfo.processInfo.environment["XTOOL_SHARED_KEYCHAIN_GROUP"]
}

protocol EntitlementWithTeamOrBundleID: Entitlement {
    init(teamID: DeveloperServicesTeam.ID, bundleID: String)
}

extension ApplicationIdentifierEntitlement: EntitlementWithTeamOrBundleID {
    init(teamID: DeveloperServicesTeam.ID, bundleID: String) {
        self.rawValue = "\(teamID.rawValue).\(bundleID)"
    }
}

extension TeamIdentifierEntitlement: EntitlementWithTeamOrBundleID {
    init(teamID: DeveloperServicesTeam.ID, bundleID: String) {
        self.rawValue = teamID.rawValue
    }
}

extension KeychainAccessGroupsEntitlement: EntitlementWithTeamOrBundleID {
    init(teamID: DeveloperServicesTeam.ID, bundleID: String) {
        rawValue = ["\(teamID.rawValue).\(bundleID)"]
    }
}

extension Entitlements {

    public mutating func update(
        teamID: DeveloperServicesTeam.ID,
        bundleID: String,
        sharedGroup: String? = nil
    ) throws {
        let teamOrBundleIDTypes = EntitlementContainer.supportedTypes
            .compactMap { $0 as? EntitlementWithTeamOrBundleID.Type }
        let teamOrBundleIDSet = Set(teamOrBundleIDTypes.map(ObjectIdentifier.init))

        try updateEntitlements { entitlements in
            entitlements.removeAll { teamOrBundleIDSet.contains(ObjectIdentifier(type(of: $0))) }
            entitlements += teamOrBundleIDTypes.map { $0.init(teamID: teamID, bundleID: bundleID) }
            guard let sharedGroup else { return }
            let prefix = teamID.rawValue + "."
            guard sharedGroup.hasPrefix(prefix),
                  sharedGroup.dropFirst(prefix.count).wholeMatch(of: /[A-Za-z0-9-]+(?:[.][A-Za-z0-9-]+)*/) != nil,
                  let index = entitlements.firstIndex(where: { $0 is KeychainAccessGroupsEntitlement }),
                  var groups = entitlements[index] as? KeychainAccessGroupsEntitlement,
                  !groups.rawValue.contains(sharedGroup) else {
                throw Signer.Error.signer("Expected a distinct Keychain group prefixed by the signing team")
            }
            groups.rawValue.append(sharedGroup)
            entitlements[index] = groups
        }
    }

}
