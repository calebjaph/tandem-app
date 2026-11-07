import Foundation

struct APIClient: Sendable {
    let baseURL: URL
    private let session: URLSession

    init(baseURL: URL, session: URLSession? = nil) {
        self.baseURL = baseURL

        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 20
            configuration.timeoutIntervalForResource = 30
            configuration.waitsForConnectivity = false
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            self.session = URLSession(configuration: configuration)
        }
    }

    func get<Response: Decodable>(
        _ path: String,
        token: String? = nil,
        allowStatus: Set<Int> = [200]
    ) async throws -> Response {
        try await send(path: path, method: "GET", body: Optional<EmptyBody>.none, token: token, allowStatus: allowStatus)
    }

    func post<Response: Decodable>(
        _ path: String,
        token: String? = nil,
        allowStatus: Set<Int> = [200]
    ) async throws -> Response {
        try await send(path: path, method: "POST", body: Optional<EmptyBody>.none, token: token, allowStatus: allowStatus)
    }

    func post<Body: Encodable, Response: Decodable>(
        _ path: String,
        body: Body,
        token: String? = nil,
        allowStatus: Set<Int> = [200, 201]
    ) async throws -> Response {
        try await send(path: path, method: "POST", body: body, token: token, allowStatus: allowStatus)
    }

    private func send<Body: Encodable, Response: Decodable>(
        path: String,
        method: String,
        body: Body?,
        token: String?,
        allowStatus: Set<Int>
    ) async throws -> Response {
        var request = URLRequest(url: try makeURL(path: path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let encoder = JSONEncoder()
            request.httpBody = try encoder.encode(body)
        }

        let data: Data
        let response: URLResponse

        do {
            (data, response) = try await session.data(for: request)
        } catch let urlError as URLError {
            switch urlError.code {
            case .cancelled:
                throw TandemError.cancelled
            case .notConnectedToInternet, .cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .timedOut:
                throw TandemError.offline
            default:
                throw TandemError.server(urlError.localizedDescription)
            }
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw TandemError.invalidResponse
        }

        guard allowStatus.contains(httpResponse.statusCode) else {
            if let envelope = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data) {
                throw TandemError.server(envelope.error.message)
            }
            throw TandemError.server("El servidor respondió con HTTP \(httpResponse.statusCode).")
        }

        if Response.self == EmptyResponse.self {
            return EmptyResponse() as! Response
        }

        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw TandemError.invalidResponse
        }
    }

    private func makeURL(path: String) throws -> URL {
        let cleanPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard let url = URL(string: cleanPath, relativeTo: baseURL.appendingPathComponent("")) else {
            throw TandemError.invalidConfiguration("La dirección del servidor no es válida.")
        }
        return url.absoluteURL
    }
}

struct EmptyBody: Codable, Sendable {}
struct EmptyResponse: Codable, Sendable {}
