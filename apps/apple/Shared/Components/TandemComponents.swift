import SwiftUI

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// MARK: - Brand

struct TandemLogo: View {
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 10 : 14) {
            LogoMark(size: compact ? 34 : 50)
            Text("TANDEM")
                .font(.system(size: compact ? 20 : 28, weight: .semibold, design: .rounded))
                .tracking(compact ? 4 : 6)
                .foregroundStyle(TandemTheme.textPrimary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tandem")
    }
}

struct LogoMark: View {
    var size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(TandemTheme.textPrimary)

            HStack(spacing: size * 0.11) {
                Capsule()
                    .fill(TandemTheme.background)
                    .frame(width: size * 0.14, height: size * 0.49)
                Capsule()
                    .fill(TandemTheme.background)
                    .frame(width: size * 0.14, height: size * 0.31)
                    .offset(y: size * 0.09)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Status

struct StatusDot: View {
    var color: Color
    var size: CGFloat = 8
    var pulsing = false

    @State private var isPulsing = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay {
                if pulsing {
                    Circle()
                        .stroke(color.opacity(0.45), lineWidth: 1)
                        .scaleEffect(isPulsing ? 2.1 : 1)
                        .opacity(isPulsing ? 0 : 1)
                        .animation(.easeOut(duration: 1.8).repeatForever(autoreverses: false), value: isPulsing)
                }
            }
            .onAppear {
                isPulsing = pulsing
            }
    }
}

struct LiveBadge: View {
    var isLive: Bool
    var title: String?

    var body: some View {
        HStack(spacing: 7) {
            StatusDot(color: isLive ? TandemTheme.liveGreen : TandemTheme.textTertiary, size: 7, pulsing: isLive)
            Text(title ?? (isLive ? "LIVE" : "EN ESPERA"))
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(1.2)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(isLive ? TandemTheme.liveGreen : TandemTheme.textSecondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(TandemTheme.surface)
        .clipShape(Capsule())
        .overlay {
            Capsule().strokeBorder(isLive ? TandemTheme.liveGreen.opacity(0.28) : TandemTheme.border, lineWidth: 1)
        }
    }
}

struct ParticipantBadge: View {
    let count: Int
    let maximum: Int

    var body: some View {
        Label("\(count)/\(maximum)", systemImage: "person.2.fill")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(TandemTheme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(TandemTheme.surface)
            .clipShape(Capsule())
    }
}

// MARK: - Buttons

struct TandemPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(TandemTheme.background)
            .padding(.horizontal, 22)
            .frame(minHeight: 48)
            .background(isEnabled ? TandemTheme.textPrimary : TandemTheme.textTertiary)
            .clipShape(RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous))
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct TandemSecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(isEnabled ? TandemTheme.textPrimary : TandemTheme.textTertiary)
            .padding(.horizontal, 22)
            .frame(minHeight: 48)
            .background(TandemTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous)
                    .strokeBorder(TandemTheme.border, lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct TandemIconButtonStyle: ButtonStyle {
    var isActive = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(isActive ? TandemTheme.background : TandemTheme.textPrimary)
            .frame(width: 38, height: 38)
            .background(isActive ? TandemTheme.textPrimary : TandemTheme.surface)
            .clipShape(Circle())
            .overlay {
                Circle().strokeBorder(TandemTheme.border, lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct DestructiveButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(TandemTheme.danger)
            .padding(.horizontal, 16)
            .frame(minHeight: 40)
            .background(TandemTheme.danger.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous)
                    .strokeBorder(TandemTheme.danger.opacity(0.24), lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - Fields

struct TandemTextField<Content: View>: View {
    let title: String
    let hint: String?
    @ViewBuilder let content: Content

    init(title: String, hint: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.hint = hint
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(TandemTheme.textTertiary)

            content
                .font(.system(size: 15, weight: .medium))
                .textFieldStyle(.plain)
                .foregroundStyle(TandemTheme.textPrimary)
                .padding(.horizontal, 14)
                .frame(minHeight: 46)
                .background(TandemTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous)
                        .strokeBorder(TandemTheme.border, lineWidth: 1)
                }

            if let hint {
                Text(hint)
                    .font(.system(size: 11))
                    .foregroundStyle(TandemTheme.textTertiary)
            }
        }
    }
}

// MARK: - Feedback

struct TandemErrorBanner: View {
    let message: String
    var onDismiss: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(TandemTheme.danger)
                .font(.system(size: 13, weight: .semibold))

            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(TandemTheme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

            if let onDismiss {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(TandemTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(TandemTheme.danger.opacity(0.09))
        .clipShape(RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous)
                .strokeBorder(TandemTheme.danger.opacity(0.22), lineWidth: 1)
        }
    }
}

struct TandemInfoBanner: View {
    let message: String
    var icon = "info.circle"

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(TandemTheme.textSecondary)
                .font(.system(size: 13, weight: .semibold))
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(TandemTheme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(TandemTheme.surface.opacity(0.65))
        .clipShape(RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous))
    }
}

struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .tracking(1.2)
            .foregroundStyle(TandemTheme.textTertiary)
    }
}

// MARK: - Clipboard

enum Clipboard {
    static func copy(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}
