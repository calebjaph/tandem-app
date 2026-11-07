import LiveKit
import SwiftUI

struct VideoStageView<Placeholder: View>: View {
    let track: VideoTrack?
    @ViewBuilder let placeholder: () -> Placeholder

    var body: some View {
        ZStack {
            Color.black

            if let track {
                SwiftUIVideoView(track, layoutMode: .fit)
                    .transition(.opacity)
            } else {
                placeholder()
                    .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous)
                .strokeBorder(TandemTheme.border, lineWidth: 1)
        }
        .animation(.easeInOut(duration: 0.25), value: track != nil)
    }
}

struct WaitingStage: View {
    let title: String
    let detail: String
    var actionTitle: String?
    var action: (() -> Void)?

    @State private var pulse = false

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .stroke(TandemTheme.border, lineWidth: 1)
                    .frame(width: 88, height: 88)

                Circle()
                    .stroke(TandemTheme.textTertiary.opacity(0.25), lineWidth: 1)
                    .frame(width: 88, height: 88)
                    .scaleEffect(pulse ? 1.35 : 0.85)
                    .opacity(pulse ? 0 : 1)
                    .animation(.easeOut(duration: 2.2).repeatForever(autoreverses: false), value: pulse)

                Image(systemName: "play.rectangle")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(TandemTheme.textSecondary)
            }

            VStack(spacing: 7) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(TandemTheme.textPrimary)

                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(TandemTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(TandemSecondaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { pulse = true }
    }
}

struct LiveOverlayBadge: View {
    let isLive: Bool

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(isLive ? TandemTheme.liveGreen : TandemTheme.textTertiary)
                .frame(width: 6, height: 6)
            Text(isLive ? "LIVE" : "STANDBY")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.2)
        }
        .foregroundStyle(isLive ? TandemTheme.liveGreen : TandemTheme.textSecondary)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(.black.opacity(0.55))
        .clipShape(Capsule())
        .overlay {
            Capsule().strokeBorder(isLive ? TandemTheme.liveGreen.opacity(0.3) : TandemTheme.border, lineWidth: 1)
        }
    }
}
