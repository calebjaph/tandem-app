import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var app

    @State private var showCreateRoom = false
    @State private var showJoinRoom = false
    @State private var showSettings = false
    @State private var joinInitialCode: String?

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                topBar

                if horizontalSizeClass == .regular {
                    HStack(alignment: .center, spacing: 64) {
                        hero
                            .frame(maxWidth: 500, alignment: .leading)
                        featurePanel
                            .frame(maxWidth: 420)
                    }
                    .padding(.horizontal, 56)
                    .padding(.top, 48)
                } else {
                    VStack(spacing: 36) {
                        hero
                        featurePanel
                    }
                    .padding(.horizontal, TandemTheme.pagePadding)
                    .padding(.top, 36)
                }

                Spacer(minLength: 48)

                footer
                    .padding(.horizontal, TandemTheme.pagePadding)
                    .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 700)
        }
        .scrollBounceBehavior(.basedOnSize)
        .tandemScreenBackground()
        .sheet(isPresented: $showCreateRoom) {
            CreateRoomView()
                .environment(app)
        }
        .sheet(isPresented: $showJoinRoom) {
            JoinRoomView(initialCode: joinInitialCode)
                .environment(app)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environment(app)
        }
        .onChange(of: app.pendingJoinCode) { _, code in
            guard let code else { return }
            joinInitialCode = code
            showJoinRoom = true
            app.clearPendingJoin()
        }
        .onAppear {
            if let code = app.pendingJoinCode {
                joinInitialCode = code
                showJoinRoom = true
                app.clearPendingJoin()
            }
        }
        .task(id: app.settings.apiBaseURLString) {
            await app.refreshServiceStatus()
            #if DEBUG
            await app.attemptDebugAutoJoinIfNeeded()
            #endif
        }
    }

    // MARK: Layout

    private var topBar: some View {
        HStack {
            TandemLogo(compact: true)

            Spacer()

            HStack(spacing: 10) {
                Text(app.settings.normalizedDisplayName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(TandemTheme.textSecondary)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(TandemTheme.surface)
                    .clipShape(Capsule())

                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .buttonStyle(TandemIconButtonStyle())
                .help("Ajustes")
                .accessibilityLabel("Ajustes")
            }
        }
        .padding(.horizontal, TandemTheme.pagePadding)
        .padding(.top, 24)
        .padding(.bottom, 8)
        #if os(macOS)
        .padding(.top, 36)
        #endif
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 26) {
            TandemLogo()

            VStack(alignment: .leading, spacing: 14) {
                Text("Watch together.\nAnywhere.")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .tracking(-1.4)
                    .foregroundStyle(TandemTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .minimumScaleFactor(0.7)

                Text("Transmite tu pantalla o una ventana desde tu Mac o iPhone. Una sala privada, un código corto y una experiencia nativa, sin cuentas ni ruido.")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(TandemTheme.textSecondary)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 12) {
                Button {
                    showCreateRoom = true
                } label: {
                    HStack {
                        Text("Crear sala")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(TandemPrimaryButtonStyle())

                Button {
                    joinInitialCode = nil
                    showJoinRoom = true
                } label: {
                    HStack {
                        Text("Unirse a sala")
                        Spacer()
                        Image(systemName: "number")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(TandemSecondaryButtonStyle())
            }
            .frame(maxWidth: 360)

            HStack(spacing: 16) {
                PrivacyChip(icon: "lock.fill", title: "Privado")
                PrivacyChip(icon: "eye.slash.fill", title: "Sin grabaciones")
                PrivacyChip(icon: "person.2.fill", title: "Hasta \(2) personas")
            }
        }
    }

    private var featurePanel: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                LiveBadge(isLive: false, title: "SALA PRIVADA")
                Spacer()
                Image(systemName: "rectangle.on.rectangle")
                    .foregroundStyle(TandemTheme.textTertiary)
            }

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Una ventana.")
                    Text("Dos dispositivos.")
                }
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .foregroundStyle(TandemTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

                Text("WebRTC de baja latencia sobre LiveKit, captura nativa mediante ScreenCaptureKit y audio del sistema cuando el sistema operativo lo permite.")
                    .font(.system(size: 13))
                    .foregroundStyle(TandemTheme.textSecondary)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 0) {
                FeatureRow(icon: "display", title: "Pantalla o ventana", detail: "Safari, Chrome y apps compatibles")
                Divider().overlay(TandemTheme.border)
                FeatureRow(icon: "waveform", title: "Audio y voz", detail: "Audio del sistema y micrófono opcional")
                Divider().overlay(TandemTheme.border)
                FeatureRow(icon: "lock.shield", title: "Tokens del servidor", detail: "Claves privadas fuera de la app")
            }

            Text("El contenido protegido por DRM puede quedar bloqueado. Tandem no evade protecciones.")
                .font(.system(size: 10))
                .foregroundStyle(TandemTheme.textTertiary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .tandemCard(padding: 24)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button {
                Task { await app.refreshServiceStatus() }
            } label: {
                HStack(spacing: 9) {
                    StatusDot(
                        color: app.serviceStatus.level.color,
                        size: 7,
                        pulsing: app.serviceStatus.level == .online
                    )
                    Text(app.serviceStatus.message)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(TandemTheme.textSecondary)
                    if app.serviceStatus.level == .checking {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Comprobar el servicio")

            Spacer()

            Text("TANDEM · 0.1.0")
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .tracking(1.5)
                .foregroundStyle(TandemTheme.textTertiary)
        }
    }

    private var background: some View {
        ZStack {
            TandemTheme.background

            Circle()
                .fill(Color.white.opacity(0.035))
                .frame(width: 620, height: 620)
                .blur(radius: 120)
                .offset(x: 220, y: -220)

            Circle()
                .fill(TandemTheme.liveGreen.opacity(0.035))
                .frame(width: 420, height: 420)
                .blur(radius: 140)
                .offset(x: -260, y: 260)
        }
        .ignoresSafeArea()
    }
}

private struct PrivacyChip: View {
    let icon: String
    let title: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
            Text(title)
                .font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(TandemTheme.textSecondary)
    }
}

private struct FeatureRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(TandemTheme.textSecondary)
                .frame(width: 28, height: 28)
                .background(TandemTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(TandemTheme.textPrimary)
                Text(detail)
                    .font(.system(size: 10))
                    .foregroundStyle(TandemTheme.textTertiary)
            }

            Spacer()
        }
        .padding(.vertical, 11)
    }
}
