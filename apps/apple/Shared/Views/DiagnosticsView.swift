import AVFAudio
import LiveKit
import SwiftUI

struct DiagnosticsView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        List {
            Section("Aplicación") {
                diagnosticRow("Versión", "\(Bundle.main.appVersion) (\(Bundle.main.appBuild))")
                diagnosticRow("LiveKit SDK", LiveKitSDK.version)
                diagnosticRow("Identidad de instalación", shortInstallationID)
                diagnosticRow("Servidor", app.settings.apiBaseURLString)
            }

            Section("Servicio") {
                diagnosticRow("Estado", app.serviceStatus.message)
                diagnosticRow("LiveKit", app.serviceStatus.livekitReady ? "disponible" : "no disponible")
                Button("Comprobar de nuevo") {
                    Task { await app.refreshServiceStatus() }
                }
            }

            Section("Permisos") {
                diagnosticRow("Micrófono", microphoneLabel)
                #if os(macOS)
                diagnosticRow("Grabación de pantalla", PermissionService.hasScreenCaptureAccess ? "concedido" : "pendiente")
                #endif
                Text("Tandem no graba ni almacena video o audio. Los permisos se gestionan en Ajustes del Sistema.")
                    .font(.system(size: 11))
                    .foregroundStyle(TandemTheme.textSecondary)
            }

            Section("Transporte") {
                Text("Video y audio viajan por WebRTC (LiveKit). La API solo crea salas y firma tokens de corta duración. Esta versión no añade E2EE por encima de WebRTC.")
                    .font(.system(size: 12))
                    .foregroundStyle(TandemTheme.textSecondary)
                Text("Sin E2EE adicional, el SFU autohospedado puede procesar el media. No se promete cifrado de extremo a extremo.")
                    .font(.system(size: 11))
                    .foregroundStyle(TandemTheme.textTertiary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(TandemTheme.background)
        .navigationTitle("Panel técnico")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var shortInstallationID: String {
        String(app.settings.installationID.prefix(8)) + "…"
    }

    private var microphoneLabel: String {
        switch PermissionService.microphoneStatus {
        case .granted: "concedido"
        case .denied: "denegado"
        case .undetermined: "sin solicitar"
        @unknown default: "desconocido"
        }
    }

    private func diagnosticRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .foregroundStyle(TandemTheme.textSecondary)
            Spacer()
            Text(value)
                .foregroundStyle(TandemTheme.textPrimary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(.system(size: 12))
    }
}
