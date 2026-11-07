import Foundation
import Observation

@MainActor
@Observable
final class AppSettings {
    private enum Key {
        static let displayName = "tandem.displayName"
        static let apiBaseURL = "tandem.apiBaseURL"
        static let quality = "tandem.streamQuality"
        static let systemAudio = "tandem.includeSystemAudio"
        static let developerMode = "tandem.developerMode"
    }

    private let defaults: UserDefaults
    private let identity: IdentityService

    var displayName: String {
        didSet { defaults.set(displayName, forKey: Key.displayName) }
    }

    var apiBaseURLString: String {
        didSet { defaults.set(apiBaseURLString, forKey: Key.apiBaseURL) }
    }

    var streamQuality: StreamQuality {
        didSet { defaults.set(streamQuality.rawValue, forKey: Key.quality) }
    }

    var includeSystemAudio: Bool {
        didSet { defaults.set(includeSystemAudio, forKey: Key.systemAudio) }
    }

    var developerMode: Bool {
        didSet { defaults.set(developerMode, forKey: Key.developerMode) }
    }

    let installationID: String

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let identity = IdentityService()
        self.identity = identity
        installationID = identity.installationID

        let storedName = defaults.string(forKey: Key.displayName)?.trimmingCharacters(in: .whitespacesAndNewlines)
        displayName = (storedName?.isEmpty == false ? storedName! : identity.suggestedDisplayName)

        let configuredDefault = (Bundle.main.object(forInfoDictionaryKey: "TandemAPIBaseURL") as? String)
            ?? "http://127.0.0.1:8080"
        let storedURL = defaults.string(forKey: Key.apiBaseURL)?.trimmingCharacters(in: .whitespacesAndNewlines)
        apiBaseURLString = (storedURL?.isEmpty == false ? storedURL! : configuredDefault)

        if let rawQuality = defaults.string(forKey: Key.quality),
           let quality = StreamQuality(rawValue: rawQuality)
        {
            streamQuality = quality
        } else {
            streamQuality = .auto
        }

        if defaults.object(forKey: Key.systemAudio) == nil {
            includeSystemAudio = true
        } else {
            includeSystemAudio = defaults.bool(forKey: Key.systemAudio)
        }

        developerMode = defaults.bool(forKey: Key.developerMode)
    }

    var normalizedDisplayName: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? identity.suggestedDisplayName : String(trimmed.prefix(40))
    }

    var apiBaseURL: URL? {
        RoomAPIService.normalizeBaseURL(apiBaseURLString)
    }

    var apiService: RoomAPIService? {
        guard let apiBaseURL else { return nil }
        return RoomAPIService(baseURL: apiBaseURL)
    }

    func resetServerURL() {
        apiBaseURLString = (Bundle.main.object(forInfoDictionaryKey: "TandemAPIBaseURL") as? String)
            ?? "http://127.0.0.1:8080"
    }
}
