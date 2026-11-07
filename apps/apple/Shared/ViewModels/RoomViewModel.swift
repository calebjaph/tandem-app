import AVFAudio
import Foundation
import LiveKit
import Observation
import OSLog

@MainActor
@Observable
final class RoomViewModel {
    // MARK: Identity and collaborators

    let access: RoomAccess
    let role: RoomRole
    let displayName: String
    let quality: StreamQuality
    let includeSystemAudio: Bool
    let autoPresentShare: Bool

    private let api: RoomAPIService
    private let onExit: @MainActor () -> Void
    @ObservationIgnored private var delegateProxy: RoomDelegateProxy!

    #if os(macOS)
    let macCapture = MacScreenCaptureController()
    #elseif os(iOS)
    let iosCapture = IOSScreenCaptureController()
    #endif

    // MARK: Observable session state

    private(set) var state: SessionState = .idle
    private(set) var room: Room?
    private(set) var participants: [ParticipantSummary] = []
    private(set) var chatMessages: [ChatMessage] = []
    private(set) var displayVideoTrack: VideoTrack?
    private(set) var localPreviewTrack: VideoTrack?
    private(set) var isSharing = false
    private(set) var isWaitingForBroadcast = false
    private(set) var sharingSourceLabel: String?
    private(set) var stats = SessionStats()
    private(set) var isMicrophoneEnabled = false
    private(set) var isMicrophoneTrackPublished = false
    private(set) var hasConnectedOnce = false

    var errorMessage: String?
    var statusMessage: String?
    var shouldPresentShareSheet = false
    var volume: Double = 1.0 {
        didSet {
            volume = min(max(volume, 0), 1)
            guard room != nil else { return }
            AudioManager.shared.mixer.outputVolume = Float(volume)
        }
    }

    private var statsTask: Task<Void, Never>?
    private var broadcastWaitTask: Task<Void, Never>?
    private var connectedAt: Date?
    private var isLeaving = false
    private var didAutoPresentShare = false
    private var lastNonZeroVolume: Double = 1.0

    init(
        access: RoomAccess,
        role: RoomRole,
        displayName: String,
        quality: StreamQuality,
        includeSystemAudio: Bool,
        autoPresentShare: Bool,
        api: RoomAPIService,
        onExit: @escaping @MainActor () -> Void
    ) {
        self.access = access
        self.role = role
        self.displayName = displayName
        self.quality = quality
        self.includeSystemAudio = includeSystemAudio
        self.autoPresentShare = autoPresentShare
        self.api = api
        self.onExit = onExit
        participants = access.room.participants ?? [
            ParticipantSummary(identity: access.participant.identity, name: displayName, role: role),
        ]
        SessionCredentialStore.save(token: access.sessionToken, roomID: access.room.id)
        delegateProxy = RoomDelegateProxy(session: self)
    }

    // MARK: Derived values

    var roomName: String { access.room.name }
    var hostName: String { access.room.hostName }
    var participantCount: Int { participants.count }
    var maxParticipants: Int { access.room.maxParticipants }
    var isHost: Bool { role == .host }
    var isMuted: Bool { volume == 0 }
    var isConnected: Bool { state.isActive }
    var isSystemAudioCarrierActive: Bool {
        includeSystemAudio && (isSharing || isWaitingForBroadcast)
    }

    var formattedInviteCode: String? {
        guard let code = access.room.inviteCode, code.count == 8 else { return access.room.inviteCode }
        return "\(code.prefix(4))-\(code.suffix(4))"
    }

    var shareText: String? {
        guard let code = formattedInviteCode else { return nil }
        let link = access.inviteLink.map { "\n\($0)" } ?? ""
        return "Te invito a mi sala de Tandem. Código: \(code)\(link)"
    }

    var isLive: Bool {
        if isSharing { return true }
        return displayVideoTrack != nil && role == .viewer
    }

    var waitingTitle: String {
        if role == .viewer {
            return "Esperando la transmisión"
        }
        if isWaitingForBroadcast {
            return "Iniciando transmisión"
        }
        return "Todo listo para compartir"
    }

