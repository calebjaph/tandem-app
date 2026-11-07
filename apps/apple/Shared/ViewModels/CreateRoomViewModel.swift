import Foundation
import Observation

@MainActor
@Observable
final class CreateRoomViewModel {
    enum Intent: String, CaseIterable, Identifiable {
        case transmit
        case observe

        var id: String { rawValue }

        var title: String {
            switch self {
            case .transmit: "Transmitir"
            case .observe: "Solo observar"
            }
        }

        var detail: String {
            switch self {
            case .transmit: "Comparte tu pantalla al crear la sala"
            case .observe: "Abre la sala y decide después"
            }
        }

        var symbol: String {
            switch self {
            case .transmit: "rectangle.on.rectangle.angled"
            case .observe: "eye"
            }
        }
    }

    var roomName = ""
    var intent: Intent = .transmit
    var isSubmitting = false
    var errorMessage: String?

    func submit(api: RoomAPIService?, displayName: String) async -> RoomAccess? {
        guard let api else {
            errorMessage = "Configura una dirección de servidor válida en Ajustes."
            return nil
        }

        guard !isSubmitting else { return nil }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            return try await api.createRoom(
                displayName: displayName,
                name: roomName.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            )
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return nil
        }
    }
}
