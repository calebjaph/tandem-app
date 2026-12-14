import type { RoomAccess } from "./types";

export interface WebSettings {
  displayName: string;
  serverUrl: string;
}

export interface StoredSession {
  serverUrl: string;
  access: RoomAccess;
}

const SETTINGS_KEY = "tandem.web.settings.v1";
const SESSION_KEY = "tandem.web.session.v1";

export function defaultServerUrl(): string {
  const configured = import.meta.env.VITE_DEFAULT_SERVER_URL?.trim();
  if (configured) {
    return configured;
  }
  return import.meta.env.DEV ? "" : window.location.origin;
}

export function loadSettings(): WebSettings {
  try {
    const raw = window.localStorage.getItem(SETTINGS_KEY);
    if (raw) {
      const parsed = JSON.parse(raw) as Partial<WebSettings>;
      return {
        displayName:
          typeof parsed.displayName === "string" ? parsed.displayName : "",
        serverUrl:
          typeof parsed.serverUrl === "string"
            ? parsed.serverUrl
            : defaultServerUrl(),
      };
    }
  } catch {
    // Ignore unreadable settings and fall back to defaults.
  }

  return { displayName: "", serverUrl: defaultServerUrl() };
}

export function saveSettings(settings: WebSettings): void {
  try {
    window.localStorage.setItem(SETTINGS_KEY, JSON.stringify(settings));
  } catch {
    // Storage may be unavailable in private mode; settings stay in memory.
  }
}

export function loadSession(): StoredSession | null {
  try {
    const raw = window.sessionStorage.getItem(SESSION_KEY);
    if (!raw) {
      return null;
    }
    const parsed = JSON.parse(raw) as Partial<StoredSession>;
    if (
      typeof parsed.serverUrl === "string" &&
      parsed.access &&
      typeof parsed.access === "object" &&
      parsed.access.sessionToken &&
      parsed.access.room
    ) {
      return { serverUrl: parsed.serverUrl, access: parsed.access };
    }
  } catch {
    // Ignore corrupt sessions.
  }
  return null;
}

export function saveSession(session: StoredSession): void {
  try {
    window.sessionStorage.setItem(SESSION_KEY, JSON.stringify(session));
  } catch {
    // Ignore storage failures.
  }
}

export function clearSession(): void {
  try {
    window.sessionStorage.removeItem(SESSION_KEY);
  } catch {
    // Ignore storage failures.
  }
}
