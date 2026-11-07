import { z } from "zod";

const booleanString = z
  .enum(["true", "false"])
  .transform((value) => value === "true");

const envSchema = z.object({
  NODE_ENV: z.enum(["development", "test", "production"]).default("development"),
  HOST: z.string().min(1).default("0.0.0.0"),
  PORT: z.coerce.number().int().positive().default(8080),
  REDIS_URL: z.string().min(1).default("redis://localhost:6379"),
  LIVEKIT_API_URL: z.string().url().default("http://localhost:7880"),
  LIVEKIT_PUBLIC_URL: z.string().min(1).default("ws://localhost:7880"),
  LIVEKIT_API_KEY: z.string().min(1).default("devkey"),
  LIVEKIT_API_SECRET: z.string().min(16).default("devsecret-devsecret-devsecret"),
  PUBLIC_APP_URL: z.string().min(1).default("tandem://join"),
  CORS_ORIGINS: z.string().default(""),
  TRUST_PROXY: booleanString.default(false),
  MAX_PARTICIPANTS: z.coerce.number().int().min(2).max(8).default(2),
  ROOM_TTL_SECONDS: z.coerce.number().int().min(300).default(21_600),
  LIVEKIT_TOKEN_TTL_SECONDS: z.coerce.number().int().min(60).max(86_400).default(7_200),
  RATE_LIMIT_ENABLED: booleanString.default(true),
  LOG_LEVEL: z.enum(["fatal", "error", "warn", "info", "debug", "trace", "silent"]).default("info"),
});

export interface AppConfig {
  nodeEnv: "development" | "test" | "production";
  host: string;
  port: number;
  redisUrl: string;
  livekitApiUrl: string;
  livekitPublicUrl: string;
  livekitApiKey: string;
  livekitApiSecret: string;
  publicAppUrl: string;
  corsOrigins: string[];
  trustProxy: boolean;
  maxParticipants: number;
  roomTtlSeconds: number;
  livekitTokenTtlSeconds: number;
  rateLimitEnabled: boolean;
  logLevel: string;
}

export function loadConfig(environment: NodeJS.ProcessEnv = process.env): AppConfig {
  const parsed = envSchema.safeParse(environment);

  if (!parsed.success) {
    const issues = parsed.error.issues
      .map((issue) => `${issue.path.join(".")}: ${issue.message}`)
      .join("; ");
    throw new Error(`Configuración inválida: ${issues}`);
  }

  const env = parsed.data;

  if (env.NODE_ENV === "production") {
    if (env.LIVEKIT_API_KEY === "devkey" || env.LIVEKIT_API_SECRET.includes("devsecret")) {
      throw new Error("Configura credenciales de LiveKit reales antes de ejecutar en producción.");
    }
    if (!env.LIVEKIT_PUBLIC_URL.startsWith("wss://") && !env.LIVEKIT_PUBLIC_URL.startsWith("https://")) {
      throw new Error("LIVEKIT_PUBLIC_URL debe usar wss:// o https:// en producción.");
    }
    if (env.CORS_ORIGINS === "*") {
      throw new Error("CORS_ORIGINS no puede ser '*' en producción.");
    }
  }

  return {
    nodeEnv: env.NODE_ENV,
    host: env.HOST,
    port: env.PORT,
    redisUrl: env.REDIS_URL,
    livekitApiUrl: env.LIVEKIT_API_URL.replace(/\/+$/, ""),
    livekitPublicUrl: env.LIVEKIT_PUBLIC_URL,
    livekitApiKey: env.LIVEKIT_API_KEY,
    livekitApiSecret: env.LIVEKIT_API_SECRET,
    publicAppUrl: env.PUBLIC_APP_URL.replace(/\/+$/, ""),
    corsOrigins: env.CORS_ORIGINS.split(",").map((origin) => origin.trim()).filter(Boolean),
    trustProxy: env.TRUST_PROXY,
    maxParticipants: env.MAX_PARTICIPANTS,
    roomTtlSeconds: env.ROOM_TTL_SECONDS,
    livekitTokenTtlSeconds: env.LIVEKIT_TOKEN_TTL_SECONDS,
    rateLimitEnabled: env.RATE_LIMIT_ENABLED,
    logLevel: env.LOG_LEVEL,
  };
}
