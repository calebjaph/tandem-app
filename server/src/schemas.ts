import { z } from "zod";
import { errors } from "./errors.js";

const controlCharacters = /[\u0000-\u001F\u007F]/;

const displayName = z
  .string({ error: "El nombre es obligatorio." })
  .trim()
  .min(1, "El nombre es obligatorio.")
  .max(40, "El nombre no puede superar 40 caracteres.")
  .refine((value) => !controlCharacters.test(value), "El nombre contiene caracteres no válidos.");

const roomName = z
  .string()
  .trim()
  .max(60, "El nombre de la sala no puede superar 60 caracteres.")
  .refine((value) => !controlCharacters.test(value), "El nombre contiene caracteres no válidos.");

export const createRoomSchema = z
  .object({
    displayName,
    name: roomName.optional(),
  })
  .strict();

export const joinRoomSchema = z
  .object({
    code: z.string().trim().min(1, "El código es obligatorio.").max(32, "El código no es válido."),
    displayName,
  })
  .strict();

export const kickParticipantSchema = z
  .object({
    identity: z.string().trim().min(1).max(128),
  })
  .strict();

export function parseBody<T>(schema: z.ZodType<T>, body: unknown): T {
  const result = schema.safeParse(body);
  if (!result.success) {
    throw errors.badRequest(
      "Revisa los datos enviados.",
      result.error.issues.map((issue) => ({
        field: issue.path.join("."),
        message: issue.message,
      })),
    );
  }
  return result.data;
}

export function parseRoomId(value: unknown): string {
  if (typeof value !== "string" || !/^[a-f0-9-]{36}$/i.test(value)) {
    throw errors.roomNotFound();
  }
  return value;
}
