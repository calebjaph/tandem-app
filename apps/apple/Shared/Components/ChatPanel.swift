import SwiftUI

struct ChatPanel: View {
    let messages: [ChatMessage]
    let onSend: (String) async -> Void

    @State private var draft = ""
    @State private var isSending = false
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(TandemTheme.textSecondary)
                    Text("Chat")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(TandemTheme.textPrimary)
                }

                Spacer()

                Text("\(messages.count)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(TandemTheme.textTertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            Divider().overlay(TandemTheme.border)

            ScrollViewReader { proxy in
                ScrollView {
                    if messages.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "bubble.left")
                                .font(.system(size: 20, weight: .light))
                                .foregroundStyle(TandemTheme.textTertiary)
                            Text("El chat de esta sala empieza aquí.")
                                .font(.system(size: 11))
                                .foregroundStyle(TandemTheme.textSecondary)
                            Text("Los mensajes desaparecen al terminar la sala.")
                                .font(.system(size: 10))
                                .foregroundStyle(TandemTheme.textTertiary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 48)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(messages) { message in
                                ChatBubble(message: message)
                                    .id(message.id)
                            }
                        }
                        .padding(16)
                    }
                }
                .onChange(of: messages.count) { _, _ in
                    guard let last = messages.last else { return }
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }

            Divider().overlay(TandemTheme.border)

            HStack(spacing: 10) {
                TextField("Escribe un mensaje", text: $draft, axis: .vertical)
                    .font(.system(size: 12))
                    .foregroundStyle(TandemTheme.textPrimary)
                    .textFieldStyle(.plain)
                    .lineLimit(1...4)
                    .focused($inputFocused)
                    .onSubmit(send)
                    .submitLabel(.send)

                Button(action: send) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(TandemTheme.background)
                        .frame(width: 28, height: 28)
                        .background(canSend ? TandemTheme.textPrimary : TandemTheme.surfaceHover)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
            }
            .padding(12)
        }
        .background(TandemTheme.backgroundElevated)
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending
    }

    private func send() {
        guard canSend else { return }
        let text = draft
        draft = ""

        Task {
            isSending = true
            await onSend(text)
            isSending = false
        }
    }
}

private struct ChatBubble: View {
    let message: ChatMessage

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(message.senderName)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(message.isMine ? TandemTheme.textSecondary : TandemTheme.textPrimary)
                Text(message.sentAt.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 9))
                    .foregroundStyle(TandemTheme.textTertiary)
            }

            Text(message.text)
                .font(.system(size: 12))
                .foregroundStyle(TandemTheme.textPrimary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(message.isMine ? TandemTheme.surfaceHover : TandemTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
