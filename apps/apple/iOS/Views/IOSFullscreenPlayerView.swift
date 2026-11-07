import LiveKit
import SwiftUI

struct IOSFullscreenPlayerView: View {
    let track: VideoTrack?
    let title: String
    let isLive: Bool

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let track {
                SwiftUIVideoView(track, layoutMode: .fit)
                    .ignoresSafeArea()
            } else {
                WaitingStage(
                    title: "Esperando la transmisión",
                    detail: "El anfitrión todavía no está compartiendo pantalla."
                )
            }

            VStack {
                HStack(spacing: 12) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(TandemTheme.textPrimary)
                            .frame(width: 36, height: 36)
                            .background(.black.opacity(0.45))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(TandemTheme.textPrimary)
                            .lineLimit(1)
                        Text("Pantalla completa")
                            .font(.system(size: 9))
                            .foregroundStyle(TandemTheme.textSecondary)
                    }

                    Spacer()

                    LiveBadge(isLive: isLive)
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)

                Spacer()
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
    }
}
