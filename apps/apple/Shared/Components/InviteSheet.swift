import SwiftUI

struct InviteSheet: View {
    let roomName: String
    let code: String
    let shareText: String?
    @Environment(\.dismiss) private var dismiss

    @State private var copiedCode = false
    @State private var copiedLink = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Invitar a la sala")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(TandemTheme.textPrimary)

                    Text(roomName)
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
                .accessibilityLabel("Cerrar")
            }
            .padding(24)

            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 8) {
                        Text(code)
                            .font(.system(size: 38, weight: .semibold, design: .monospaced))
                            .tracking(6)
                            .foregroundStyle(TandemTheme.textPrimary)
                            .textSelection(.enabled)

                        Text("Código privado de invitación")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(TandemTheme.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
                    .background(TandemTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous)
                            .strokeBorder(TandemTheme.border, lineWidth: 1)
                    }

                    VStack(spacing: 10) {
                        Button {
                            Clipboard.copy(code)
                            copiedCode = true
                            Task {
                                try? await Task.sleep(nanoseconds: 1_500_000_000)
                                copiedCode = false
                            }
                        } label: {
                            HStack {
                                Image(systemName: copiedCode ? "checkmark" : "doc.on.doc")
                                Text(copiedCode ? "Código copiado" : "Copiar código")
                                Spacer()
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(TandemPrimaryButtonStyle())

                        if let shareText {
                            ShareLink(item: shareText) {
                                HStack {
                                    Image(systemName: "square.and.arrow.up")
                                    Text("Compartir invitación")
                                    Spacer()
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(TandemSecondaryButtonStyle())

                            Button {
                                Clipboard.copy(shareText)
                                copiedLink = true
                                Task {
                                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                                    copiedLink = false
                                }
                            } label: {
                                HStack {
                                    Image(systemName: copiedLink ? "checkmark" : "link")
                                    Text(copiedLink ? "Invitación copiada" : "Copiar invitación completa")
                                    Spacer()
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(TandemSecondaryButtonStyle())
                        }
                    }

                    TandemInfoBanner(
                        message: "Comparte el código solo con la persona que quieres invitar. La sala admite hasta dos participantes y desaparece al finalizar.",
                        icon: "lock"
                    )
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .tandemScreenBackground()
        #if os(macOS)
        .frame(minWidth: 480, idealWidth: 520, minHeight: 560)
        #endif
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }
}
