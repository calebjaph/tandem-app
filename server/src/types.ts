export type RoomRole = "host" | "viewer";

export type RoomStatus = "active" | "ended";

export interface ParticipantRecord {
  identity: string;
  name: string;
  role: RoomRole;
  sessionHash: string;
  joinedAt: number;
}

export interface RoomRecord {
  id: string;
  code: string;
  name: string;
  hostIdentity: string;
  hostName: string;
  status: RoomStatus;
  createdAt: number;
  expiresAt: number;
  maxParticipants: number;
  participants: ParticipantRecord[];
}

export interface PublicParticipant {
  identity: string;
  name: string;
  role: RoomRole;
}

export interface PublicRoom {
  id: string;
  name: string;
  hostName: string;
  status: RoomStatus;
  createdAt: number;
  expiresAt: number;
  participantCount: number;
  maxParticipants: number;
  inviteCode?: string;
  participants?: PublicParticipant[];
}

export interface LiveKitCredentials {
  url: string;
  token: string;
}

export interface RoomAccess {
  room: PublicRoom;
  participant: PublicParticipant;
  sessionToken: string;
  livekit: LiveKitCredentials;
  inviteLink?: string;
}

export interface CreateRoomInput {
  name?: string;
  displayName: string;
}

export interface JoinRoomInput {
  code: string;
  displayName: string;
}

export interface AuthenticatedActor {
  room: RoomRecord;
  participant: ParticipantRecord;
}

export type ErrorCode =
  | "BAD_REQUEST"
  | "UNAUTHORIZED"
  | "FORBIDDEN"
  | "ROOM_NOT_FOUND"
  | "ROOM_FULL"
  | "ROOM_ENDED"
  | "PARTICIPANT_NOT_FOUND"
  | "INVALID_CODE"
  | "RATE_LIMITED"
  | "INTERNAL_ERROR";
