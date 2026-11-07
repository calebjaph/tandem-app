import SwiftUI

struct RoomDiagnosticsSheet: View {
    let viewModel: RoomViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Diagnóstico de sala")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(TandemTheme.textPrimary)
                    Text("Métricas técnicas de WebRTC")
                        .font(.system(size: 10))
                        .foregroundStyle(TandemTheme.textSecondary)
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(TandemIconButtonStyle())
                .accessibilityLabel("Cerrar")
            }
            .padding(20)

            Divider().overlay(TandemTheme.border)

            List {
                Section("Sesión") {
                    row("Estado", viewModel.state.label)
                    row("Rol", viewModel.role.label)
                    row("Calidad solicitada", viewModel.quality.title)
                    row("Micrófono", viewModel.isMicrophoneEnabled ? "activo" : "silenciado")
                    row("Pista de micrófono", viewModel.isMicrophoneTrackPublished ? "publicada" : "no publicada")
                    row("Audio del sistema", viewModel.includeSystemAudio
                        ? (viewModel.isSystemAudioCarrierActive ? "activo durante la pantalla" : "en espera")
                        : "desactivado")
                    row("Duración", durationText)
                }

                Section("Video") {
                    row("Fuente", viewModel.sharingSourceLabel ?? "sin transmisión")
                    row("Resolución", viewModel.stats.resolution ?? "—")
                    row("FPS efectivo", viewModel.stats.fps.map { String(format: "%.1f", $0) } ?? "—")
                    row("Bitrate", viewModel.stats.bitrateKbps.map { "\($0) kbps" } ?? "—")
                    row("Frames enviados", viewModel.stats.framesSent.map(String.init) ?? "—")
                    row("Frames recibidos", viewModel.stats.framesReceived.map(String.init) ?? "—")
                }

                Section("Red") {
                    row("RTT", viewModel.stats.rttMilliseconds.map { "\(Int($0)) ms" } ?? "—")
                    row("Jitter", viewModel.stats.jitterMilliseconds.map { "\(Int($0)) ms" } ?? "—")
                    row("Pérdida", viewModel.stats.packetLossPercent.map { String(format: "%.2f %%", $0) } ?? "—")
                    row("Participantes", "\(viewModel.participantCount)/\(viewModel.maxParticipants)")
                }

                Section {
                    Text("Métricas de WebRTC. La latencia final depende de la red, del SFU y de la codificación del dispositivo. No se garantiza un valor inferior a un segundo en todas las condiciones.")
                        .font(.system(size: 11))
                        .foregroundStyle(TandemTheme.textSecondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(TandemTheme.background)
        }
        .tandemScreenBackground()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var durationText: String {
        let seconds = Int(viewModel.stats.connectionDuration)
        let minutes = seconds / 60
        return String(format: "%02d:%02d", minutes, seconds % 60)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(TandemTheme.textSecondary)
            Spacer()
            Text(value)
                .foregroundStyle(TandemTheme.textPrimary)
                .multilineTextAlignment(.trailing)
        }
        .font(.system(size: 12))
    }
}
