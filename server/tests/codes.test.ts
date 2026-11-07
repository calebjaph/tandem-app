import { describe, expect, it } from "vitest";
import { formatInviteCode, generateInviteCode, normalizeInviteCode } from "../src/security/codes.js";
import { hashSessionToken, sessionHashesMatch } from "../src/security/session.js";

describe("invite codes", () => {
  it("generates eight-character codes without ambiguous characters", () => {
    const seen = new Set<string>();

    for (let index = 0; index < 200; index += 1) {
      const code = generateInviteCode();
      expect(code).toHaveLength(8);
      expect(code).toMatch(/^[2-9A-HJKMNP-TV-Z]{8}$/);
      expect(code).not.toMatch(/[01ILOU]/);
      seen.add(code);
    }

    expect(seen.size).toBeGreaterThan(195);
  });

  it("normalizes user input", () => {
    expect(normalizeInviteCode(" abcd-2345 ")).toBe("ABCD2345");
  });

  it("rejects malformed codes", () => {
    expect(() => normalizeInviteCode("ABC")).toThrow();
    expect(() => normalizeInviteCode("ABCD2340")).toThrow();
    expect(() => normalizeInviteCode("ABCD 2345!")).toThrow();
  });

  it("formats for display", () => {
    expect(formatInviteCode("ABCD2345")).toBe("ABCD-2345");
  });
});

describe("session tokens", () => {
  it("hashes are stable and comparable in constant time", () => {
    const token = "a-secret-session-token";
    const first = hashSessionToken(token);
    const second = hashSessionToken(token);
    const other = hashSessionToken("another-token");

    expect(first).toBe(second);
    expect(first).toHaveLength(64);
    expect(sessionHashesMatch(first, second)).toBe(true);
    expect(sessionHashesMatch(first, other)).toBe(false);
  });
});
