import type { FastifyRequest } from "fastify";
import { errors } from "../errors.js";

export function readSessionToken(request: FastifyRequest): string {
  const header = request.headers.authorization;

  if (!header) {
    throw errors.unauthorized();
  }

  const [scheme, token, ...rest] = header.trim().split(/\s+/);
  if (scheme?.toLowerCase() !== "bearer" || !token || rest.length > 0) {
    throw errors.unauthorized();
  }

  return token;
}