    var waitingDetail: String {
        if role == .viewer {
            return "El anfitrión todavía no está compartiendo pantalla. La sala sigue conectada."
        }
        if isWaitingForBroadcast {
            return "Completa la autorización del sistema para comenzar."
        }
        return "Comparte una ventana o la pantalla completa para empezar el watch party."
    }

    var audioLimitationNote: String {
        #if os(iOS)
        "El audio de otras apps depende de iOS y de la app de origen. Tandem lo envía cuando el sistema lo permite, sin evadir DRM."
        #else
        "El audio del sistema se captura si macOS y la app de origen lo permiten. El contenido protegido con DRM puede aparecer en negro o sin audio."
        #endif
    }

    // MARK: Connection

    func connect() async {
        guard state == .idle || isFailedState else { return }

        state = .connecting
        errorMessage = nil
        statusMessage = nil

        let options = makeRoomOptions()
        let room = Room(delegate: delegateProxy, roomOptions: options)
        self.room = room

        do {
            try await room.connect(url: access.livekit.url, token: access.livekit.token)
            connectedAt = .now
            hasConnectedOnce = true
            AudioManager.shared.mixer.outputVolume = Float(volume)
            state = .connected
            refreshRoster()
            refreshTracks()
            startStatsPolling()
            await syncMicrophoneState()

            if isHost, autoPresentShare, !didAutoPresentShare {
                didAutoPresentShare = true
                shouldPresentShareSheet = true
            }
        } catch {
            handleDisconnected(error: error)
        }
    }

    func retryConnection() async {
        guard isFailedState || state == .disconnected else { return }
        await cleanUpMedia()
        await room?.disconnect()
        room = nil
        state = .idle
        await connect()
    }

    func leave() async {
        guard !isLeaving else { return }
        isLeaving = true
        state = .disconnected

        await stopSharing()

        if isHost {
            try? await api.end(roomID: access.room.id, sessionToken: access.sessionToken)
        } else {
            _ = try? await api.leave(roomID: access.room.id, sessionToken: access.sessionToken)
        }

        await cleanUpMedia()
        await room?.disconnect()
        room = nil
        SessionCredentialStore.remove(roomID: access.room.id)
        onExit()
    }

    func exitLocally() async {
        guard !isLeaving else { return }
        isLeaving = true
        await stopSharing()
        await cleanUpMedia()
        await room?.disconnect()
        room = nil
        SessionCredentialStore.remove(roomID: access.room.id)
        onExit()
    }

    func kick(_ participant: ParticipantSummary) async {
        guard isHost, !participant.role.isHost else { return }

        do {
            let updated = try await api.kick(
                roomID: access.room.id,
                sessionToken: access.sessionToken,
                identity: participant.identity
            )
            participants = updated.participants ?? participants.filter { $0.identity != participant.identity }
            statusMessage = "\(participant.name) fue expulsado de la sala."
        } catch {
            errorMessage = message(for: error)
        }
    }

    // MARK: Sharing

    #if os(macOS)
    func startSharing(source: MacShareSource) async {
        guard let room, !isSharing else { return }
        errorMessage = nil
        statusMessage = nil

        await syncMicrophoneState(screenShareActive: true)

        let options = ScreenShareCaptureOptions(
            dimensions: captureDimensions,
            fps: 30,
            showCursor: true,
            appAudio: includeSystemAudio
        )

        do {
            _ = try await macCapture.createPublication(
                room: room,
                source: source,
                options: options,
                publishOptions: makePublishOptions()
            )
            sharingSourceLabel = source.title
            isSharing = true
            state = .broadcasting
            refreshTracks()
        } catch {
            Logger(subsystem: "com.tandem.app", category: "capture")
                .error("macOS screen share failed: \(error.localizedDescription, privacy: .public)")
            await syncMicrophoneState(screenShareActive: false)
            if isLiveKitCancellation(error) {
                statusMessage = "Selección de pantalla cancelada."
            } else {
                errorMessage = message(for: error)
                state = .connected
            }
        }
    }
    #elseif os(iOS)
    func startSharing() async {
        guard let room, !isSharing, !isWaitingForBroadcast else { return }
        errorMessage = nil
        statusMessage = nil

        await syncMicrophoneState(screenShareActive: true)

        isWaitingForBroadcast = true
        if statusMessage == nil {
            statusMessage = "Completa la autorización de pantalla en el sistema."
        }

        do {
            let publication = try await iosCapture.start(room: room)
            if publication != nil {
                isWaitingForBroadcast = false
                isSharing = true
                sharingSourceLabel = "Pantalla compartida"
                state = .broadcasting
                refreshTracks()
            } else {
                scheduleBroadcastWaitTimeout()
            }
        } catch {
            isWaitingForBroadcast = false
            await syncMicrophoneState(screenShareActive: false)
            if isLiveKitCancellation(error) {
                statusMessage = "Selección de pantalla cancelada."
            } else {
                errorMessage = message(for: error)
            }
            state = .connected
        }
    }
    #endif

