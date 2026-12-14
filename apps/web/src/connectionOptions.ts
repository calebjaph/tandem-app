export interface ConnectionOptions {
  forceRelay: boolean;
  source: "env" | "url" | null;
}

const TRUTHY = new Set(["1", "true", "yes", "on", "relay", "turn", "turns"]);
const FALSY = new Set(["0", "false", "no", "off", "direct"]);

function parseFlag(raw: string | null | undefined): boolean | null {
  if (raw === null || raw === undefined) {
    return null;
  }
  const value = raw.trim().toLowerCase();
  if (!value) {
    return null;
  }
  if (TRUTHY.has(value)) {
    return true;
  }
  if (FALSY.has(value)) {
    return false;
  }
  return null;
}

/**
 * Resolve the ICE transport policy for the web client.
 *
 * `?relay=1` (or `?turn=1`) forces `iceTransportPolicy: "relay"` for this tab.
 * `?relay` with no value also enables it; `?relay=0` disables it.
 * `VITE_FORCE_RELAY=true` enables it for every session of a build.
 */
export function resolveConnectionOptions(
  search: string = window.location.search,
): ConnectionOptions {
  const params = new URLSearchParams(search);
  const hasUrlFlag = params.has("relay") || params.has("turn");
  const urlFlag = parseFlag(params.get("relay") ?? params.get("turn"));

  if (hasUrlFlag) {
    return { forceRelay: urlFlag !== false, source: "url" };
  }

  if (parseFlag(import.meta.env.VITE_FORCE_RELAY) === true) {
    return { forceRelay: true, source: "env" };
  }

  return { forceRelay: false, source: null };
}
