import { afterEach, beforeEach, describe, expect, it } from "vitest";
import {
  bearer,
  createRoom,
  createTestContext,
  joinRoom,
  type TestContext,
} from "./helpers.js";

describe("Tandem room API", () => {
  let context: TestContext;

  beforeEach(async () => {
    context = await createTestContext();
  });

  afterEach(async () => {
    await context.app.close();
    await context.store.close();
  });

  it("reports health without exposing secrets", async () => {
    const response = await context.app.inject({ method: "GET", url: "/api/health" });
    expect(response.statusCode).toBe(200);

    const body = response.json();
    expect(body).toMatchObject({
      status: "ok",
      services: { api: "ok", redis: "ok", livekit: "ok" },
    });
    expect(response.body).not.toContain("testsecret");
  });

  it("creates a private room and issues a host-only publishing token", async () => {
    const created = await createRoom(context, "Caleb", "Movie night");

    expect(created.room.inviteCode).toMatch(/^[A-Z2-9]{8}$/);
    expect(created.room.participantCount).toBe(1);
    expect(created.participant.role).toBe("host");
    expect(created.livekit.url).toBe("ws://livekit.test");
    expect(created.inviteLink).toBe(`tandem://join?code=${created.room.inviteCode}`);

    const claims = await context.livekit.verifyToken(created.livekit.token);
    expect(claims.sub).toBe(created.participant.identity);
    expect(claims.name).toBe("Caleb");
    expect(claims.video).toMatchObject({
      room: created.room.id,
      roomJoin: true,
      roomAdmin: true,
      canPublish: true,
      canSubscribe: true,
      canPublishData: true,
    });
  });

  it("joins with a code and issues a microphone-only viewer token", async () => {
    const host = await createRoom(context);
    const viewer = await joinRoom(context, `${host.room.inviteCode!.slice(0, 4)}-${host.room.inviteCode!.slice(4)}`, "Ana");

    expect(viewer.participant.role).toBe("viewer");
    expect(viewer.room.inviteCode).toBeUndefined();
    expect((viewer as { inviteLink?: string }).inviteLink).toBeUndefined();

    const claims = await context.livekit.verifyToken(viewer.livekit.token);
    expect(claims.video).toMatchObject({
      room: host.room.id,
      canPublish: true,
      canSubscribe: true,
      canPublishData: true,
    });
    expect(claims.video?.roomAdmin).toBeFalsy();
    expect(claims.video?.canPublishSources).toContain("microphone");
    expect(claims.video?.canPublishSources).not.toContain("screen_share");
    expect(claims.metadata).toBe(JSON.stringify({ role: "viewer" }));
  });

  it("enforces the two-participant limit", async () => {
    const host = await createRoom(context);
    await joinRoom(context, host.room.inviteCode!);

    const response = await context.app.inject({
      method: "POST",
      url: "/api/rooms/join",
      payload: { code: host.room.inviteCode, displayName: "Third" },
    });

    expect(response.statusCode).toBe(409);
    expect(response.json().error.code).toBe("ROOM_FULL");
  });

  it("rejects unknown and malformed invite codes", async () => {
    const unknown = await context.app.inject({
      method: "POST",
      url: "/api/rooms/join",
      payload: { code: "ABCD2345", displayName: "Ana" },
    });
    expect(unknown.statusCode).toBe(404);
    expect(unknown.json().error.message).toBe("Sala no encontrada o código inválido.");

    const malformed = await context.app.inject({
      method: "POST",
      url: "/api/rooms/join",
      payload: { code: "ABC", displayName: "Ana" },
    });
    expect(malformed.statusCode).toBe(400);
    expect(malformed.json().error.code).toBe("INVALID_CODE");
  });

  it("validates display names strictly", async () => {
    const response = await context.app.inject({
      method: "POST",
      url: "/api/rooms",
      payload: { displayName: "a".repeat(41) },
    });

    expect(response.statusCode).toBe(400);
    expect(response.json().error.code).toBe("BAD_REQUEST");
  });

  it("hides the invite code from viewers and requires a session", async () => {
    const host = await createRoom(context);
    const viewer = await joinRoom(context, host.room.inviteCode!);

    const viewerResponse = await context.app.inject({
      method: "GET",
      url: `/api/rooms/${host.room.id}`,
      headers: bearer(viewer.sessionToken),
    });

    expect(viewerResponse.statusCode).toBe(200);
    const viewerRoom = viewerResponse.json();
    expect(viewerRoom.inviteCode).toBeUndefined();
    expect(viewerRoom.participants).toHaveLength(2);

    const hostResponse = await context.app.inject({
      method: "GET",
      url: `/api/rooms/${host.room.id}`,
      headers: bearer(host.sessionToken),
    });
    expect(hostResponse.json().inviteCode).toBe(host.room.inviteCode);

    const anonymous = await context.app.inject({
      method: "GET",
      url: `/api/rooms/${host.room.id}`,
    });
    expect(anonymous.statusCode).toBe(401);
  });

  it("does not let viewers end or kick", async () => {
    const host = await createRoom(context);
    const viewer = await joinRoom(context, host.room.inviteCode!);

    const endResponse = await context.app.inject({
      method: "POST",
      url: `/api/rooms/${host.room.id}/end`,
      headers: bearer(viewer.sessionToken),
    });
    expect(endResponse.statusCode).toBe(403);

    const kickResponse = await context.app.inject({
      method: "POST",
      url: `/api/rooms/${host.room.id}/kick`,
      headers: bearer(viewer.sessionToken),
      payload: { identity: host.participant.identity },
    });
    expect(kickResponse.statusCode).toBe(403);
  });

  it("lets the host remove a participant and revokes their access", async () => {
    const host = await createRoom(context);
    const viewer = await joinRoom(context, host.room.inviteCode!);

    const response = await context.app.inject({
      method: "POST",
      url: `/api/rooms/${host.room.id}/kick`,
      headers: bearer(host.sessionToken),
      payload: { identity: viewer.participant.identity },
    });

    expect(response.statusCode).toBe(200);
    expect(response.json().participantCount).toBe(1);
    expect(context.livekit.removedParticipants).toContainEqual({
      roomId: host.room.id,
      identity: viewer.participant.identity,
    });

    const viewerAccess = await context.app.inject({
      method: "GET",
      url: `/api/rooms/${host.room.id}`,
      headers: bearer(viewer.sessionToken),
    });
    expect(viewerAccess.statusCode).toBe(401);
  });

  it("handles viewer leave and ends the room when the host leaves", async () => {
    const host = await createRoom(context);
    const viewer = await joinRoom(context, host.room.inviteCode!);

    const viewerLeave = await context.app.inject({
      method: "POST",
      url: `/api/rooms/${host.room.id}/leave`,
      headers: bearer(viewer.sessionToken),
    });
    expect(viewerLeave.statusCode).toBe(200);
    expect(viewerLeave.json().ended).toBe(false);

    const hostLeave = await context.app.inject({
      method: "POST",
      url: `/api/rooms/${host.room.id}/leave`,
      headers: bearer(host.sessionToken),
    });
    expect(hostLeave.statusCode).toBe(200);
    expect(hostLeave.json().ended).toBe(true);
    expect(context.livekit.deletedRooms).toContain(host.room.id);

    const afterLeave = await context.app.inject({
      method: "GET",
      url: `/api/rooms/${host.room.id}`,
      headers: bearer(host.sessionToken),
    });
    expect(afterLeave.statusCode).toBe(401);
  });

  it("ends a room on host request and revokes every session", async () => {
    const host = await createRoom(context);
    const viewer = await joinRoom(context, host.room.inviteCode!);

    const endResponse = await context.app.inject({
      method: "POST",
      url: `/api/rooms/${host.room.id}/end`,
      headers: bearer(host.sessionToken),
    });
    expect(endResponse.statusCode).toBe(200);

    for (const session of [host.sessionToken, viewer.sessionToken]) {
      const response = await context.app.inject({
        method: "GET",
        url: `/api/rooms/${host.room.id}`,
        headers: bearer(session),
      });
      expect(response.statusCode).toBe(401);
    }
  });

  it("rejects duplicate joins when the room is already full", async () => {
    const host = await createRoom(context);
    await joinRoom(context, host.room.inviteCode!);

    const duplicate = await context.app.inject({
      method: "POST",
      url: "/api/rooms/join",
      payload: { code: host.room.inviteCode, displayName: "Ana 2" },
    });
    expect(duplicate.statusCode).toBe(409);
  });

  it("returns consistent validation errors for unknown fields", async () => {
    const response = await context.app.inject({
      method: "POST",
      url: "/api/rooms",
      payload: { displayName: "Caleb", isAdmin: true },
    });
    expect(response.statusCode).toBe(400);
  });
});
