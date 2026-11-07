import { AccessToken, RoomServiceClient, TrackSource } from "livekit-server-sdk";
import type { ParticipantRecord, RoomRole } from "../types.js";

export interface LiveKitGateway {
  readonly url: string;
  issueToken(input: {
    roomId: string;
    identity: string;
    name: string;
    role: RoomRole;
    ttlSeconds: number;
  }): Promise<string>;
  removeParticipant(roomId: string, identity: string): Promise<void>;
  deleteRoom(roomId: string): Promise<void>;
  isHealthy(): Promise<boolean>;
}

export class LiveKitService implements LiveKitGateway {
  private readonly roomService: RoomServiceClient;

  constructor(
    readonly url: string,
    private readonly apiUrl: string,
    private readonly apiKey: string,
    private readonly apiSecret: string,
  ) {
    this.roomService = new RoomServiceClient(apiUrl, apiKey, apiSecret);
  }

  async issueToken(input: {
    roomId: string;
    identity: string;
    name: string;
    role: RoomRole;
    ttlSeconds: number;
  }): Promise<string> {
    const token = new AccessToken(this.apiKey, this.apiSecret, {
      identity: input.identity,
      name: input.name,
      ttl: input.ttlSeconds,
      metadata: JSON.stringify({ role: input.role }),
    });

    token.addGrant({
      roomJoin: true,
      room: input.roomId,
      roomAdmin: input.role === "host",
      canPublish: true,
      canSubscribe: true,
      canPublishData: true,
      ...(input.role === "viewer" ? { canPublishSources: [TrackSource.MICROPHONE] } : {}),
    });

    return token.toJwt();
  }

  async removeParticipant(roomId: string, identity: string): Promise<void> {
    try {
      await this.roomService.removeParticipant(roomId, identity);
    } catch (error) {
      if (!isNotFound(error)) {
        throw error;
      }
    }
  }

  async deleteRoom(roomId: string): Promise<void> {
    try {
      await this.roomService.deleteRoom(roomId);
    } catch (error) {
      if (!isNotFound(error)) {
        throw error;
      }
    }
  }

  async isHealthy(): Promise<boolean> {
    try {
      const response = await fetch(`${this.apiUrl}/`, {
        method: "GET",
        signal: AbortSignal.timeout(2_500),
      });
      return response.ok;
    } catch {
      return false;
    }
  }
}

function isNotFound(error: unknown): boolean {
  if (!error || typeof error !== "object") {
    return false;
  }

  if ("code" in error) {
    const code = (error as { code?: unknown }).code;
    if (code === "not_found" || code === 5) {
      return true;
    }
  }

  if ("status" in error) {
    const status = (error as { status?: unknown }).status;
    if (status === 404) {
      return true;
    }
  }

  const message = error instanceof Error ? error.message.toLowerCase() : "";
  return message.includes("not found") || message.includes("does not exist");
}

export function participantToLiveKitInput(
  roomId: string,
  participant: ParticipantRecord,
  ttlSeconds: number,
): {
  roomId: string;
  identity: string;
  name: string;
  role: RoomRole;
  ttlSeconds: number;
} {
  return {
    roomId,
    identity: participant.identity,
    name: participant.name,
    role: participant.role,
    ttlSeconds,
  };
}
