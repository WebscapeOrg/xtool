import DeveloperAPI
import Foundation
import Testing
@testable import XKit

@Test func signInWithAppleEntitlementMapsToDeveloperCapability() throws {
    let plist = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
        <key>com.apple.developer.applesignin</key>
        <array>
            <string>Default</string>
        </array>
    </dict>
    </plist>
    """

    let entitlements = try PropertyListDecoder().decode(
        Entitlements.self,
        from: Data(plist.utf8)
    )
    let signIn = try #require(
        entitlements.entitlements().compactMap { $0 as? SignInWithAppleEntitlement }.first
    )

    #expect(signIn.rawValue == ["Default"])
    #expect(signIn.capability.capabilityType.value1 == .appleIdAuth)
    #expect(signIn.capability.capabilityType.value2 == nil)
    #expect(signIn.capability.settings == nil)
    #expect(!signIn.capability.isFree)

    let heldSettings: [Components.Schemas.CapabilitySetting] = [
        .init(
            key: .init(.appleIdAuthAppConsent),
            options: [.init(key: .init(.primaryAppConsent), enabled: true)]
        )
    ]
    #expect(DeveloperServicesAddAppOperation.settings(heldSettings, cover: signIn.capability.settings ?? []))

    let encoded = try PropertyListEncoder().encode(entitlements)
    let dictionary = try #require(
        PropertyListSerialization.propertyList(from: encoded, format: nil) as? [String: Any]
    )
    #expect(dictionary[SignInWithAppleEntitlement.identifier] as? [String] == ["Default"])
}
