import { AppError, errors } from "../errors.js";
import type { ParticipantRecord, RoomRecord } from "../types.js";
import type { LeaveResult, RoomStore } from "./store.js";

function clone<T>(value: T): T {
  return structuredClone(value);
}

export class MemoryRoomStore implements RoomStore {
  private readonly rooms = new Map<string, RoomRecord>();
  private readonly codes = new Map<string, string>();

  async create(room: RoomRecord): Promise<boolean> {
    if (this.rooms.has(room.id) || this.codes.has(room.code)) {
      return false;
    }

    this.rooms.set(room.id, clone(room));
    this.codes.set(room.code, room.id);
    return true;
  }

  async getById(id: string): Promise<RoomRecord | null> {
    const room = this.rooms.get(id);
    return room ? clone(room) : null;
  }

  async getByCode(code: string): Promise<RoomRecord | null> {
    const roomId = this.codes.get(code);
    return roomId ? this.getById(roomId) : null;
  }

  async join(code: string, participant: ParticipantRecord): Promise<RoomRecord> {
    const room = await this.getByCode(code);

    if (!room || room.status !== "active") {
      throw errors.roomNotFound();
    }

    this.assertJoinable(room);

    if (room.participants.some((entry) => entry.identity === participant.identity)) {
      throw errors.roomFull();
    }

    room.participants.push(clone(participant));
    this.rooms.set(room.id, room);
    return clone(room);
  }

  async leave(roomId: string, sessionHash: string): Promise<LeaveResult> {
    const room = this.rooms.get(roomId);
    if (!room) {
      throw errors.roomNotFound();
    }

    const index = room.participants.findIndex((entry) => entry.sessionHash === sessionHash);
    if (index === -1) {
      throw errors.unauthorized();
    }

    const [participant] = room.participants.splice(index, 1);
    if (!participant) {
      throw errors.unauthorized();
    }

    this.rooms.set(roomId, room);
    return { room: clone(room), participant: clone(participant) };
  }

  async kick(roomId: string, targetIdentity: string): Promise<RoomRecord> {
    const room = this.rooms.get(roomId);
    if (!room) {
      throw errors.roomNotFound();
    }

    const index = room.participants.findIndex((entry) => entry.identity === targetIdentity);
    if (index === -1) {
      throw errors.participantNotFound();
    }

    room.participants.splice(index, 1);
    this.rooms.set(roomId, room);
    return clone(room);
  }

  async delete(roomId: string): Promise<void> {
    const room = this.rooms.get(roomId);
    if (!room) {
      return;
    }

    this.rooms.delete(roomId);
    this.codes.delete(room.code);
  }

  async close(): Promise<void> {
    this.rooms.clear();
    this.codes.clear();
  }

  private assertJoinable(room: RoomRecord): void {
    if (room.status === "ended" || room.expiresAt <= Date.now()) {
      throw new AppError(410, "ROOM_ENDED", "La sala finalizó.");
    }

    if (room.participants.length >= room.maxParticipants) {
      throw errors.roomFull();
    }
  }
}
