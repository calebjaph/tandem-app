import type {
  ApiErrorEnvelope,
  HealthResponse,
  RoomAccess,
  RoomSummary,
} from "./types";

export class ApiError extends Error {
  readonly status: number;
  readonly code: string | undefined;

  constructor(status: number, message: string, code?: string) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.code = code;
  }
}

export function normalizeServerUrl(raw: string): string {
  let value = raw.trim();
  if (!value) {
    return "";
  }

  if (!/^[a-z][a-z0-9+.-]*:\/\//i.test(value)) {
    value = `http://${value}`;
  }

  while (value.endsWith("/")) {
    value = value.slice(0, -1);
  }

  let url: URL;
  try {
    url = new URL(value);
  } catch {
    throw new ApiError(0, "La dirección del servidor no es válida.");
  }

  if (url.protocol !== "http:" && url.protocol !== "https:") {
    throw new ApiError(0, "La dirección del servidor debe usar http:// o https://.");
  }

  return value;
}

function endpoint(base: string, path: string): string {
  const normalized = normalizeServerUrl(base);
  const suffix = path.startsWith("/") ? path : `/${path}`;
  return normalized ? `${normalized}${suffix}` : suffix;
}

interface RequestOptions {
  method?: string;
  token?: string;
  body?: unknown;
  allowStatus?: number[];
  timeoutMs?: number;
}

async function request<T>(
  base: string,
  path: string,
  options: RequestOptions = {},
): Promise<T> {
  const {
    method = "GET",
    token,
    body,
    allowStatus = [200],
    timeoutMs = 20_000,
  } = options;

  const controller = new AbortController();
  const timer = window.setTimeout(() => controller.abort(), timeoutMs);

  let response: Response;
  try {
    const headers: Record<string, string> = { Accept: "application/json" };
    if (body !== undefined) {
      headers["Content-Type"] = "application/json";
    }
    if (token) {
      headers.Authorization = `Bearer ${token}`;
    }

    response = await fetch(endpoint(base, path), {
      method,
      headers,
      body: body === undefined ? null : JSON.stringify(body),
      signal: controller.signal,
      cache: "no-store",
    });
  } catch (error) {
    if (error instanceof DOMException && error.name === "AbortError") {
      throw new ApiError(0, "El servidor tardó demasiado en responder.");
    }
    throw new ApiError(
      0,
      "No se pudo conectar con el servidor. Revisa la red y la dirección del servicio.",
    );
  } finally {
    window.clearTimeout(timer);
  }

  const text = await response.text();
  let payload: unknown;
  if (text) {
    try {
      payload = JSON.parse(text);
    } catch {
      payload = undefined;
    }
  }

  if (!allowStatus.includes(response.status)) {
    const envelope = payload as ApiErrorEnvelope | undefined;
    throw new ApiError(
      response.status,
      envelope?.error?.message ?? `El servidor respondió con HTTP ${response.status}.`,
      envelope?.error?.code,
    );
  }

  if (!text) {
    return undefined as T;
  }

  return payload as T;
}

export async function checkHealth(
  base: string,
  timeoutMs = 5_000,
): Promise<HealthResponse> {
  return request<HealthResponse>(base, "/api/health", {
    allowStatus: [200, 503],
    timeoutMs,
  });
}

export async function createRoom(
  base: string,
  displayName: string,
  name?: string,
): Promise<RoomAccess> {
  return request<RoomAccess>(base, "/api/rooms", {
    method: "POST",
    body: name ? { displayName, name } : { displayName },
    allowStatus: [201],
  });
}

export async function joinRoom(
  base: string,
  code: string,
  displayName: string,
): Promise<RoomAccess> {
  return request<RoomAccess>(base, "/api/rooms/join", {
    method: "POST",
    body: { code, displayName },
  });
}

export async function getRoom(
  base: string,
  roomId: string,
  sessionToken: string,
  timeoutMs = 20_000,
): Promise<RoomSummary> {
  return request<RoomSummary>(base, `/api/rooms/${roomId}`, {
    token: sessionToken,
    timeoutMs,
  });
}

export async function leaveRoom(
  base: string,
  roomId: string,
  sessionToken: string,
): Promise<{ ended: boolean }> {
  return request<{ ended: boolean }>(base, `/api/rooms/${roomId}/leave`, {
    method: "POST",
    token: sessionToken,
  });
}

export async function endRoom(
  base: string,
  roomId: string,
  sessionToken: string,
): Promise<void> {
  await request<{ ended: boolean }>(base, `/api/rooms/${roomId}/end`, {
    method: "POST",
    token: sessionToken,
  });
}

export async function kickParticipant(
  base: string,
  roomId: string,
  sessionToken: string,
  identity: string,
): Promise<RoomSummary> {
  return request<RoomSummary>(base, `/api/rooms/${roomId}/kick`, {
    method: "POST",
    token: sessionToken,
    body: { identity },
  });
}

export function errorMessage(error: unknown): string {
  if (error instanceof ApiError) {
    return error.message;
  }
  if (error instanceof Error && error.message) {
    return error.message;
  }
  return "Ocurrió un error inesperado.";
}
