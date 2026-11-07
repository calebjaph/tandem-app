import cors from "@fastify/cors";
import helmet from "@fastify/helmet";
import rateLimit from "@fastify/rate-limit";
import Fastify, { type FastifyInstance } from "fastify";
import type { Redis } from "ioredis";
import type { AppConfig } from "./config.js";
import { AppError } from "./errors.js";
import type { HealthDependencies } from "./routes/health.js";
import { registerHealthRoutes } from "./routes/health.js";
import { registerRoomRoutes } from "./routes/rooms.js";
import { RoomService } from "./services/roomService.js";
import type { LiveKitGateway } from "./services/livekit.js";
import type { RoomStore } from "./rooms/store.js";

export interface AppDependencies {
  config: AppConfig;
  store: RoomStore;
  livekit: LiveKitGateway;
  health: HealthDependencies;
  rateLimitRedis?: Redis;
}

export async function buildApp(dependencies: AppDependencies): Promise<FastifyInstance> {
  const { config, store, livekit, health } = dependencies;

  const app = Fastify({
    logger: {
      level: config.logLevel,
      redact: {
        paths: ["req.headers.authorization", "req.headers.cookie", "res.headers['set-cookie']"],
        remove: true,
      },
    },
    trustProxy: config.trustProxy,
    bodyLimit: 16 * 1024,
    requestIdHeader: "x-request-id",
  });

  await app.register(helmet, {
    contentSecurityPolicy: false,
    crossOriginResourcePolicy: { policy: "same-site" },
  });

  await app.register(cors, {
    origin: config.corsOrigins.length > 0 ? config.corsOrigins : false,
    methods: ["GET", "POST", "OPTIONS"],
    allowedHeaders: ["Content-Type", "Authorization"],
    maxAge: 600,
  });

  if (config.rateLimitEnabled) {
    await app.register(rateLimit, {
      global: true,
      max: 150,
      timeWindow: "1 minute",
      keyGenerator: (request) => request.ip,
      ...(dependencies.rateLimitRedis ? { redis: dependencies.rateLimitRedis } : {}),
      errorResponseBuilder: () => ({
        error: {
          code: "RATE_LIMITED",
          message: "Demasiados intentos. Espera un momento e inténtalo de nuevo.",
        },
      }),
    });
  }

  app.setErrorHandler((error, request, reply) => {
    if (error instanceof AppError) {
      if (error.statusCode >= 500) {
        request.log.error({ err: error }, "request failed");
      }
      return reply.code(error.statusCode).send({
        error: {
          code: error.code,
          message: error.message,
          ...(error.details ? { details: error.details } : {}),
        },
      });
    }

    const candidateStatus = (error as { statusCode?: unknown } | null)?.statusCode;
    const statusCode = typeof candidateStatus === "number" ? candidateStatus : 500;

    if (statusCode === 429) {
      return reply.code(429).send({
        error: {
          code: "RATE_LIMITED",
          message: "Demasiados intentos. Espera un momento e inténtalo de nuevo.",
        },
      });
    }

    if (statusCode >= 400 && statusCode < 500) {
      return reply.code(statusCode).send({
        error: {
          code: "BAD_REQUEST",
          message: "La solicitud no es válida.",
        },
      });
    }

    request.log.error({ err: error }, "unexpected request failure");
    return reply.code(500).send({
      error: {
        code: "INTERNAL_ERROR",
        message: "Error interno del servicio.",
      },
    });
  });

  app.setNotFoundHandler((_request, reply) => {
    return reply.code(404).send({
      error: {
        code: "ROOM_NOT_FOUND",
        message: "Recurso no encontrado.",
      },
    });
  });

  const roomService = new RoomService(config, store, livekit, app.log);

  await app.register(
    async (api) => {
      await registerHealthRoutes(api, health);
      await registerRoomRoutes(api, {
        roomService,
        rateLimitEnabled: config.rateLimitEnabled,
      });
    },
    { prefix: "/api" },
  );

  return app;
}
