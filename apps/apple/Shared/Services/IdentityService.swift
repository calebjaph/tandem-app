import Foundation

struct IdentityService: Sendable {
    let installationID: String
    let suggestedDisplayName: String

    private static let installationIDKey = "tandem.installationID"

    init() {
        let defaults = UserDefaults.standard

        if let existing = defaults.string(forKey: Self.installationIDKey), !existing.isEmpty {
            installationID = existing
        } else {
            let generated = UUID().uuidString.lowercased()
            defaults.set(generated, forKey: Self.installationIDKey)
            installationID = generated
        }

        let stableSuffix = Self.stableSuffix(from: installationID)
        suggestedDisplayName = "Invitado \(stableSuffix)"
    }

    private static func stableSuffix(from value: String) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return String(format: "%04d", hash % 10_000)
    }
}
