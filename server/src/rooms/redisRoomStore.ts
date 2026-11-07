import { randomUUID } from "node:crypto";
import { Redis } from "ioredis";
import { AppError, errors } from "../errors.js";
import type { ParticipantRecord, RoomRecord } from "../types.js";
import type { LeaveResult, RoomStore } from "./store.js";

const RELEASE_LOCK_SCRIPT = `
if redis.call("GET", KEYS[1]) == ARGV[1] then
  return redis.call("DEL", KEYS[1])
end
return 0
`;

const CREATE_ROOM_SCRIPT = `
if redis.call("EXISTS", KEYS[1]) == 1 or redis.call("EXISTS", KEYS[2]) == 1 then
  return 0
end
redis.call("SET", KEYS[1], ARGV[1], "PX", ARGV[3])
redis.call("SET", KEYS[2], ARGV[2], "PX", ARGV[3])
return 1
`;

function roomKey(roomId: string): string {
  return `tandem:room:${roomId}`;
}

function codeKey(code: string): string {
  return `tandem:code:${code}`;
}

function lockKey(roomId: string): string {
  return `tandem:room:${roomId}:lock`;
}

function sleep(milliseconds: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, milliseconds));
}

export class RedisRoomStore implements RoomStore {
  constructor(private readonly redis: Redis) {}

  async create(room: RoomRecord): Promise<boolean> {
    const ttl = Math.max(1_000, room.expiresAt - Date.now());
    const result = await this.redis.eval(
      CREATE_ROOM_SCRIPT,
      2,
      roomKey(room.id),
      codeKey(room.code),
      JSON.stringify(room),
      room.id,
      String(ttl),
    );

    return result === 1;
  }

  async getById(id: string): Promise<RoomRecord | null> {
    return this.readRoom(id);
  }

  async getByCode(code: string): Promise<RoomRecord | null> {
    const roomId = await this.redis.get(codeKey(code));
    if (!roomId) {
      return null;
    }
    return this.readRoom(roomId);
  }

  async join(code: string, participant: ParticipantRecord): Promise<RoomRecord> {
    const roomId = await this.redis.get(codeKey(code));
    if (!roomId) {
      throw errors.roomNotFound();
    }

    return this.withRoomLock(roomId, async () => {
      const room = await this.readRoom(roomId);
      if (!room || room.code !== code) {
        throw errors.roomNotFound();
      }

      this.assertJoinable(room);

      if (room.participants.some((entry) => entry.identity === participant.identity)) {
        throw errors.roomFull();
      }

      room.participants.push(participant);
      await this.writeRoom(room);
      return room;
    });
  }

  async leave(roomId: string, sessionHash: string): Promise<LeaveResult> {
    return this.withRoomLock(roomId, async () => {
      const room = await this.readRoom(roomId);
      if (!room) {
        throw errors.roomNotFound();
      }

      const index = room.participants.findIndex((entry) => entry.sessionHash === sessionHash);
      const participant = index === -1 ? undefined : room.participants[index];
      if (!participant || index === -1) {
        throw errors.unauthorized();
      }

      room.participants.splice(index, 1);
      await this.writeRoom(room);
      return { room, participant };
    });
  }

  async kick(roomId: string, targetIdentity: string): Promise<RoomRecord> {
    return this.withRoomLock(roomId, async () => {
      const room = await this.readRoom(roomId);
      if (!room) {
        throw errors.roomNotFound();
      }

      const index = room.participants.findIndex((entry) => entry.identity === targetIdentity);
      if (index === -1) {
        throw errors.participantNotFound();
      }

      room.participants.splice(index, 1);
      await this.writeRoom(room);
      return room;
    });
  }

  async delete(roomId: string): Promise<void> {
    await this.withRoomLock(roomId, async () => {
      const room = await this.readRoom(roomId);
      if (!room) {
        return;
      }

      await this.redis.multi().del(roomKey(roomId)).del(codeKey(room.code)).exec();
    });
  }

  async close(): Promise<void> {
    await this.redis.quit();
  }

  private async readRoom(roomId: string): Promise<RoomRecord | null> {
    const raw = await this.redis.get(roomKey(roomId));
    if (!raw) {
      return null;
    }

    try {
      const room = JSON.parse(raw) as RoomRecord;
      if (room.expiresAt <= Date.now()) {
        return null;
      }
      return room;
    } catch {
      return null;
    }
  }

  private async writeRoom(room: RoomRecord): Promise<void> {
    const ttl = await this.redis.pttl(roomKey(room.id));
    const effectiveTtl = ttl > 0 ? ttl : Math.max(1_000, room.expiresAt - Date.now());
    await this.redis.set(roomKey(room.id), JSON.stringify(room), "PX", effectiveTtl);
  }

  private assertJoinable(room: RoomRecord): void {
    if (room.status === "ended" || room.expiresAt <= Date.now()) {
      throw new AppError(410, "ROOM_ENDED", "La sala finalizó.");
    }

    if (room.participants.length >= room.maxParticipants) {
      throw errors.roomFull();
    }
  }

  private async withRoomLock<T>(roomId: string, operation: () => Promise<T>): Promise<T> {
    const key = lockKey(roomId);
    const token = randomUUID();
    let acquired = false;

    for (let attempt = 0; attempt < 20; attempt += 1) {
      const result = await this.redis.set(key, token, "PX", 5_000, "NX");
      if (result === "OK") {
        acquired = true;
        break;
      }
      await sleep(25);
    }

    if (!acquired) {
      throw errors.internal("La sala está ocupada. Intenta de nuevo.");
    }

    try {
      return await operation();
    } finally {
      await this.redis.eval(RELEASE_LOCK_SCRIPT, 1, key, token).catch(() => undefined);
    }
  }
}
