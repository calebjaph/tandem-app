import type { ErrorCode } from "./types.js";

export class AppError extends Error {
  readonly statusCode: number;
  readonly code: ErrorCode;
  readonly details?: unknown;

  constructor(statusCode: number, code: ErrorCode, message: string, details?: unknown) {
    super(message);
    this.name = "AppError";
    this.statusCode = statusCode;
    this.code = code;
    this.details = details;
  }
}

export const errors = {
  badRequest(message = "La solicitud no es válida.", details?: unknown) {
    return new AppError(400, "BAD_REQUEST", message, details);
  },
  unauthorized(message = "Sesión inválida o expirada.") {
    return new AppError(401, "UNAUTHORIZED", message);
  },
  forbidden(message = "No tienes permiso para realizar esta acción.") {
    return new AppError(403, "FORBIDDEN", message);
  },
  roomNotFound() {
    return new AppError(404, "ROOM_NOT_FOUND", "Sala no encontrada o código inválido.");
  },
  roomFull() {
    return new AppError(409, "ROOM_FULL", "La sala ya tiene el máximo de participantes.");
  },
  roomEnded() {
    return new AppError(410, "ROOM_ENDED", "La sala finalizó.");
  },
  participantNotFound() {
    return new AppError(404, "PARTICIPANT_NOT_FOUND", "Participante no encontrado.");
  },
  invalidCode() {
    return new AppError(400, "INVALID_CODE", "El código de invitación no es válido.");
  },
  internal(message = "Error interno del servicio.") {
    return new AppError(500, "INTERNAL_ERROR", message);
  },
};
