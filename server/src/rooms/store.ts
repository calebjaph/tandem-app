import type { ParticipantRecord, RoomRecord } from "../types.js";

export interface LeaveResult {
  room: RoomRecord;
  participant: ParticipantRecord;
}

export interface RoomStore {
  create(room: RoomRecord): Promise<boolean>;
  getById(id: string): Promise<RoomRecord | null>;
  getByCode(code: string): Promise<RoomRecord | null>;
  join(code: string, participant: ParticipantRecord): Promise<RoomRecord>;
  leave(roomId: string, sessionHash: string): Promise<LeaveResult>;
  kick(roomId: string, targetIdentity: string): Promise<RoomRecord>;
  delete(roomId: string): Promise<void>;
  close(): Promise<void>;
}
