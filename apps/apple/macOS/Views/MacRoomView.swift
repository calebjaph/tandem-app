import AppKit
import SwiftUI

struct MacRoomView: View {
    let viewModel: RoomViewModel

    @Environment(AppModel.self) private var app

    @State private var showChat = true
    @State private var showSourcePicker = false
    @State private var showInvite = false
    @State private var showParticipants = false
    @State private var showDiagnostics = false
    @State private var showLeaveConfirmation = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                header
                banners

                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        stage
                            .padding(.horizontal, 18)
                            .padding(.top, 14)

                        controls
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                    }

                    if showChat {
                        Divider().overlay(TandemTheme.border)
                        ChatPanel(messages: viewModel.chatMessages) { text in
                            await viewModel.sendChat(text)
                        }
                        .frame(width: 320)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
            }

            if viewModel.state == .connecting || viewModel.state == .idle {
                connectingOverlay
            }

            if viewModel.state == .reconnecting {
                reconnectingOverlay
            }

            if case .failed = viewModel.state {
                failureOverlay
            }

            if viewModel.state == .disconnected {
                disconnectedOverlay
            }
        }
        .tandemScreenBackground()
        .task {
            await viewModel.connect()
        }
        .onChange(of: viewModel.shouldPresentShareSheet) { _, shouldPresent in
            guard shouldPresent else { return }
            viewModel.shouldPresentShareSheet = false
            showSourcePicker = true
        }
        .sheet(isPresented: $showSourcePicker) {
            MacSourcePickerView(viewModel: viewModel)
        }
        .sheet(isPresented: $showInvite) {
            InviteSheet(
                roomName: viewModel.roomName,
                code: viewModel.formattedInviteCode ?? "—",
                shareText: viewModel.shareText
            )
        }
        .sheet(isPresented: $showParticipants) {
            ParticipantsSheet(
                participants: viewModel.participants,
                canKick: viewModel.isHost,
                onKick: { participant in
                    await viewModel.kick(participant)
                }
            )
        }
        .sheet(isPresented: $showDiagnostics) {
            RoomDiagnosticsSheet(viewModel: viewModel)
        }
        .alert(leaveAlertTitle, isPresented: $showLeaveConfirmation) {
            Button("Cancelar", role: .cancel) {}
            Button(viewModel.isHost ? "Finalizar sala" : "Salir", role: .destructive) {
                Task { await viewModel.leave() }
            }
        } message: {
            Text(viewModel.isHost
                ? "Se desconectará a todos los participantes y la sala se destruirá."
                : "Dejarás de ver la transmisión.")
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 14) {
            TandemLogo(compact: true)

            Rectangle()
                .fill(TandemTheme.border)
                .frame(width: 1, height: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.roomName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(TandemTheme.textPrimary)
                    .lineLimit(1)
                Text("Anfitrión: \(viewModel.hostName)")
                    .font(.system(size: 10))
                    .foregroundStyle(TandemTheme.textTertiary)
                    .lineLimit(1)
            }

            LiveBadge(isLive: viewModel.isLive)

            Button {
                showParticipants = true
            } label: {
                ParticipantBadge(count: viewModel.participantCount, maximum: viewModel.maxParticipants)
            }
            .buttonStyle(.plain)

            Spacer()

            if viewModel.isHost, let code = viewModel.formattedInviteCode {
                Button {
                    showInvite = true
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "number")
                            .font(.system(size: 10, weight: .semibold))
                        Text(code)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .tracking(1)
                    }
                    .foregroundStyle(TandemTheme.textPrimary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(TandemTheme.surface)
                    .clipShape(Capsule())
                    .overlay {
                        Capsule().strokeBorder(TandemTheme.border, lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
                .help("Invitar a la sala")
            }

            if viewModel.isHost {
                Button {
                    showInvite = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .buttonStyle(TandemIconButtonStyle())
                .help("Compartir invitación")
            }

            if app.settings.developerMode {
                Button {
                    showDiagnostics = true
                } label: {
                    Image(systemName: "waveform.path.ecg")
                }
                .buttonStyle(TandemIconButtonStyle())
                .help("Diagnóstico")
            }

            Button {
                toggleFullScreen()
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
            }
            .buttonStyle(TandemIconButtonStyle())
            .help("Pantalla completa")

            Button {
                showLeaveConfirmation = true
            } label: {
                Text(viewModel.isHost ? "Finalizar" : "Salir")
            }
            .buttonStyle(DestructiveButtonStyle())
        }
        .padding(.horizontal, 18)
        .padding(.top, 34)
        .padding(.bottom, 12)
        .background(TandemTheme.backgroundElevated.opacity(0.7))
    }

    // MARK: Stage

    private var stage: some View {
        VideoStageView(track: viewModel.displayVideoTrack) {
            if viewModel.isHost {
                if viewModel.isSharing || viewModel.isWaitingForBroadcast {
                    WaitingStage(
                        title: "Preparando la vista previa",
                        detail: "La transmisión se está publicando. La ventana compartida aparecerá aquí."
                    )
                } else {
                    WaitingStage(
                        title: viewModel.waitingTitle,
                        detail: viewModel.waitingDetail,
                        actionTitle: "Compartir pantalla"
                    ) {
                        showSourcePicker = true
                    }
                }
            } else {
                WaitingStage(title: viewModel.waitingTitle, detail: viewModel.waitingDetail)
            }
        }
        .overlay(alignment: .topLeading) {
            HStack(spacing: 8) {
                LiveOverlayBadge(isLive: viewModel.isLive)
                if viewModel.isSharing, let source = viewModel.sharingSourceLabel {
                    Text(source)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(TandemTheme.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(.black.opacity(0.55))
                        .clipShape(Capsule())
                }
            }
            .padding(12)
        }
        .overlay(alignment: .bottomLeading) {
            if viewModel.isSharing, viewModel.stats.hasVideoMetrics {
                HStack(spacing: 12) {
                    metric(viewModel.stats.resolution ?? "—", icon: "rectangle")
                    metric(viewModel.stats.fps.map { String(format: "%.0f fps", $0) } ?? "—", icon: "speedometer")
                    metric(viewModel.stats.bitrateKbps.map { "\($0) kbps" } ?? "—", icon: "arrow.up.circle")
                    metric("\(viewModel.participantCount - 1) espectador\(viewModel.participantCount - 1 == 1 ? "" : "es")", icon: "eye")
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(.black.opacity(0.55))
                .clipShape(Capsule())
                .padding(12)
            }
        }
    }

    private func metric(_ value: String, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .semibold))
            Text(value)
                .font(.system(size: 9, weight: .medium, design: .monospaced))
        }
        .foregroundStyle(TandemTheme.textSecondary)
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 12) {
            Button {
                viewModel.toggleMute()
            } label: {
                Image(systemName: viewModel.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
            }
            .buttonStyle(TandemIconButtonStyle(isActive: viewModel.isMuted))
            .help(viewModel.isMuted ? "Activar sonido" : "Silenciar")

            Slider(
                value: Binding(
                    get: { viewModel.volume },
                    set: { viewModel.setVolume($0) }
                ),
                in: 0...1
            )
            .frame(width: 110)
            .tint(TandemTheme.textPrimary)
            .opacity(viewModel.isMuted ? 0.4 : 1)

            Button {
                Task { await viewModel.toggleMicrophone() }
            } label: {
                Image(systemName: viewModel.isMicrophoneEnabled ? "mic.fill" : "mic.slash.fill")
            }
            .buttonStyle(TandemIconButtonStyle(isActive: viewModel.isMicrophoneEnabled))
            .help(viewModel.isMicrophoneEnabled ? "Silenciar micrófono" : "Activar micrófono")
            .disabled(!viewModel.isConnected)
            .opacity(viewModel.isConnected ? 1 : 0.45)

            Spacer()

            if viewModel.isHost {
                Button {
                    if viewModel.isSharing || viewModel.isWaitingForBroadcast {
                        Task { await viewModel.stopSharing() }
                    } else {
                        showSourcePicker = true
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: viewModel.isSharing ? "stop.fill" : "rectangle.on.rectangle")
                            .font(.system(size: 10, weight: .bold))
                        Text(viewModel.isSharing || viewModel.isWaitingForBroadcast ? "Detener transmisión" : "Compartir pantalla")
                    }
                }
                .buttonStyle(viewModel.isSharing ? AnyButtonStyle(DestructiveButtonStyle()) : AnyButtonStyle(TandemSecondaryButtonStyle()))
            } else {
                Text(viewModel.displayVideoTrack == nil ? "Esperando al anfitrión…" : "Viendo la transmisión")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(TandemTheme.textSecondary)
            }

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showChat.toggle()
                }
            } label: {
                Image(systemName: "bubble.left.and.bubble.right")
            }
            .buttonStyle(TandemIconButtonStyle(isActive: showChat))
            .help("Chat")

            Button {
                showParticipants = true
            } label: {
                Image(systemName: "person.2")
            }
            .buttonStyle(TandemIconButtonStyle())
            .help("Participantes")

            if viewModel.isHost {
                Button {
                    showInvite = true
                } label: {
                    Image(systemName: "person.crop.circle.badge.plus")
                }
                .buttonStyle(TandemIconButtonStyle())
                .help("Invitar")
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Banners and overlays

    @ViewBuilder
    private var banners: some View {
        if let error = viewModel.errorMessage {
            TandemErrorBanner(message: error) {
                viewModel.errorMessage = nil
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
        }

        if let status = viewModel.statusMessage, viewModel.errorMessage == nil {
            HStack(spacing: 8) {
                Image(systemName: "info.circle")
                    .font(.system(size: 11))
                Text(status)
                    .font(.system(size: 11))
                Spacer()
                Button {
                    viewModel.statusMessage = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(TandemTheme.textSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(TandemTheme.surface.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 18)
            .padding(.top, 8)
        }
    }

    private var connectingOverlay: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.small)
            Text("Conectando a la sala…")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(TandemTheme.textSecondary)
        }
        .padding(28)
        .background(.ultraThinMaterial.opacity(0.9))
        .clipShape(RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous)
                .strokeBorder(TandemTheme.border, lineWidth: 1)
        }
    }

    private var reconnectingOverlay: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.small)
            Text("Reconectando…")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(TandemTheme.textPrimary)
            Text("La sala sigue abierta. Tandem intentará recuperar la conexión.")
                .font(.system(size: 10))
                .foregroundStyle(TandemTheme.textSecondary)
        }
        .padding(24)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous))
    }

    private var failureOverlay: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(TandemTheme.danger)
            Text("No se pudo conectar")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(TandemTheme.textPrimary)
            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(TandemTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }
            HStack {
                Button("Reintentar") {
                    Task { await viewModel.retryConnection() }
                }
                .buttonStyle(TandemPrimaryButtonStyle())

                Button("Salir") {
                    Task { await viewModel.exitLocally() }
                }
                .buttonStyle(TandemSecondaryButtonStyle())
            }
        }
        .padding(28)
        .background(TandemTheme.backgroundElevated)
        .clipShape(RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous)
                .strokeBorder(TandemTheme.border, lineWidth: 1)
        }
    }

    private var disconnectedOverlay: some View {
        VStack(spacing: 14) {
            Image(systemName: "rectangle.slash")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(TandemTheme.textSecondary)
            Text("La sala terminó")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(TandemTheme.textPrimary)
            Text(viewModel.errorMessage ?? "El anfitrión finalizó la sala o se perdió la conexión.")
                .font(.system(size: 11))
                .foregroundStyle(TandemTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)

            Button("Volver al inicio") {
                Task { await viewModel.exitLocally() }
            }
            .buttonStyle(TandemPrimaryButtonStyle())
        }
        .padding(28)
        .background(TandemTheme.backgroundElevated)
        .clipShape(RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous)
                .strokeBorder(TandemTheme.border, lineWidth: 1)
        }
    }

    private var leaveAlertTitle: String {
        viewModel.isHost ? "¿Finalizar la sala?" : "¿Salir de la sala?"
    }

    private func toggleFullScreen() {
        NSApp.keyWindow?.toggleFullScreen(nil)
    }
}

private struct AnyButtonStyle: ButtonStyle {
    private let bodyClosure: (Configuration) -> AnyView

    init<S: ButtonStyle>(_ style: S) {
        bodyClosure = { configuration in
            AnyView(style.makeBody(configuration: configuration))
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        bodyClosure(configuration)
    }
}
