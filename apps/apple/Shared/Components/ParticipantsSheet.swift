import SwiftUI

struct ParticipantsSheet: View {
    let participants: [ParticipantSummary]
    let canKick: Bool
    let onKick: (ParticipantSummary) async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var participantToKick: ParticipantSummary?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Participantes")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(TandemTheme.textPrimary)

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
                ForEach(participants) { participant in
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(TandemTheme.surface)
                                .frame(width: 34, height: 34)
                            Text(String(participant.name.prefix(1)).uppercased())
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(TandemTheme.textPrimary)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(participant.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(TandemTheme.textPrimary)
                            Text(participant.role.label)
                                .font(.system(size: 10))
                                .foregroundStyle(TandemTheme.textSecondary)
                        }

                        Spacer()

                        if canKick, participant.role == .viewer {
                            Button("Expulsar", role: .destructive) {
                                participantToKick = participant
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .buttonStyle(.borderless)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .scrollContentBackground(.hidden)
            .background(TandemTheme.background)

            TandemInfoBanner(
                message: canKick
                    ? "El anfitrión puede expulsar al espectador. La sesión expulsada se revoca en el servidor."
                    : "El anfitrión controla la sala y puede finalizarla en cualquier momento.",
                icon: "person.2"
            )
            .padding(16)
        }
        .tandemScreenBackground()
        .confirmationDialog(
            "¿Expulsar a \(participantToKick?.name ?? "este participante")?",
            isPresented: Binding(
                get: { participantToKick != nil },
                set: { if !$0 { participantToKick = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Expulsar", role: .destructive) {
                guard let participant = participantToKick else { return }
                Task {
                    await onKick(participant)
                    participantToKick = nil
                }
            }
        } message: {
            Text("Se desconectará de la sala inmediatamente.")
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
