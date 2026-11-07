import Foundation
import SwiftUI

// MARK: - Rooms

enum RoomRole: String, Codable, Sendable {
    case host
    case viewer

    var isHost: Bool { self == .host }
    var label: String { self == .host ? "Anfitrión" : "Espectador" }
}

enum RoomStatus: String, Codable, Sendable {
    case active
    case ended
}

struct RoomSummary: Codable, Identifiable, Sendable, Equatable {
    let id: String
    let name: String
    let hostName: String
    let status: RoomStatus
    let createdAt: Int64
    let expiresAt: Int64
    var participantCount: Int
    let maxParticipants: Int
    var inviteCode: String?
    var participants: [ParticipantSummary]?

    var expiresDate: Date { Date(timeIntervalSince1970: Double(expiresAt) / 1_000) }
}

struct ParticipantSummary: Codable, Identifiable, Sendable, Equatable {
    let identity: String
    let name: String
    let role: RoomRole

    var id: String { identity }
}

struct LiveKitCredentials: Codable, Sendable, Equatable {
    let url: String
    let token: String
}

struct RoomAccess: Codable, Sendable {
    let room: RoomSummary
    let participant: ParticipantSummary
    let sessionToken: String
    let livekit: LiveKitCredentials
    let inviteLink: String?
}

// MARK: - API requests

struct HealthResponse: Codable, Sendable {
    struct Services: Codable, Sendable {
        let api: String
        let redis: String
        let livekit: String
    }

    let status: String
    let services: Services
    let timestamp: String
}

// MARK: - Session

enum SessionState: Equatable, Sendable {
    case idle
    case creating
    case connecting
    case connected
    case broadcasting
    case reconnecting
    case disconnected
    case failed(String)

    var label: String {
        switch self {
        case .idle: "Inactivo"
        case .creating: "Creando sala"
        case .connecting: "Conectando"
        case .connected: "Conectado"
        case .broadcasting: "En vivo"
        case .reconnecting: "Reconectando"
        case .disconnected: "Desconectado"
        case .failed: "Error"
        }
    }

    var indicatorColor: Color {
        switch self {
        case .connected, .broadcasting: TandemTheme.liveGreen
        case .connecting, .creating, .reconnecting: TandemTheme.textSecondary
        case .failed: TandemTheme.danger
        case .idle, .disconnected: TandemTheme.textTertiary
        }
    }
}

enum StreamQuality: String, CaseIterable, Identifiable, Sendable {
    case auto
    case p720
    case p1080

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: "Automática"
        case .p720: "720p"
        case .p1080: "1080p"
        }
    }

    var detail: String {
        switch self {
        case .auto: "Equilibra nitidez y ancho de banda"
        case .p720: "Menos datos, ideal para redes lentas"
        case .p1080: "Máxima nitidez para texto y vídeo"
        }
    }
}

// MARK: - Chat

struct ChatMessage: Identifiable, Equatable, Sendable {
    let id: UUID
    let senderIdentity: String
    let senderName: String
    let text: String
    let sentAt: Date

    var isMine: Bool = false
}

struct ChatEnvelope: Codable, Sendable {
    let id: UUID
    let senderName: String
    let text: String
    let sentAt: Date

    enum CodingKeys: String, CodingKey {
        case id, senderName, text, sentAt
    }

    init(id: UUID = UUID(), senderName: String, text: String, sentAt: Date = .now) {
        self.id = id
        self.senderName = senderName
        self.text = text
        self.sentAt = sentAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        senderName = try container.decode(String.self, forKey: .senderName)
        text = try container.decode(String.self, forKey: .text)
        sentAt = try container.decodeIfPresent(Date.self, forKey: .sentAt) ?? .now
    }
}

// MARK: - Diagnostics

struct SessionStats: Equatable, Sendable {
    var bitrateKbps: Int?
    var fps: Double?
    var resolution: String?
    var rttMilliseconds: Double?
    var jitterMilliseconds: Double?
    var packetLossPercent: Double?
    var framesSent: UInt?
    var framesReceived: UInt?
    var connectionDuration: TimeInterval = 0
    var lastUpdated: Date?

    var hasVideoMetrics: Bool {
        bitrateKbps != nil || fps != nil || resolution != nil
    }
}

struct ServiceStatus: Equatable, Sendable {
    enum Level: Equatable, Sendable {
        case unknown
        case checking
        case online
        case degraded
        case offline

        var color: Color {
            switch self {
            case .online: TandemTheme.liveGreen
            case .degraded: TandemTheme.warning
            case .offline: TandemTheme.danger
            case .checking, .unknown: TandemTheme.textTertiary
            }
        }
    }

    var level: Level = .unknown
    var message: String = "Servicio desconocido"
    var livekitReady: Bool = false

    static let unknown = ServiceStatus()
    static let checking = ServiceStatus(level: .checking, message: "Comprobando servicio…", livekitReady: false)
}

// MARK: - Errors

struct APIErrorEnvelope: Codable, Sendable {
    struct Payload: Codable, Sendable {
        let code: String
        let message: String
    }

    let error: Payload
}

enum TandemError: LocalizedError, Sendable {
    case invalidConfiguration(String)
    case invalidResponse
    case server(String)
    case offline
    case cancelled
    case permission(String)

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration(let message): message
        case .invalidResponse: "El servidor devolvió una respuesta inesperada."
        case .server(let message): message
        case .offline: "No se pudo conectar con el servidor. Revisa la red y la dirección del servicio."
        case .cancelled: "Operación cancelada."
        case .permission(let message): message
        }
    }
}

extension SessionState {
    var isActive: Bool {
        switch self {
        case .connected, .broadcasting, .reconnecting: true
        default: false
        }
    }
}
