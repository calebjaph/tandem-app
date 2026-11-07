import type { FastifyInstance } from "fastify";
import { TokenVerifier } from "livekit-server-sdk";
import { buildApp } from "../src/app.js";
import { loadConfig, type AppConfig } from "../src/config.js";
import { MemoryRoomStore } from "../src/rooms/memoryRoomStore.js";
import { LiveKitService, type LiveKitGateway } from "../src/services/livekit.js";

export const TEST_API_KEY = "testkey";
export const TEST_API_SECRET = "testsecret-testsecret-testsecret";

export class TestLiveKitGateway implements LiveKitGateway {
  readonly url = "ws://livekit.test";
  readonly removedParticipants: Array<{ roomId: string; identity: string }> = [];
  readonly deletedRooms: string[] = [];
  readonly throwOnRemove: { value: boolean } = { value: false };

  private readonly tokenService = new LiveKitService(
    this.url,
    "http://livekit.test",
    TEST_API_KEY,
    TEST_API_SECRET,
  );

  async issueToken(input: Parameters<LiveKitGateway["issueToken"]>[0]): Promise<string> {
    return this.tokenService.issueToken(input);
  }

  async removeParticipant(roomId: string, identity: string): Promise<void> {
    if (this.throwOnRemove.value) {
      throw new Error("livekit unavailable");
    }
    this.removedParticipants.push({ roomId, identity });
  }

  async deleteRoom(roomId: string): Promise<void> {
    this.deletedRooms.push(roomId);
  }

  async isHealthy(): Promise<boolean> {
    return true;
  }

  async verifyToken(token: string) {
    const verifier = new TokenVerifier(TEST_API_KEY, TEST_API_SECRET);
    return verifier.verify(token);
  }
}

export interface TestContext {
  app: FastifyInstance;
  store: MemoryRoomStore;
  livekit: TestLiveKitGateway;
  config: AppConfig;
}

export async function createTestContext(): Promise<TestContext> {
  const config = loadConfig({
    NODE_ENV: "test",
    RATE_LIMIT_ENABLED: "false",
    LIVEKIT_API_KEY: TEST_API_KEY,
    LIVEKIT_API_SECRET: TEST_API_SECRET,
    LIVEKIT_PUBLIC_URL: "ws://livekit.test",
    LIVEKIT_API_URL: "http://livekit.test",
    PUBLIC_APP_URL: "tandem://join",
    ROOM_TTL_SECONDS: "3600",
    LOG_LEVEL: "silent",
  });

  const store = new MemoryRoomStore();
  const livekit = new TestLiveKitGateway();
  const app = await buildApp({
    config,
    store,
    livekit,
    health: {
      redisPing: async () => true,
      livekitHealthy: () => livekit.isHealthy(),
    },
  });

  return { app, store, livekit, config };
}

export interface CreatedRoom {
  sessionToken: string;
  room: { id: string; inviteCode?: string; participantCount: number };
  participant: { identity: string; name: string; role: string };
  livekit: { url: string; token: string };
  inviteLink: string;
}

export async function createRoom(
  context: TestContext,
  displayName = "Caleb",
  name?: string,
): Promise<CreatedRoom> {
  const response = await context.app.inject({
    method: "POST",
    url: "/api/rooms",
    payload: { displayName, ...(name ? { name } : {}) },
  });

  if (response.statusCode !== 201) {
    throw new Error(`createRoom failed: ${response.statusCode} ${response.body}`);
  }

  return response.json<CreatedRoom>();
}

export async function joinRoom(
  context: TestContext,
  code: string,
  displayName = "Viewer",
): Promise<CreatedRoom> {
  const response = await context.app.inject({
    method: "POST",
    url: "/api/rooms/join",
    payload: { code, displayName },
  });

  if (response.statusCode !== 200) {
    throw new Error(`joinRoom failed: ${response.statusCode} ${response.body}`);
  }

  return response.json<CreatedRoom>();
}

export function bearer(token: string): Record<string, string> {
  return { authorization: `Bearer ${token}` };
}
