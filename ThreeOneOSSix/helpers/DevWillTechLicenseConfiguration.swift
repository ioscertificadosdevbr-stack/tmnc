import Foundation

enum DevWillTechLicenseConfiguration {
    static let isImplemented = true
    static let baseURL = URL(string: "https://devwill-wzlc7f5b.manus.space")!

    enum Plan: String, Codable, CaseIterable {
        case basic = "BASIC"
        case pro = "PRO"

        var keychainAccount: String { "activationTokens.\(rawValue.lowercased())" }
    }

    struct EffectivePermissions: Decodable, Equatable {
        let appAccess: Bool
        let basic: Bool
        let pro: Bool
        let visualMira: Bool
        let activation40: Bool
        let basicFiles: Bool
        let lobby: Bool
        let proFiles: Bool
        let allResources: Bool

        static let denied = EffectivePermissions(
            appAccess: false, basic: false, pro: false, visualMira: false,
            activation40: false, basicFiles: false, lobby: false,
            proFiles: false, allResources: false
        )

        var hasProFeatures: Bool { pro || lobby || proFiles || allResources }
        var hasBasicFeatures: Bool { basic || visualMira || activation40 || basicFiles }
    }
}
