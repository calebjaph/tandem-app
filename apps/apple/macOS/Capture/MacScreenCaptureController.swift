import Foundation
import LiveKit
import ScreenCaptureKit

struct MacShareSource: Identifiable {
    enum Kind {
        case display
        case window
    }

    let id: String
    let kind: Kind
    let title: String
    let subtitle: String
    let detail: String
    let source: MacOSScreenCaptureSource

    var symbolName: String {
        kind == .display ? "display" : "macwindow"
    }
}

@MainActor
final class MacScreenCaptureController {
    private(set) var sources: [MacShareSource] = []
    private(set) var isLoading = false

    func loadSources() async throws -> [MacShareSource] {
        if !PermissionService.hasScreenCaptureAccess {
            throw TandemError.permission(
                "Tandem necesita permiso de grabación de pantalla. Actívalo en Ajustes del Sistema y vuelve a intentarlo."
            )
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let rawSources = try await MacOSScreenCapturer.sources(for: .any)

            var displays: [MacShareSource] = []
            var windows: [MacShareSource] = []

            for source in rawSources {
                if let display = source as? MacOSDisplay {
                    displays.append(
                        MacShareSource(
                            id: "display-\(display.displayID)",
                            kind: .display,
                            title: "Pantalla completa",
                            subtitle: "\(display.width) × \(display.height)",
                            detail: "Incluye todas las ventanas visibles",
                            source: display
                        )
                    )
                } else if let window = source as? MacOSWindow {
                    let appName = window.owningApplication?.applicationName ?? "Aplicación"
                    let title = window.title?.trimmingCharacters(in: .whitespacesAndNewlines)
                    windows.append(
                        MacShareSource(
                            id: "window-\(window.windowID)",
                            kind: .window,
                            title: (title?.isEmpty == false ? title! : appName),
                            subtitle: appName,
                            detail: "\(Int(window.frame.width)) × \(Int(window.frame.height))",
                            source: window
                        )
                    )
                }
            }

            sources = displays + windows
            return sources
        } catch {
            throw TandemError.permission(
                "No fue posible enumerar ventanas. Revisa el permiso de grabación de pantalla en Ajustes del Sistema."
            )
        }
    }

    func createPublication(
        room: Room,
        source: MacShareSource,
        options: ScreenShareCaptureOptions,
        publishOptions: VideoPublishOptions
    ) async throws -> LocalTrackPublication {
        nonisolated(unsafe) let captureSource = source.source
        let track = await LocalVideoTrack.createMacOSScreenShareTrack(
            source: captureSource,
            options: options
        )

        do {
            return try await room.localParticipant.publish(videoTrack: track, options: publishOptions)
        } catch {
            _ = try? await track.capturer.stopCapture()
            throw error
        }
    }
}
