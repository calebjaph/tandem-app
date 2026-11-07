import SwiftUI

struct IOSRoomView: View {
    let viewModel: RoomViewModel

    @Environment(AppModel.self) private var app

    @State private var showChat = false
    @State private var showInvite = false
    @State private var showParticipants = false
    @State private var showShareIntro = false
    @State private var showDiagnostics = false
    @State private var showFullscreen = false
    @State private var showLeaveConfirmation = false

    var body: some View {
        ZStack {
            TandemTheme.background.ignoresSafeArea()

            stage
                .ignoresSafeArea()
                .overlay(alignment: .top) { topOverlay }
                .overlay(alignment: .bottom) { bottomOverlay }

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
        .statusBarHidden(false)
        .task {
            await viewModel.connect()
        }
        .onChange(of: viewModel.shouldPresentShareSheet) { _, shouldPresent in
            guard shouldPresent else { return }
            viewModel.shouldPresentShareSheet = false
            showShareIntro = true
        }
        .sheet(isPresented: $showChat) {
            ChatPanel(messages: viewModel.chatMessages) { text in
                await viewModel.sendChat(text)
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(TandemTheme.backgroundElevated)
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
                canKick: viewModel.isHost
            ) { participant in
                await viewModel.kick(participant)
            }
        }
        .sheet(isPresented: $showShareIntro) {
            IOSShareIntroView(viewModel: viewModel) {
                showShareIntro = false
                Task {
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    await viewModel.startSharing()
                }
            }
        }
        .sheet(isPresented: $showDiagnostics) {
            RoomDiagnosticsSheet(viewModel: viewModel)
        }
        .fullScreenCover(isPresented: $showFullscreen) {
            IOSFullscreenPlayerView(
                track: viewModel.displayVideoTrack,
                title: viewModel.roomName,
                isLive: viewModel.isLive
            )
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

    // MARK: Stage

    private var stage: some View {
        VideoStageView(track: viewModel.displayVideoTrack) {
            if viewModel.isHost {
                if viewModel.isWaitingForBroadcast {
                    WaitingStage(
                        title: "Esperando autorización",
                        detail: "Completa el selector del sistema para comenzar a compartir."
                    )
                } else {
                    WaitingStage(
                        title: viewModel.waitingTitle,
                        detail: viewModel.waitingDetail,
                        actionTitle: "Compartir pantalla"
                    ) {
                        showShareIntro = true
                    }
                }
            } else {
                WaitingStage(title: viewModel.waitingTitle, detail: viewModel.waitingDetail)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 0, style: .continuous))
    }

    // MARK: Overlays

    private var topOverlay: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    showLeaveConfirmation = true
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(TandemTheme.textPrimary)
                        .frame(width: 36, height: 36)
                        .background(.black.opacity(0.45))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.roomName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(TandemTheme.textPrimary)
                        .lineLimit(1)
                    Text("Anfitrión: \(viewModel.hostName)")
                        .font(.system(size: 9))
                        .foregroundStyle(TandemTheme.textSecondary)
                        .lineLimit(1)
                }

                LiveBadge(isLive: viewModel.isLive)

                Spacer()

                Button {
                    showParticipants = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text("\(viewModel.participantCount)")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(TandemTheme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.45))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Menu {
                    if viewModel.isHost {
                        Button {
                            showInvite = true
                        } label: {
                            Label("Invitar", systemImage: "person.crop.circle.badge.plus")
                        }
                    }
                    if app.settings.developerMode {
                        Button {
                            showDiagnostics = true
                        } label: {
                            Label("Diagnóstico", systemImage: "waveform.path.ecg")
                        }
                    }
                    if let code = viewModel.formattedInviteCode {
                        Button {
                            Clipboard.copy(code)
                        } label: {
                            Label("Copiar código", systemImage: "doc.on.doc")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(TandemTheme.textPrimary)
                        .frame(width: 36, height: 36)
                        .background(.black.opacity(0.45))
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal, 12)

            if let error = viewModel.errorMessage {
                TandemErrorBanner(message: error) {
                    viewModel.errorMessage = nil
                }
                .padding(.horizontal, 12)
            } else if let status = viewModel.statusMessage {
                HStack(spacing: 7) {
                    Image(systemName: "info.circle")
                    Text(status)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    Button {
                        viewModel.statusMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .buttonStyle(.plain)
                }
                .font(.system(size: 10))
                .foregroundStyle(TandemTheme.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.black.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.horizontal, 12)
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 22)
        .background {
            LinearGradient(
                colors: [.black.opacity(0.7), .black.opacity(0.25), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }

    private var bottomOverlay: some View {
        VStack(spacing: 12) {
            if viewModel.isSharing, viewModel.stats.hasVideoMetrics {
                HStack(spacing: 12) {
                    Text(viewModel.stats.resolution ?? "—")
                    Text(viewModel.stats.fps.map { String(format: "%.0f fps", $0) } ?? "—")
                    Text(viewModel.stats.bitrateKbps.map { "\($0) kbps" } ?? "—")
                }
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(TandemTheme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.black.opacity(0.45))
                .clipShape(Capsule())
            }

            HStack(spacing: 12) {
                Image(systemName: viewModel.isMuted ? "speaker.slash.fill" : "speaker.wave.1.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(TandemTheme.textSecondary)
                    .frame(width: 26)

                Slider(
                    value: Binding(
                        get: { viewModel.volume },
                        set: { viewModel.setVolume($0) }
                    ),
                    in: 0...1
                )
                .tint(TandemTheme.textPrimary)
                .opacity(viewModel.isMuted ? 0.35 : 1)

                Text("\(Int(viewModel.volume * 100))")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(TandemTheme.textTertiary)
                    .frame(width: 22, alignment: .trailing)
            }
            .padding(.horizontal, 18)

            HStack(spacing: 12) {
                ControlButton(icon: viewModel.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", isActive: viewModel.isMuted) {
                    viewModel.toggleMute()
                }

                ControlButton(icon: viewModel.isMicrophoneEnabled ? "mic.fill" : "mic.slash.fill", isActive: viewModel.isMicrophoneEnabled) {
                    Task { await viewModel.toggleMicrophone() }
                }

                ControlButton(icon: "bubble.left.and.bubble.right", isActive: showChat) {
                    showChat = true
                }

                if viewModel.isHost {
                    if viewModel.isSharing || viewModel.isWaitingForBroadcast {
                        ControlButton(icon: "stop.fill", isDestructive: true) {
                            Task { await viewModel.stopSharing() }
                        }
                    } else {
                        Button {
                            showShareIntro = true
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "rectangle.on.rectangle")
                                    .font(.system(size: 12, weight: .bold))
                                Text("Compartir")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(TandemTheme.background)
                            .padding(.horizontal, 16)
                            .frame(height: 44)
                            .background(TandemTheme.textPrimary)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                ControlButton(icon: "arrow.up.left.and.arrow.down.right", isActive: false) {
                    guard viewModel.displayVideoTrack != nil else { return }
                    showFullscreen = true
                }
                .opacity(viewModel.displayVideoTrack == nil ? 0.4 : 1)
            }
            .padding(.bottom, 8)
        }
        .padding(.top, 28)
        .padding(.bottom, 4)
        .background {
            LinearGradient(
                colors: [.clear, .black.opacity(0.55), .black.opacity(0.85)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }

    // MARK: Connection overlays

    private var connectingOverlay: some View {
        VStack(spacing: 14) {
            ProgressView()
            Text("Conectando a la sala…")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(TandemTheme.textSecondary)
        }
        .padding(24)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous))
    }

    private var reconnectingOverlay: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text("Reconectando…")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(TandemTheme.textPrimary)
            Text("Tandem intentará recuperar la conexión automáticamente.")
                .font(.system(size: 10))
                .foregroundStyle(TandemTheme.textSecondary)
        }
        .padding(22)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous))
    }

    private var failureOverlay: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(TandemTheme.danger)
            Text("No se pudo conectar")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(TandemTheme.textPrimary)
            Text(viewModel.errorMessage ?? "Revisa la red y la dirección del servidor.")
                .font(.system(size: 12))
                .foregroundStyle(TandemTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 280)

            VStack(spacing: 10) {
                Button("Reintentar") {
                    Task { await viewModel.retryConnection() }
                }
                .buttonStyle(TandemPrimaryButtonStyle())

                Button("Volver al inicio") {
                    Task { await viewModel.exitLocally() }
                }
                .buttonStyle(TandemSecondaryButtonStyle())
            }
        }
        .padding(28)
        .background(TandemTheme.backgroundElevated)
        .clipShape(RoundedRectangle(cornerRadius: TandemTheme.largeCornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TandemTheme.largeCornerRadius, style: .continuous)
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
                .font(.system(size: 12))
                .foregroundStyle(TandemTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 280)

            Button("Volver al inicio") {
                Task { await viewModel.exitLocally() }
            }
            .buttonStyle(TandemPrimaryButtonStyle())
        }
        .padding(28)
        .background(TandemTheme.backgroundElevated)
        .clipShape(RoundedRectangle(cornerRadius: TandemTheme.largeCornerRadius, style: .continuous))
    }

    private var leaveAlertTitle: String {
        viewModel.isHost ? "¿Finalizar la sala?" : "¿Salir de la sala?"
    }
}

private struct ControlButton: View {
    let icon: String
    var isActive = false
    var isDestructive = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isDestructive ? TandemTheme.danger : (isActive ? TandemTheme.background : TandemTheme.textPrimary))
                .frame(width: 44, height: 44)
                .background(isDestructive ? TandemTheme.danger.opacity(0.18) : (isActive ? TandemTheme.textPrimary : Color.black.opacity(0.45)))
                .clipShape(Circle())
                .overlay {
                    Circle().strokeBorder(TandemTheme.border, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
    }
}
