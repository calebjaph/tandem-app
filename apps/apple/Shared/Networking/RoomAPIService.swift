import Foundation

struct CreateRoomRequest: Encodable, Sendable {
    let displayName: String
    let name: String?
}

struct JoinRoomRequest: Encodable, Sendable {
    let code: String
    let displayName: String
}

struct LeaveRoomResponse: Decodable, Sendable {
    let ended: Bool
}

struct KickParticipantRequest: Encodable, Sendable {
    let identity: String
}

struct RoomAPIService: Sendable {
    let client: APIClient

    init(baseURL: URL) {
        client = APIClient(baseURL: baseURL)
    }

    init(client: APIClient) {
        self.client = client
    }

    func health() async throws -> HealthResponse {
        try await client.get("api/health", allowStatus: [200, 503])
    }

    func createRoom(displayName: String, name: String?) async throws -> RoomAccess {
        let payload = CreateRoomRequest(
            displayName: displayName,
            name: name?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        )
        return try await client.post("api/rooms", body: payload, allowStatus: [201])
    }

    func joinRoom(code: String, displayName: String) async throws -> RoomAccess {
        let payload = JoinRoomRequest(code: code, displayName: displayName)
        return try await client.post("api/rooms/join", body: payload, allowStatus: [200])
    }

    func room(id: String, sessionToken: String) async throws -> RoomSummary {
        try await client.get("api/rooms/\(id)", token: sessionToken)
    }

    func leave(roomID: String, sessionToken: String) async throws -> LeaveRoomResponse {
        try await client.post("api/rooms/\(roomID)/leave", token: sessionToken)
    }

    func end(roomID: String, sessionToken: String) async throws {
        _ = try await client.post("api/rooms/\(roomID)/end", token: sessionToken) as EmptyResponse
    }

    func kick(roomID: String, sessionToken: String, identity: String) async throws -> RoomSummary {
        try await client.post(
            "api/rooms/\(roomID)/kick",
            body: KickParticipantRequest(identity: identity),
            token: sessionToken
        )
    }

    static func normalizeBaseURL(_ raw: String) -> URL? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }

        if !value.contains("://") {
            value = "http://\(value)"
        }

        while value.hasSuffix("/") {
            value.removeLast()
        }

        guard let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              url.host != nil
        else {
            return nil
        }

        return url
    }
}

extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
