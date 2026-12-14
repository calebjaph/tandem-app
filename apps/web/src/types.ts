export type RoomRole = "host" | "viewer";

export type RoomStatus = "active" | "ended";

export interface ParticipantSummary {
  identity: string;
  name: string;
  role: RoomRole;
}

export interface RoomSummary {
  id: string;
  name: string;
  hostName: string;
  status: RoomStatus;
  createdAt: number;
  expiresAt: number;
  participantCount: number;
  maxParticipants: number;
  inviteCode?: string;
  participants?: ParticipantSummary[];
}

export interface LiveKitCredentials {
  url: string;
  token: string;
}

export interface RoomAccess {
  room: RoomSummary;
  participant: ParticipantSummary;
  sessionToken: string;
  livekit: LiveKitCredentials;
  inviteLink?: string;
}

export interface HealthResponse {
  status: string;
  services: {
    api: string;
    redis: string;
    livekit: string;
  };
  timestamp: string;
}

export interface ApiErrorEnvelope {
  error: {
    code: string;
    message: string;
    details?: unknown;
  };
}
