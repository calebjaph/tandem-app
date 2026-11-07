import SwiftUI

struct CreateRoomView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var viewModel = CreateRoomViewModel()
    @FocusState private var focusedField: Field?

    private enum Field {
        case roomName
        case displayName
    }

    var body: some View {
        @Bindable var viewModel = viewModel
        @Bindable var settings = app.settings

        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    headerRow

                    if let error = viewModel.errorMessage {
                        TandemErrorBanner(message: error) {
                            viewModel.errorMessage = nil
                        }
                    }

                    TandemTextField(title: "Nombre de la sala", hint: "Opcional. Puedes cambiarlo solo al crearla.") {
                        TextField("Cine del viernes", text: $viewModel.roomName)
                            .focused($focusedField, equals: .roomName)
                    }

                    TandemTextField(title: "Tu nombre", hint: "Visible para la otra persona en la sala y el chat.") {
                        TextField("Tu nombre", text: $settings.displayName)
                            .focused($focusedField, equals: .displayName)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SectionLabel(text: "Al entrar")

                        ForEach(CreateRoomViewModel.Intent.allCases) { intent in
                            IntentCard(
                                intent: intent,
                                isSelected: viewModel.intent == intent
                            ) {
                                viewModel.intent = intent
                            }
                        }
                    }

                    TandemInfoBanner(
                        message: "La sala es privada y temporal. El anfitrión recibe un código de invitación y puede finalizar la sala en cualquier momento.",
                        icon: "lock.shield"
                    )
                }
                .padding(24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)

            Divider().overlay(TandemTheme.border)

            VStack(spacing: 8) {
                Button {
                    Task { await createRoom() }
                } label: {
                    HStack {
                        if viewModel.isSubmitting {
                            ProgressView()
                                .controlSize(.small)
                                .tint(TandemTheme.background)
                        }
                        Text(viewModel.isSubmitting ? "Creando…" : "Crear sala privada")
                        Spacer()
                        Image(systemName: "arrow.right")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(TandemPrimaryButtonStyle())
                .disabled(viewModel.isSubmitting || app.settings.apiService == nil)

                if app.settings.apiService == nil {
                    Text("La dirección del servidor no es válida. Configúrala en Ajustes.")
                        .font(.system(size: 11))
                        .foregroundStyle(TandemTheme.danger)
                }
            }
            .padding(20)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .background(TandemTheme.backgroundElevated)
        }
        .tandemScreenBackground()
        #if os(macOS)
        .frame(minWidth: 540, idealWidth: 580, minHeight: 660)
        #endif
        .presentationDragIndicator(.hidden)
    }

    private var headerRow: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                TandemLogo(compact: true)
                    .padding(.bottom, 8)

                Text("Crear una sala")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(TandemTheme.textPrimary)

                Text("Tú decides qué compartir y cuándo. Nada se graba.")
                    .font(.system(size: 13))
                    .foregroundStyle(TandemTheme.textSecondary)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(TandemIconButtonStyle())
            .help("Cerrar")
        }
    }

    private func createRoom() async {
        guard let access = await viewModel.submit(
            api: app.settings.apiService,
            displayName: app.settings.normalizedDisplayName
        ) else {
            return
        }

        let sharesImmediately = viewModel.intent == .transmit
        dismiss()
        app.enterRoom(access: access, role: .host, autoPresentShare: sharesImmediately)
    }
}

private struct IntentCard: View {
    let intent: CreateRoomViewModel.Intent
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: intent.symbol)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isSelected ? TandemTheme.textPrimary : TandemTheme.textSecondary)
                    .frame(width: 38, height: 38)
                    .background(isSelected ? TandemTheme.surfaceHover : TandemTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(intent.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(TandemTheme.textPrimary)
                    Text(intent.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(TandemTheme.textSecondary)
                }

                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(isSelected ? TandemTheme.textPrimary : TandemTheme.textTertiary)
            }
            .padding(12)
            .background(isSelected ? TandemTheme.surface.opacity(0.75) : TandemTheme.backgroundElevated)
            .clipShape(RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous)
                    .strokeBorder(isSelected ? TandemTheme.borderStrong : TandemTheme.border, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
