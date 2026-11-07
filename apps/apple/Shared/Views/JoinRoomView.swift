import SwiftUI

struct JoinRoomView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var viewModel: JoinRoomViewModel
    @FocusState private var codeFocused: Bool

    init(initialCode: String? = nil) {
        _viewModel = State(initialValue: JoinRoomViewModel(initialCode: initialCode))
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

                    TandemTextField(title: "Código de invitación", hint: "Ocho caracteres. No distingue mayúsculas de minúsculas.") {
                        TextField("ABCD-2345", text: Binding(
                            get: { viewModel.code },
                            set: { viewModel.updateCode($0) }
                        ))
                        .font(.system(size: 22, weight: .semibold, design: .monospaced))
                        .tracking(4)
                        .focused($codeFocused)
                        #if os(iOS)
                        .keyboardType(.asciiCapable)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        #endif
                    }

                    TandemTextField(title: "Tu nombre", hint: "Visible para el anfitrión y en el chat.") {
                        TextField("Tu nombre", text: $settings.displayName)
                    }

                    TandemInfoBanner(
                        message: "Entrarás como espectador. El anfitrión controla la transmisión y puede finalizar la sala.",
                        icon: "eye"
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
                    Task { await joinRoom() }
                } label: {
                    HStack {
                        if viewModel.isSubmitting {
                            ProgressView()
                                .controlSize(.small)
                                .tint(TandemTheme.background)
                        }
                        Text(viewModel.isSubmitting ? "Entrando…" : "Unirse a la sala")
                        Spacer()
                        Image(systemName: "arrow.right")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(TandemPrimaryButtonStyle())
                .disabled(!viewModel.canSubmit || app.settings.apiService == nil)
                .opacity(viewModel.canSubmit ? 1 : 0.55)
            }
            .padding(20)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .background(TandemTheme.backgroundElevated)
        }
        .tandemScreenBackground()
        #if os(macOS)
        .frame(minWidth: 540, idealWidth: 580, minHeight: 560)
        #endif
        .presentationDragIndicator(.hidden)
        .onAppear {
            codeFocused = viewModel.code.isEmpty
        }
    }

    private var headerRow: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                TandemLogo(compact: true)
                    .padding(.bottom, 8)

                Text("Unirse a una sala")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(TandemTheme.textPrimary)

                Text("Introduce el código privado que te compartió el anfitrión.")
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

    private func joinRoom() async {
        guard let access = await viewModel.submit(
            api: app.settings.apiService,
            displayName: app.settings.normalizedDisplayName
        ) else {
            return
        }

        dismiss()
        app.enterRoom(access: access, role: .viewer, autoPresentShare: false)
    }
}
