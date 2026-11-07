import type { FastifyInstance } from "fastify";
import { readSessionToken } from "../middleware/auth.js";
import {
  createRoomSchema,
  joinRoomSchema,
  kickParticipantSchema,
  parseBody,
  parseRoomId,
} from "../schemas.js";
import type { RoomService } from "../services/roomService.js";

interface RoomRoutesOptions {
  roomService: RoomService;
  rateLimitEnabled: boolean;
}

export async function registerRoomRoutes(
  app: FastifyInstance,
  options: RoomRoutesOptions,
): Promise<void> {
  const { roomService, rateLimitEnabled } = options;

  app.post("/rooms", { config: { rateLimit: rateLimitEnabled ? { max: 20, timeWindow: "1 minute" } : false } }, async (request, reply) => {
    const input = parseBody(createRoomSchema, request.body);
    const access = await roomService.createRoom({
      displayName: input.displayName,
      ...(input.name ? { name: input.name } : {}),
    });
    return reply.code(201).send(access);
  });

  app.post(
    "/rooms/join",
    {
      config: {
        rateLimit: rateLimitEnabled
          ? {
              max: 12,
              timeWindow: "1 minute",
              keyGenerator: (request) => request.ip,
            }
          : false,
      },
    },
    async (request, reply) => {
      const input = parseBody(joinRoomSchema, request.body);
      const access = await roomService.joinRoom(input);
      return reply.code(200).send(access);
    },
  );

  app.get("/rooms/:id", async (request) => {
    const params = request.params as { id?: string };
    const roomId = parseRoomId(params.id);
    const sessionToken = readSessionToken(request);
    return roomService.getRoom(roomId, sessionToken);
  });

  app.post("/rooms/:id/leave", async (request) => {
    const params = request.params as { id?: string };
    const roomId = parseRoomId(params.id);
    const sessionToken = readSessionToken(request);
    return roomService.leaveRoom(roomId, sessionToken);
  });

  app.post("/rooms/:id/end", async (request) => {
    const params = request.params as { id?: string };
    const roomId = parseRoomId(params.id);
    const sessionToken = readSessionToken(request);
    await roomService.endRoom(roomId, sessionToken);
    return { ended: true };
  });

  app.post("/rooms/:id/kick", async (request) => {
    const params = request.params as { id?: string };
    const roomId = parseRoomId(params.id);
    const sessionToken = readSessionToken(request);
    const input = parseBody(kickParticipantSchema, request.body);
    return roomService.kickParticipant(roomId, sessionToken, input.identity);
  });
}
