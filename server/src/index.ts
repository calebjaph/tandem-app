import { Redis } from "ioredis";
import { buildApp } from "./app.js";
import { loadConfig } from "./config.js";
import { RedisRoomStore } from "./rooms/redisRoomStore.js";
import { LiveKitService } from "./services/livekit.js";

async function main(): Promise<void> {
  const config = loadConfig();

  const redis = new Redis(config.redisUrl, {
    maxRetriesPerRequest: 2,
    enableReadyCheck: true,
    lazyConnect: true,
  });

  redis.on("error", (error) => {
    console.error("[redis]", error.message);
  });

  await redis.connect();
  await redis.ping();

  const store = new RedisRoomStore(redis);
  const livekit = new LiveKitService(
    config.livekitPublicUrl,
    config.livekitApiUrl,
    config.livekitApiKey,
    config.livekitApiSecret,
  );

  const app = await buildApp({
    config,
    store,
    livekit,
    rateLimitRedis: redis,
    health: {
      redisPing: async () => (await redis.ping()) === "PONG",
      livekitHealthy: () => livekit.isHealthy(),
    },
  });

  let shuttingDown = false;

  const shutdown = async (signal: string): Promise<void> => {
    if (shuttingDown) {
      return;
    }
    shuttingDown = true;
    app.log.info({ signal }, "shutting down");
    try {
      await app.close();
    } finally {
      await store.close();
    }
    process.exit(0);
  };

  process.on("SIGTERM", () => {
    void shutdown("SIGTERM");
  });
  process.on("SIGINT", () => {
    void shutdown("SIGINT");
  });

  await app.listen({ host: config.host, port: config.port });
  app.log.info(
    {
      livekitUrl: config.livekitPublicUrl,
      env: config.nodeEnv,
    },
    "tandem server ready",
  );
}

main().catch((error: unknown) => {
  console.error("Fatal startup error:", error instanceof Error ? error.message : error);
  process.exit(1);
});
