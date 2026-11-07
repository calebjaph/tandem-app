import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    var settings: AppSettings
    var serviceStatus: ServiceStatus = .unknown
    var activeRoom: RoomViewModel?
    var pendingJoinCode: String?
    var globalError: String?

    private var healthTask: Task<Void, Never>?

    init(settings: AppSettings = AppSettings()) {
        self.settings = settings
    }

    func refreshServiceStatus() async {
        guard let api = settings.apiService else {
            serviceStatus = ServiceStatus(level: .offline, message: "Configura una dirección de servidor válida.", livekitReady: false)
            return
        }

        if serviceStatus.level != .online {
            serviceStatus = .checking
        }

        do {
            let health = try await api.health()
            let livekitReady = health.services.livekit == "ok"

            if health.services.redis == "down" {
                serviceStatus = ServiceStatus(level: .offline, message: "El servicio no está disponible.", livekitReady: false)
            } else if !livekitReady {
                serviceStatus = ServiceStatus(level: .degraded, message: "API disponible, LiveKit no responde.", livekitReady: false)
            } else {
                serviceStatus = ServiceStatus(level: .online, message: "Servicio disponible", livekitReady: true)
            }
        } catch {
            serviceStatus = ServiceStatus(level: .offline, message: "Sin conexión con el servidor", livekitReady: false)
        }
    }

    func enterRoom(
        access: RoomAccess,
        role: RoomRole,
        autoPresentShare: Bool
    ) {
        guard let api = settings.apiService else {
            globalError = "La dirección del servidor no es válida."
            return
        }

        globalError = nil
        let viewModel = RoomViewModel(
            access: access,
            role: role,
            displayName: settings.normalizedDisplayName,
            quality: settings.streamQuality,
            includeSystemAudio: settings.includeSystemAudio,
            autoPresentShare: autoPresentShare,
            api: api
        ) { [weak self] in
            self?.activeRoom = nil
        }

        activeRoom = viewModel
    }

    #if DEBUG
    private var didAttemptDebugAutoJoin = false

    func attemptDebugAutoJoinIfNeeded() async {
        guard !didAttemptDebugAutoJoin, activeRoom == nil else { return }
        let environment = ProcessInfo.processInfo.environment
        guard let api = settings.apiService else { return }

        if environment["TANDEM_DEBUG_CREATE_ROOM"] == "1" {
            didAttemptDebugAutoJoin = true
            do {
                let access = try await api.createRoom(displayName: settings.normalizedDisplayName, name: "Sala de prueba")
                enterRoom(access: access, role: .host, autoPresentShare: true)
            } catch {
                globalError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            return
        }

        guard let code = environment["TANDEM_DEBUG_JOIN_CODE"], !code.isEmpty else {
            return
        }

        didAttemptDebugAutoJoin = true

        do {
            let access = try await api.joinRoom(code: code, displayName: settings.normalizedDisplayName)
            enterRoom(access: access, role: .viewer, autoPresentShare: false)
        } catch {
            globalError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
    #endif

    func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "tandem" else { return }

        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }

        if let code = components.queryItems?.first(where: { $0.name == "code" })?.value {
            let normalized = code
                .uppercased()
                .filter { $0.isLetter || $0.isNumber }
            guard normalized.count == 8 else { return }
            pendingJoinCode = normalized
        }
    }

    func clearPendingJoin() {
        pendingJoinCode = nil
    }
}
