import Foundation
import Observation

@MainActor
@Observable
final class JoinRoomViewModel {
    var code: String
    var isSubmitting = false
    var errorMessage: String?

    init(initialCode: String? = nil) {
        code = initialCode ?? ""
    }

    var normalizedCode: String {
        code.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    var canSubmit: Bool {
        normalizedCode.count == 8 && !isSubmitting
    }

    func submit(api: RoomAPIService?, displayName: String) async -> RoomAccess? {
        guard let api else {
            errorMessage = "Configura una dirección de servidor válida en Ajustes."
            return nil
        }

        guard normalizedCode.count == 8 else {
            errorMessage = "El código debe tener 8 caracteres."
            return nil
        }

        guard !isSubmitting else { return nil }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            return try await api.joinRoom(code: normalizedCode, displayName: displayName)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return nil
        }
    }

    func updateCode(_ value: String) {
        let filtered = value
            .uppercased()
            .filter { "23456789ABCDEFGHJKMNPQRSTVWXYZ".contains($0) }
        code = String(filtered.prefix(8))
    }
}
