import SwiftUI

struct MacSourcePickerView: View {
    let viewModel: RoomViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var sources: [MacShareSource] = []
    @State private var selectedID: String?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var startError: String?
    @State private var isStarting = false
    @State private var hasScreenPermission = PermissionService.hasScreenCaptureAccess

    private var displays: [MacShareSource] {
        sources.filter { $0.kind == .display }
    }

    private var windows: [MacShareSource] {
        sources.filter { $0.kind == .window }
    }

    private var selectedSource: MacShareSource? {
        sources.first { $0.id == selectedID }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(TandemTheme.border)

            Group {
                if !hasScreenPermission {
                    permissionView
                } else if isLoading {
                    loadingView
                } else if let errorMessage {
                    errorView(errorMessage)
                } else if sources.isEmpty {
                    emptyView
                } else {
                    sourceList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().overlay(TandemTheme.border)
            footer
        }
        .tandemScreenBackground()
        .frame(minWidth: 600, idealWidth: 680, minHeight: 620)
        .task {
            if hasScreenPermission {
                await loadSources()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text("¿Qué quieres compartir?")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(TandemTheme.textPrimary)
                Text("Elige una pantalla completa o una ventana concreta de Safari, Chrome u otra app.")
                    .font(.system(size: 12))
                    .foregroundStyle(TandemTheme.textSecondary)
            }

            Spacer()

            Button("Cerrar") { dismiss() }
                .buttonStyle(TandemSecondaryButtonStyle())
        }
        .padding(22)
    }

    private var permissionView: some View {
        VStack(spacing: 16) {
            Image(systemName: "rectangle.dashed.badge.record")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(TandemTheme.textSecondary)

            VStack(spacing: 8) {
                Text("Permiso de grabación de pantalla")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(TandemTheme.textPrimary)
                Text("macOS debe autorizar a Tandem para enumerar y capturar ventanas. Tandem solo captura lo que elijas y nunca inicia la captura en segundo plano.")
                    .font(.system(size: 12))
                    .foregroundStyle(TandemTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                Button("Solicitar permiso") {
                    Task { await requestPermission() }
                }
                .buttonStyle(TandemPrimaryButtonStyle())

                Button("Abrir Ajustes del Sistema") {
                    PermissionService.openScreenCaptureSettings()
                }
                .buttonStyle(TandemSecondaryButtonStyle())
            }

            Text("Puede ser necesario reiniciar Tandem después de conceder el permiso.")
                .font(.system(size: 10))
                .foregroundStyle(TandemTheme.textTertiary)
        }
        .padding(40)
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.small)
            Text("Buscando ventanas disponibles…")
                .font(.system(size: 12))
                .foregroundStyle(TandemTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(TandemTheme.danger)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(TandemTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)
            HStack {
                Button("Reintentar") {
                    Task { await loadSources() }
                }
                .buttonStyle(TandemSecondaryButtonStyle())
                Button("Abrir Ajustes") {
                    PermissionService.openScreenCaptureSettings()
                }
                .buttonStyle(TandemSecondaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyView: some View {
        VStack(spacing: 10) {
            Image(systemName: "macwindow.badge.plus")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(TandemTheme.textTertiary)
            Text("No se encontraron ventanas compartibles.")
                .font(.system(size: 12))
                .foregroundStyle(TandemTheme.textSecondary)
            Button("Actualizar") {
                Task { await loadSources() }
            }
            .buttonStyle(TandemSecondaryButtonStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var sourceList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20, pinnedViews: [.sectionHeaders]) {
                if !displays.isEmpty {
                    Section {
                        ForEach(displays) { source in
                            SourceRow(source: source, isSelected: selectedID == source.id) {
                                selectedID = source.id
                            }
                        }
                    } header: {
                        listHeader("Pantallas")
                    }
                }

                if !windows.isEmpty {
                    Section {
                        ForEach(windows) { source in
                            SourceRow(source: source, isSelected: selectedID == source.id) {
                                selectedID = source.id
                            }
                        }
                    } header: {
                        listHeader("Ventanas")
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 22)
        }
    }

    private func listHeader(_ title: String) -> some View {
        HStack {
            SectionLabel(text: title)
            Spacer()
            Button {
                Task { await loadSources() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(TandemTheme.textSecondary)
            }
            .buttonStyle(.plain)
            .help("Actualizar fuentes")
        }
        .padding(.vertical, 10)
        .background(TandemTheme.background)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let startError {
                TandemErrorBanner(message: startError) {
                    self.startError = nil
                }
            } else if let status = viewModel.statusMessage {
                TandemInfoBanner(message: status, icon: "info.circle")
            }

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(viewModel.quality.title) · \(viewModel.includeSystemAudio ? "con audio del sistema" : "sin audio")")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(TandemTheme.textPrimary)
                    Text("La captura se detiene cuando sales de la sala o pulsas Detener.")
                        .font(.system(size: 10))
                        .foregroundStyle(TandemTheme.textTertiary)
                }

                Spacer()

                Button {
                    Task { await start() }
                } label: {
                    HStack(spacing: 8) {
                        if isStarting {
                            ProgressView().controlSize(.mini).tint(TandemTheme.background)
                        }
                        Text(isStarting ? "Iniciando…" : "Compartir esta fuente")
                    }
                }
                .buttonStyle(TandemPrimaryButtonStyle())
                .disabled(selectedSource == nil || viewModel.isSharing || isStarting)
            }
        }
        .padding(22)
    }

    private func requestPermission() async {
        let granted = PermissionService.requestScreenCaptureAccess()
        hasScreenPermission = granted || PermissionService.hasScreenCaptureAccess
        if hasScreenPermission {
            await loadSources()
        }
    }

    private func loadSources() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            hasScreenPermission = PermissionService.hasScreenCaptureAccess
            guard hasScreenPermission else { return }
            sources = try await viewModel.macCapture.loadSources()
            if selectedID == nil {
                selectedID = sources.first(where: { $0.kind == .display })?.id ?? sources.first?.id
            }
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func start() async {
        guard let source = selectedSource, !isStarting else { return }
        isStarting = true
        startError = nil
        defer { isStarting = false }

        await viewModel.startSharing(source: source)

        if viewModel.isSharing {
            dismiss()
        } else {
            startError = viewModel.errorMessage
                ?? viewModel.statusMessage
                ?? "No se pudo iniciar la captura. Revisa el permiso de grabación de pantalla e inténtalo de nuevo."
            viewModel.errorMessage = nil
        }
    }
}

private struct SourceRow: View {
    let source: MacShareSource
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                Image(systemName: source.symbolName)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(isSelected ? TandemTheme.textPrimary : TandemTheme.textSecondary)
                    .frame(width: 42, height: 42)
                    .background(isSelected ? TandemTheme.surfaceHover : TandemTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(source.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(TandemTheme.textPrimary)
                        .lineLimit(1)
                    Text("\(source.subtitle) · \(source.detail)")
                        .font(.system(size: 10))
                        .foregroundStyle(TandemTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(isSelected ? TandemTheme.textPrimary : TandemTheme.textTertiary)
            }
            .padding(10)
            .background(isSelected ? TandemTheme.surface.opacity(0.65) : TandemTheme.backgroundElevated)
            .clipShape(RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: TandemTheme.smallCornerRadius, style: .continuous)
                    .strokeBorder(isSelected ? TandemTheme.borderStrong : TandemTheme.border, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
