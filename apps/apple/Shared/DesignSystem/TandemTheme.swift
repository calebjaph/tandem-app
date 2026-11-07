import SwiftUI

enum TandemTheme {
    static let background = Color(hex: 0x0B0B0D)
    static let backgroundElevated = Color(hex: 0x151518)
    static let surface = Color(hex: 0x1B1B1F)
    static let surfaceHover = Color(hex: 0x242428)
    static let border = Color.white.opacity(0.09)
    static let borderStrong = Color.white.opacity(0.16)
    static let textPrimary = Color(hex: 0xF5F5F7)
    static let textSecondary = Color(hex: 0x93939A)
    static let textTertiary = Color(hex: 0x6C6C73)
    static let liveGreen = Color(hex: 0x3DDC84)
    static let warning = Color(hex: 0xE6B450)
    static let danger = Color(hex: 0xFF6B6B)

    static let cornerRadius: CGFloat = 16
    static let smallCornerRadius: CGFloat = 12
    static let largeCornerRadius: CGFloat = 22

    static let pagePadding: CGFloat = 28
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

extension View {
    func tandemCard(padding: CGFloat = 20) -> some View {
        self
            .padding(padding)
            .background(TandemTheme.backgroundElevated)
            .clipShape(RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: TandemTheme.cornerRadius, style: .continuous)
                    .strokeBorder(TandemTheme.border, lineWidth: 1)
            }
    }

    func tandemScreenBackground() -> some View {
        self.background(TandemTheme.background.ignoresSafeArea())
    }
}