    func stopSharing() async {
        guard let room else { return }

        broadcastWaitTask?.cancel()
        broadcastWaitTask = nil
        isWaitingForBroadcast = false

        #if os(iOS)
        await iosCapture.stop(room: room)
        #else
        _ = try? await room.localParticipant.setScreenShare(enabled: false)
        #endif

        isSharing = false
        await syncMicrophoneState(screenShareActive: false)
        sharingSourceLabel = nil
        localPreviewTrack = nil
        refreshTracks()
        if !isLeaving, state == .broadcasting {
            state = .connected
        }
    }

    // MARK: Chat

    func sendChat(_ text: String) async {
        guard let room else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let envelope = ChatEnvelope(senderName: displayName, text: String(trimmed.prefix(500)))

        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(envelope)
            try await room.localParticipant.publish(
                data: data,
                options: DataPublishOptions(topic: Self.chatTopic, reliable: true)
            )
            appendChat(
                ChatMessage(
                    id: envelope.id,
                    senderIdentity: access.participant.identity,
                    senderName: displayName,
                    text: envelope.text,
                    sentAt: envelope.sentAt,
                    isMine: true
                )
            )
        } catch {
            errorMessage = "No se pudo enviar el mensaje. \(message(for: error))"
        }
    }

    func receiveChatData(_ data: Data, topic: String, participant: RemoteParticipant?) {
        guard topic == Self.chatTopic else { return }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard let envelope = try? decoder.decode(ChatEnvelope.self, from: data) else { return }
        let text = envelope.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        let identity = participant?.identity?.stringValue ?? ""
        appendChat(
            ChatMessage(
                id: envelope.id,
                senderIdentity: identity,
                senderName: participant?.name ?? envelope.senderName,
                text: String(text.prefix(500)),
                sentAt: envelope.sentAt,
                isMine: identity == access.participant.identity
            )
        )
    }

    // MARK: Audio controls

    func toggleMute() {
        if volume == 0 {
            volume = lastNonZeroVolume
        } else {
            lastNonZeroVolume = volume
            volume = 0
        }
    }

    func setVolume(_ value: Double) {
        volume = value
        if value > 0 { lastNonZeroVolume = value }
    }

    // MARK: Delegate handling

    func handleConnected() {
        guard !isLeaving else { return }
        hasConnectedOnce = true

        if state != .broadcasting {
            state = isSharing ? .broadcasting : .connected
        }

        if connectedAt == nil {
            connectedAt = .now
        }

        AudioManager.shared.mixer.outputVolume = Float(volume)
        startStatsPolling()
        refreshRoster()
        refreshTracks()
        Task { await syncMicrophoneState() }
    }

    func handleReconnecting() {
        guard !isLeaving else { return }
        state = .reconnecting
        statusMessage = "Reconectando con la sala…"
    }

    func handleDisconnected(error: Error?) {
        guard !isLeaving else { return }

        statsTask?.cancel()
        statsTask = nil
        broadcastWaitTask?.cancel()
        broadcastWaitTask = nil
        isSharing = false
        isWaitingForBroadcast = false
        localPreviewTrack = nil
        displayVideoTrack = nil
        isMicrophoneTrackPublished = false
        AudioManager.shared.mixer.micVolume = 1
        AudioManager.shared.mixer.appVolume = 1

        if let error {
            errorMessage = message(for: error)
        } else {
            errorMessage = "La conexión con la sala se cerró."
        }

        if hasConnectedOnce {
            state = .disconnected
        } else {
            state = .failed(errorMessage ?? "No se pudo conectar.")
        }
    }

    func refreshRoster() {
        guard let room else { return }

        var roster: [ParticipantSummary] = [
            ParticipantSummary(identity: access.participant.identity, name: displayName, role: role),
        ]

        for remote in room.remoteParticipants.values {
            let identity = remote.identity?.stringValue ?? UUID().uuidString
            roster.append(
                ParticipantSummary(
                    identity: identity,
                    name: remote.name ?? "Participante",
                    role: remoteRole(for: remote)
                )
            )
        }

        participants = roster.sorted {
            if $0.role != $1.role { return $0.role == .host }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private func remoteRole(for participant: RemoteParticipant) -> RoomRole {
        if let metadata = participant.metadata,
           let data = metadata.data(using: .utf8),
           let value = try? JSONDecoder().decode(ParticipantMetadata.self, from: data)
        {
            return value.role
        }

        let sources = participant.permissions.canPublishSources
        let canPublishScreen = sources.isEmpty || sources.contains(Track.Source.screenShareVideo.rawValue)
        return participant.permissions.canPublish && canPublishScreen ? .host : .viewer
    }

    func refreshTracks() {
        guard let room else { return }

        let remotePublications = room.remoteParticipants.values
            .flatMap(\.videoTracks)
            .compactMap { $0 as? RemoteTrackPublication }
            .filter { $0.source == .screenShareVideo }

        let remoteTrack = remotePublications
            .first(where: { !$0.isMuted })?
            .track as? VideoTrack

        let localPublication = room.localParticipant.localVideoTracks
            .first(where: { $0.source == .screenShareVideo })
        let localTrack = localPublication?.track as? VideoTrack

        if role == .viewer {
            displayVideoTrack = remoteTrack
        } else {
            displayVideoTrack = localTrack
        }

        localPreviewTrack = localTrack

        let nowSharing = localTrack != nil
        if nowSharing, !isSharing {
            isSharing = true
            state = .broadcasting
            isWaitingForBroadcast = false
            broadcastWaitTask?.cancel()
            Task { await syncMicrophoneState() }
        } else if !nowSharing, isSharing {
            isSharing = false
            sharingSourceLabel = nil
            if !isLeaving, state == .broadcasting {
                state = .connected
                statusMessage = "La transmisión terminó."
            }
            Task { await syncMicrophoneState(screenShareActive: false) }
        }

    }

    // MARK: Diagnostics / statistics

    private func startStatsPolling() {
        statsTask?.cancel()
        statsTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard let self, !Task.isCancelled else { return }
                self.updateStatistics()
            }
        }
    }

    private func updateStatistics() {
        guard let room else { return }

        let localTrack = room.localParticipant.localVideoTracks
            .first(where: { $0.source == .screenShareVideo })?
            .track as? LocalVideoTrack
        let remoteTrack = room.remoteParticipants.values
            .flatMap(\.videoTracks)
            .compactMap { $0 as? RemoteTrackPublication }
            .filter { $0.source == .screenShareVideo }
            .compactMap { $0.track as? RemoteVideoTrack }
            .first

        let localStats = localTrack?.statistics
        let remoteStats = remoteTrack?.statistics

        let outbound = localStats?.outboundRtpStream.first
        let remoteInbound = localStats?.remoteInboundRtpStream.first
        let inbound = remoteStats?.inboundRtpStream.first

        var updated = SessionStats()
        updated.bitrateKbps = outbound?.targetBitrate.map { Int(($0 / 1_000).rounded()) }
        updated.fps = outbound?.framesPerSecond ?? inbound?.framesPerSecond

        if let width = outbound?.frameWidth, let height = outbound?.frameHeight, width > 0, height > 0 {
            updated.resolution = "\(width) × \(height)"
        } else if let width = inbound?.frameWidth, let height = inbound?.frameHeight, width > 0, height > 0 {
            updated.resolution = "\(width) × \(height)"
        }

        if let rtt = remoteInbound?.roundTripTime {
            updated.rttMilliseconds = rtt * 1_000
        }

        if let jitter = inbound?.jitter ?? remoteInbound?.jitter {
            updated.jitterMilliseconds = jitter * 1_000
        }

        if let received = inbound?.packetsReceived, let lost = inbound?.packetsLost {
            let lostCount = UInt64(max(Int64(0), lost))
            let total = received + lostCount
            if total > 0 {
                updated.packetLossPercent = Double(lostCount) / Double(total) * 100
            }
        }

        updated.framesSent = outbound?.framesSent
        updated.framesReceived = inbound?.framesReceived
        updated.connectionDuration = connectedAt.map { Date().timeIntervalSince($0) } ?? 0
        updated.lastUpdated = .now
        stats = updated

        #if os(iOS)
        if isWaitingForBroadcast, iosCapture.isBroadcastExtensionActive {
            isWaitingForBroadcast = false
            statusMessage = "Transmisión iniciada."
            broadcastWaitTask?.cancel()
            refreshTracks()
        }
        #endif
    }

    // MARK: Helpers

    private static let chatTopic = "tandem.chat"

    private var isFailedState: Bool {
        if case .failed = state { return true }
        return false
    }

    private var captureDimensions: Dimensions {
        switch quality {
        case .p720:
            .h720_169
        case .p1080, .auto:
            .h1080_169
        }
    }

    private var captureBitrate: Int {
        switch quality {
        case .p720: 2_500_000
        case .p1080, .auto: 4_500_000
        }
    }

    private func makeRoomOptions() -> RoomOptions {
        let capture = ScreenShareCaptureOptions(
            dimensions: captureDimensions,
            fps: 30,
            showCursor: true,
            appAudio: includeSystemAudio
        )

        return RoomOptions(
            defaultScreenShareCaptureOptions: capture,
            defaultVideoPublishOptions: makePublishOptions(),
            adaptiveStream: true,
            dynacast: true,
            reportRemoteTrackStatistics: true
        )
    }

    private func makePublishOptions() -> VideoPublishOptions {
        VideoPublishOptions(
            screenShareEncoding: VideoEncoding(maxBitrate: captureBitrate, maxFps: 30),
            simulcast: false,
            preferredCodec: .h264,
            degradationPreference: .maintainResolution
        )
    }

    // MARK: Microphone

    func toggleMicrophone() async {
        guard room != nil else { return }
        errorMessage = nil

        if isMicrophoneEnabled {
            isMicrophoneEnabled = false
            await syncMicrophoneState()
            if isSystemAudioCarrierActive {
                statusMessage = "Micrófono silenciado. El audio del sistema continúa."
            } else {
                statusMessage = "Micrófono silenciado."
            }
        } else {
            let granted = await PermissionService.requestMicrophoneAccess()
            guard granted else {
                statusMessage = "Permiso de micrófono no concedido. Actívalo en los ajustes del sistema."
                return
            }

            isMicrophoneEnabled = true
            await syncMicrophoneState()
            if !isMicrophoneTrackPublished {
                isMicrophoneEnabled = false
                statusMessage = "No se pudo activar el micrófono."
            } else {
                statusMessage = "Micrófono activado."
            }
        }
    }

    private func syncMicrophoneState(screenShareActive: Bool? = nil) async {
        guard let room else { return }

        let sharing = screenShareActive ?? (isSharing || isWaitingForBroadcast)
        let carrier = includeSystemAudio && sharing
        let shouldPublish = isMicrophoneEnabled || carrier

        guard shouldPublish else {
            await unpublishMicrophoneTrack()
            AudioManager.shared.mixer.micVolume = 1
            AudioManager.shared.mixer.appVolume = 1
            return
        }

        if !hasMicrophonePublication {
            let granted = await PermissionService.requestMicrophoneAccess()
            guard granted else {
                if isMicrophoneEnabled {
                    isMicrophoneEnabled = false
                    statusMessage = "Permiso de micrófono no concedido. Actívalo en los ajustes del sistema."
                } else {
                    statusMessage = "Sin permiso de micrófono: el vídeo se comparte sin audio del sistema."
                }
                await unpublishMicrophoneTrack()
                return
            }

            do {
                try await room.localParticipant.setMicrophone(enabled: true)
                isMicrophoneTrackPublished = true
            } catch {
                Logger(subsystem: "com.tandem.app", category: "audio")
                    .error("microphone publication failed: \(error.localizedDescription, privacy: .public)")
                isMicrophoneTrackPublished = false
                if isMicrophoneEnabled {
                    isMicrophoneEnabled = false
                    statusMessage = "No se pudo activar el micrófono."
                } else {
                    statusMessage = "No se pudo activar el audio del sistema. El vídeo continúa sin audio."
                }
                return
            }
        } else {
            isMicrophoneTrackPublished = true
            if let publication = room.localParticipant.localAudioTracks.first(where: { $0.source == .microphone }),
               publication.isMuted
            {
                try? await publication.unmute()
            }
        }

        AudioManager.shared.mixer.appVolume = 1
        AudioManager.shared.mixer.micVolume = isMicrophoneEnabled ? 1 : 0
    }

    private var hasMicrophonePublication: Bool {
        room?.localParticipant.localAudioTracks.contains(where: { $0.source == .microphone }) == true
    }

    private func unpublishMicrophoneTrack() async {
        if let room, hasMicrophonePublication {
            _ = try? await room.localParticipant.setMicrophone(enabled: false)
        }
        isMicrophoneTrackPublished = false
        AudioManager.shared.mixer.micVolume = 1
    }

    private func scheduleBroadcastWaitTimeout() {
        broadcastWaitTask?.cancel()
        broadcastWaitTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 90_000_000_000)
            guard let self, !Task.isCancelled, self.isWaitingForBroadcast else { return }

            #if os(iOS)
            if !self.iosCapture.isBroadcastExtensionActive {
                self.isWaitingForBroadcast = false
                self.statusMessage = "No se inició la transmisión de pantalla."
                await self.syncMicrophoneState(screenShareActive: false)
            }
            #endif
        }
    }

    private func cleanUpMedia() async {
        statsTask?.cancel()
        statsTask = nil
        broadcastWaitTask?.cancel()
        broadcastWaitTask = nil
        isMicrophoneEnabled = false
        isMicrophoneTrackPublished = false
        if let room, hasMicrophonePublication {
            _ = try? await room.localParticipant.setMicrophone(enabled: false)
        }
        AudioManager.shared.mixer.micVolume = 1
        AudioManager.shared.mixer.appVolume = 1
        AudioManager.shared.mixer.outputVolume = 1
    }

    private func appendChat(_ message: ChatMessage) {
        if chatMessages.contains(where: { $0.id == message.id }) {
            return
        }
        chatMessages.append(message)
        if chatMessages.count > 200 {
            chatMessages.removeFirst(chatMessages.count - 200)
        }
    }

    private func isLiveKitCancellation(_ error: Error) -> Bool {
        (error as? LiveKitError)?.type == .cancelled
    }

    private func message(for error: Error) -> String {
        if let tandemError = error as? TandemError {
            return tandemError.localizedDescription
        }

        if let liveKitError = error as? LiveKitError {
            switch liveKitError.type {
            case .cancelled:
                return "Operación cancelada."
            case .roomDeleted:
                return "El anfitrión finalizó la sala."
            case .participantRemoved:
                return "Te expulsaron de la sala."
            case .insufficientPermissions:
                return "No tienes permiso para publicar en esta sala."
            case .deviceAccessDenied:
                return "Concede permiso de captura o micrófono en los ajustes del sistema."
            case .network, .serverPingTimedOut:
                return "Se perdió la conexión. Revisa tu red e inténtalo de nuevo."
            default:
                return liveKitError.localizedDescription
            }
        }

        return error.localizedDescription
    }
}


private struct ParticipantMetadata: Decodable {
    let role: RoomRole
}
