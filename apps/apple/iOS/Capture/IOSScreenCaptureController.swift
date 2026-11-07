import Foundation
import LiveKit
import ReplayKit

@MainActor
final class IOSScreenCaptureController {
    var isBroadcastExtensionActive: Bool {
        BroadcastManager.shared.isBroadcasting
    }

    var usesSystemContentPicker: Bool {
        if #available(iOS 27.0, *) {
            return true
        }
        return false
    }

    var explanation: String {
        if usesSystemContentPicker {
            return "iOS abrirá el selector del sistema. Elige la pantalla o la app que quieres compartir. Tandem nunca inicia la captura por su cuenta."
        }
        return "iOS abrirá el selector de transmisión de ReplayKit. Pulsa «Iniciar transmisión» para comenzar a compartir. Al cambiar de app, la transmisión continúa mediante la extensión de Tandem."
    }

    func start(room: Room) async throws -> LocalTrackPublication? {
        try await room.localParticipant.setScreenShare(enabled: true)
    }

    func stop(room: Room) async {
        if BroadcastManager.shared.isBroadcasting {
            BroadcastManager.shared.requestStop()
        }
        _ = try? await room.localParticipant.setScreenShare(enabled: false)
    }
}
