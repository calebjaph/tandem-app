import SwiftUI

struct IOSShareIntroView: View {
    let viewModel: RoomViewModel
    let onStart: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Compartir pantalla")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(TandemTheme.textPrimary)

                    Text("Tandem captura únicamente lo que autorices en el selector del sistema. Puedes detener la transmisión en cualquier momento.")
                        .font(.system(size: 13))
                        .foregroundStyle(TandemTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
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
            .padding(24)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        IntroRow(
                            icon: "rectangle.inset.filled.and.person.filled",
                            title: viewModel.iosCapture.usesSystemContentPicker ? "Selector del sistema" : "Extensión de transmisión",
                            detail: viewModel.iosCapture.explanation
                        )

                        IntroRow(
                            icon: "waveform",
                            title: viewModel.includeSystemAudio ? "Audio del sistema disponible" : "Solo vídeo",
                            detail: viewModel.includeSystemAudio
                                ? viewModel.audioLimitationNote
                                : "Puedes activar el audio del sistema en Ajustes antes de crear otra sala."
                        )

                        IntroRow(
                            icon: "safari",
                            title: "Cambia a Safari o Chrome",
                            detail: viewModel.iosCapture.usesSystemContentPicker
                                ? "Después de elegir la pantalla, abre la app del contenido. La captura continúa en segundo plano mientras el sistema lo permita."
                                : "Después de iniciar la transmisión, cambia a Safari o Chrome. La extensión de ReplayKit mantiene la captura activa."
                        )

                        IntroRow(
                            icon: "lock.shield",
                            title: "Contenido protegido",
                            detail: "El contenido DRM puede aparecer en negro o sin audio. Tandem no evita protecciones del sistema."
                        )
                    }
                    .tandemCard(padding: 16)

                    if viewModel.isWaitingForBroadcast {
                        TandemInfoBanner(
                            message: "Completa el selector del sistema para comenzar. Si cancelas, la transmisión no se inicia y el micrófono auxiliar se libera.",
                            icon: "hourglass"
                        )
                    }

                    TandemInfoBanner(
                        message: "Al finalizar, Tandem detiene la captura, despublica las pistas y libera la cámara del sistema. Nada se guarda.",
                        icon: "stop.circle"
                    )
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }

            Divider().overlay(TandemTheme.border)

            VStack(spacing: 10) {
                Button {
                    onStart()
                } label: {
                    HStack {
                        Text(viewModel.iosCapture.usesSystemContentPicker ? "Elegir contenido" : "Iniciar transmisión")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(TandemPrimaryButtonStyle())

                Button("Cancelar") {
                    dismiss()
                }
                .buttonStyle(TandemSecondaryButtonStyle())
            }
            .padding(20)
            .background(TandemTheme.backgroundElevated)
        }
        .tandemScreenBackground()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

private struct IntroRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(TandemTheme.textSecondary)
                .frame(width: 30, height: 30)
                .background(TandemTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(TandemTheme.textPrimary)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(TandemTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
