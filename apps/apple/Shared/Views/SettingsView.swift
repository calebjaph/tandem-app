import AVFAudio
import LiveKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var versionTaps = 0
    @State private var isTestingService = false

    var body: some View {
        @Bindable var settings = app.settings

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header

                    SettingsCard(title: "Identidad") {
                        TandemTextField(title: "Nombre visible", hint: "No hay cuentas. Tu identidad es anónima y local.") {
                            TextField("Tu nombre", text: $settings.displayName)
                        }
                    }

                    SettingsCard(title: "Servicio") {
                        TandemTextField(
                            title: "Dirección del servidor",
                            hint: "Ejemplo: https://api.tudominio.com o http://192.168.1.20:8080 en desarrollo local."
                        ) {
                            TextField("http://127.0.0.1:8080", text: $settings.apiBaseURLString)
                                #if os(iOS)
                                .keyboardType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                #endif
                        }

                        if settings.apiBaseURL == nil {
                            Label("La dirección no es válida.", systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(TandemTheme.danger)
                        }

                        HStack(spacing: 10) {
                            Button {
                                Task { await testService() }
                            } label: {
                                HStack(spacing: 7) {
                                    if isTestingService {
                                        ProgressView().controlSize(.mini)
                                    }
                                    Text("Probar conexión")
                                }
                            }
                            .buttonStyle(TandemSecondaryButtonStyle())

                            Button("Restablecer") {
                                settings.resetServerURL()
                            }
                            .buttonStyle(TandemSecondaryButtonStyle())

                            Spacer()

                            HStack(spacing: 7) {
                                StatusDot(color: app.serviceStatus.level.color, size: 7, pulsing: app.serviceStatus.level == .online)
                                Text(app.serviceStatus.message)
                                    .font(.system(size: 10))
                                    .foregroundStyle(TandemTheme.textSecondary)
                            }
                        }
                    }

                    SettingsCard(title: "Transmisión") {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionLabel(text: "Calidad")

                            Picker("Calidad", selection: $settings.streamQuality) {
                                ForEach(StreamQuality.allCases) { quality in
                                    Text(quality.title).tag(quality)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()

                            Text(settings.streamQuality.detail)
                                .font(.system(size: 11))
                                .foregroundStyle(TandemTheme.textTertiary)
                        }

                        Toggle(isOn: $settings.includeSystemAudio) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Incluir audio del sistema")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(TandemTheme.textPrimary)
                                Text("El audio del sistema viaja por la pista de micrófono. Puedes hablar activando el micrófono dentro de la sala; usa auriculares para evitar eco.")
                                    .font(.system(size: 11))
                                    .foregroundStyle(TandemTheme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(TandemTheme.liveGreen)

                        if PermissionService.microphoneStatus != .granted {
                            Text("Permiso de micrófono: \(microphonePermissionLabel)")
                                .font(.system(size: 11))
                                .foregroundStyle(TandemTheme.textTertiary)
                        }

                        Text("La calidad se aplica al crear la siguiente sala. El contenido DRM no se puede capturar.")
                            .font(.system(size: 10))
                            .foregroundStyle(TandemTheme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if settings.developerMode {
                        SettingsCard(title: "Desarrollador") {
                            Toggle(isOn: $settings.developerMode) {
                                Text("Modo desarrollador")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(TandemTheme.textPrimary)
                            }
                            .tint(TandemTheme.liveGreen)

                            NavigationLink {
                                DiagnosticsView()
                                    .environment(app)
                            } label: {
                                HStack {
                                    Label("Panel técnico", systemImage: "waveform.path.ecg")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(TandemTheme.textPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(TandemTheme.textTertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Text("LiveKit SDK \(LiveKitSDK.version) · \(Bundle.main.appVersion)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(TandemTheme.textTertiary)
                        }
                    }

                    Button(role: .destructive) {
                        dismiss()
                    } label: {
                        Text("Cerrar")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(TandemSecondaryButtonStyle())

                    Button {
                        versionTaps += 1
                        if versionTaps >= 5 {
                            settings.developerMode = true
                            versionTaps = 0
                        }
                    } label: {
                        Text("TANDEM \(Bundle.main.appVersion) (\(Bundle.main.appBuild))")
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                            .tracking(1.5)
                            .foregroundStyle(TandemTheme.textTertiary)
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                    .accessibilityHint("Toca cinco veces para activar el modo desarrollador.")
                }
                .padding(24)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .tandemScreenBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Listo") { dismiss() }
                        .foregroundStyle(TandemTheme.textSecondary)
                }
            }
            #if os(macOS)
            .frame(minWidth: 580, idealWidth: 640, minHeight: 640)
            #endif
        }
        .presentationDragIndicator(.hidden)
        .task {
            await app.refreshServiceStatus()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            TandemLogo(compact: true)
                .padding(.bottom, 8)
            Text("Ajustes")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(TandemTheme.textPrimary)
            Text("Identidad anónima, servicio y preferencias de transmisión.")
                .font(.system(size: 13))
                .foregroundStyle(TandemTheme.textSecondary)
        }
    }

    private var microphonePermissionLabel: String {
        switch PermissionService.microphoneStatus {
        case .granted: "concedido"
        case .denied: "denegado"
        case .undetermined: "sin solicitar"
        @unknown default: "desconocido"
        }
    }

    private func testService() async {
        isTestingService = true
        defer { isTestingService = false }
        await app.refreshServiceStatus()
    }
}

private struct SettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionLabel(text: title)
            content
        }
        .tandemCard(padding: 18)
    }
}

extension Bundle {
    var appVersion: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }

    var appBuild: String {
        object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
}
