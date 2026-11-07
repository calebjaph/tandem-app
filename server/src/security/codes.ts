import { randomInt } from "node:crypto";
import { AppError, errors } from "../errors.js";

const ALPHABET = "23456789ABCDEFGHJKMNPQRSTVWXYZ";
const CODE_LENGTH = 8;

export function generateInviteCode(): string {
  let result = "";
  for (let index = 0; index < CODE_LENGTH; index += 1) {
    result += ALPHABET[randomInt(ALPHABET.length)];
  }
  return result;
}

export function normalizeInviteCode(value: string): string {
  const normalized = value
    .trim()
    .toUpperCase()
    .replace(/[\s-]/g, "");

  if (!new RegExp(`^[${ALPHABET}]{${CODE_LENGTH}}$`).test(normalized)) {
    throw errors.invalidCode();
  }

  return normalized;
}

export function formatInviteCode(code: string): string {
  return `${code.slice(0, 4)}-${code.slice(4)}`;
}

export function isAppError(error: unknown): error is AppError {
  return error instanceof AppError;
}
