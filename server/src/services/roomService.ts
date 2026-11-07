import { randomUUID } from "node:crypto";
import type { AppConfig } from "../config.js";
import { errors } from "../errors.js";
import {
  createParticipantIdentity,
  createSessionToken,
  hashSessionToken,
  sessionHashesMatch,
} from "../security/session.js";
import { generateInviteCode, normalizeInviteCode } from "../security/codes.js";
import type { RoomStore } from "../rooms/store.js";
import type { LiveKitGateway } from "./livekit.js";
import type {
  AuthenticatedActor,
  CreateRoomInput,
  JoinRoomInput,
  ParticipantRecord,
  PublicRoom,
  RoomAccess,
  RoomRecord,
} from "../types.js";

interface Logger {
  info(fields: Record<string, unknown>, message?: string): void;
  warn(fields: Record<string, unknown>, message?: string): void;
  error(fields: Record<string, unknown>, message?: string): void;
}

const silentLogger: Logger = {
  info: () => undefined,
  warn: () => undefined,
  error: () => undefined,
};

export class RoomService {
  constructor(
    private readonly config: AppConfig,
    private readonly store: RoomStore,
    private readonly livekit: LiveKitGateway,
    private readonly logger: Logger = silentLogger,
  ) {}

  async createRoom(input: CreateRoomInput): Promise<RoomAccess> {
    const now = Date.now();
    const identity = createParticipantIdentity("host");
    const sessionToken = createSessionToken();
    const hostName = input.displayName;
    const roomId = randomUUID();

    const host: ParticipantRecord = {
      identity,
      name: hostName,
      role: "host",
      sessionHash: hashSessionToken(sessionToken),
      joinedAt: now,
    };

    let room: RoomRecord | null = null;

    for (let attempt = 0; attempt < 5; attempt += 1) {
      room = {
        id: roomId,
        code: generateInviteCode(),
        name: input.name ?? "Sala privada",
        hostIdentity: identity,
        hostName,
        status: "active",
        createdAt: now,
        expiresAt: now + this.config.roomTtlSeconds * 1_000,
        maxParticipants: this.config.maxParticipants,
        participants: [host],
      };

      if (await this.store.create(room)) {
        break;
      }

      room = null;
    }

    if (!room) {
      throw errors.internal("No fue posible crear la sala. Intenta de nuevo.");
    }

    const token = await this.livekit.issueToken({
      roomId: room.id,
      identity: host.identity,
      name: host.name,
      role: host.role,
      ttlSeconds: this.config.livekitTokenTtlSeconds,
    });

    return this.buildAccess(room, host, sessionToken, token);
  }

  async joinRoom(input: JoinRoomInput): Promise<RoomAccess> {
    const code = normalizeInviteCode(input.code);
    const identity = createParticipantIdentity("viewer");
    const sessionToken = createSessionToken();

    const participant: ParticipantRecord = {
      identity,
      name: input.displayName,
      role: "viewer",
      sessionHash: hashSessionToken(sessionToken),
      joinedAt: Date.now(),
    };

    const room = await this.store.join(code, participant);
    const token = await this.livekit.issueToken({
      roomId: room.id,
      identity: participant.identity,
      name: participant.name,
      role: participant.role,
      ttlSeconds: this.config.livekitTokenTtlSeconds,
    });

    return this.buildAccess(room, participant, sessionToken, token);
  }

  async getRoom(roomId: string, sessionToken: string): Promise<PublicRoom> {
    const actor = await this.authenticate(roomId, sessionToken);
    return this.toPublicRoom(actor.room, actor.participant);
  }

  async leaveRoom(roomId: string, sessionToken: string): Promise<{ ended: boolean }> {
    const actor = await this.authenticate(roomId, sessionToken);
    const { participant } = await this.store.leave(roomId, actor.participant.sessionHash);

    await this.safeRemoveParticipant(roomId, participant.identity);

    if (participant.role === "host") {
      await this.store.delete(roomId);
      await this.safeDeleteRoom(roomId);
      return { ended: true };
    }

    this.logger.info({ roomId, identity: participant.identity }, "participant left room");
    return { ended: false };
  }

  async endRoom(roomId: string, sessionToken: string): Promise<void> {
    const actor = await this.authenticate(roomId, sessionToken);
    this.requireHost(actor);

    await this.store.delete(roomId);
    await this.safeDeleteRoom(roomId);
    this.logger.info({ roomId }, "room ended by host");
  }

  async kickParticipant(roomId: string, sessionToken: string, targetIdentity: string): Promise<PublicRoom> {
    const actor = await this.authenticate(roomId, sessionToken);
    this.requireHost(actor);

    if (targetIdentity === actor.participant.identity) {
      throw errors.forbidden("El anfitrión no puede expulsarse a sí mismo.");
    }

    await this.livekit.removeParticipant(roomId, targetIdentity);
    const room = await this.store.kick(roomId, targetIdentity);
    this.logger.info({ roomId, identity: targetIdentity }, "participant removed by host");

    return this.toPublicRoom(room, actor.participant);
  }

  async authenticate(roomId: string, sessionToken: string): Promise<AuthenticatedActor> {
    const room = await this.store.getById(roomId);
    if (!room) {
      throw errors.unauthorized();
    }

    const sessionHash = hashSessionToken(sessionToken);
    const participant = room.participants.find((entry) =>
      sessionHashesMatch(sessionHash, entry.sessionHash),
    );

    if (!participant) {
      throw errors.unauthorized();
    }

    return { room, participant };
  }

  private buildAccess(
    room: RoomRecord,
    participant: ParticipantRecord,
    sessionToken: string,
    token: string,
  ): RoomAccess {
    return {
      room: this.toPublicRoom(room, participant),
      participant: {
        identity: participant.identity,
        name: participant.name,
        role: participant.role,
      },
      sessionToken,
      livekit: {
        url: this.livekit.url,
        token,
      },
      ...(participant.role === "host" ? { inviteLink: this.buildInviteLink(room.code) } : {}),
    };
  }

  private toPublicRoom(room: RoomRecord, viewer: ParticipantRecord): PublicRoom {
    const isHost = viewer.role === "host";
    return {
      id: room.id,
      name: room.name,
      hostName: room.hostName,
      status: room.status,
      createdAt: room.createdAt,
      expiresAt: room.expiresAt,
      participantCount: room.participants.length,
      maxParticipants: room.maxParticipants,
      ...(isHost ? { inviteCode: room.code } : {}),
      participants: room.participants.map((entry) => ({
        identity: entry.identity,
        name: entry.name,
        role: entry.role,
      })),
    };
  }

  private buildInviteLink(code: string): string {
    const separator = this.config.publicAppUrl.includes("?") ? "&" : "?";
    return `${this.config.publicAppUrl}${separator}code=${encodeURIComponent(code)}`;
  }

  private requireHost(actor: AuthenticatedActor): void {
    if (actor.participant.role !== "host") {
      throw errors.forbidden();
    }
  }

  private async safeRemoveParticipant(roomId: string, identity: string): Promise<void> {
    try {
      await this.livekit.removeParticipant(roomId, identity);
    } catch (error) {
      this.logger.warn({ err: error, roomId, identity }, "could not remove LiveKit participant");
    }
  }

  private async safeDeleteRoom(roomId: string): Promise<void> {
    try {
      await this.livekit.deleteRoom(roomId);
    } catch (error) {
      this.logger.warn({ err: error, roomId }, "could not delete LiveKit room");
    }
  }
}
