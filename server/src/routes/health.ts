import type { FastifyInstance } from "fastify";

export interface HealthDependencies {
  redisPing(): Promise<boolean>;
  livekitHealthy(): Promise<boolean>;
}

export async function registerHealthRoutes(
  app: FastifyInstance,
  dependencies: HealthDependencies,
): Promise<void> {
  app.get("/health", async (_request, reply) => {
    const [redisOk, livekitOk] = await Promise.all([
      dependencies.redisPing().catch(() => false),
      dependencies.livekitHealthy().catch(() => false),
    ]);

    const healthy = redisOk;

    return reply.code(healthy ? 200 : 503).send({
      status: healthy ? (livekitOk ? "ok" : "degraded") : "down",
      services: {
        api: "ok",
        redis: redisOk ? "ok" : "down",
        livekit: livekitOk ? "ok" : "unavailable",
      },
      timestamp: new Date().toISOString(),
    });
  });
}
