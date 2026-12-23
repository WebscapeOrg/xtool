import Foundation
import ArgumentParser
import XKit
import DeveloperAPI

struct DSDevicesCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "devices",
        abstract: "Interact with devices",
        subcommands: [
            DSDevicesListCommand.self,
            DSDevicesRegisterCommand.self,
        ],
        defaultSubcommand: DSDevicesListCommand.self
    )
}

struct DSDevicesListCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List devices"
    )

    func run() async throws {
        let client = DeveloperAPIClient(auth: try AuthToken.saved().authData())

        let devices = try await DeveloperAPIPages {
            try await client.devicesGetCollection().ok.body.json
        } next: {
            $0.links.next
        }
        .map(\.data)
        .reduce(into: [], +=)

        for device in devices {
            print("- id: \(device.id)")
            guard let attributes = device.attributes else {
                continue
            }

            if let name = attributes.name {
                print("  name: \(name)")
            }

            if let platform = attributes.platform {
                print("  platform: \(platform.rawValue)")
            }

            if let udid = attributes.udid {
                print("  udid: \(udid)")
            }

            if let deviceClass = attributes.deviceClass {
                print("  device class: \(deviceClass.rawValue)")
            }

            if let status = attributes.status {
                print("  status: \(status.rawValue)")
            }

            if let model = attributes.model {
                print("  model: \(model)")
            }

            if let addedDate = attributes.addedDate {
                print("  added date: \(addedDate.formatted(.dateTime))")
            }
        }
    }
}

struct DSDevicesRegisterCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "register",
        abstract: "Register a device by its UDID",
        discussion: "Apple frees a registered device's place in the account only once a year."
    )

    @Option(help: "The device's UDID") var udid: String
    @Option(help: "The name to list the device under") var name: String

    func run() async throws {
        let context = try SigningContext(
            auth: try AuthToken.saved().authData(),
            targetDevice: .init(udid: udid, name: name)
        )
        try await DeveloperServicesAddDeviceOperation(context: context).perform()
        print("\(name) is registered")
    }
}
