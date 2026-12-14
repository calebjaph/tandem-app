import "./styles.css";
import {
  checkHealth,
  createRoom,
  errorMessage,
  getRoom,
  joinRoom,
  normalizeServerUrl,
} from "./api";
import { resolveConnectionOptions } from "./connectionOptions";
import { icons } from "./icons";
import { homeTemplate, roomTemplate, splashTemplate } from "./markup";
import {
  RoomController,
  type ChatItem,
  type RoomCallbacks,
  type RoomPhase,
  type RosterEntry,
} from "./roomController";
import {
  clearSession,
  loadSession,
  loadSettings,
  saveSession,
  saveSettings,
} from "./storage";
import type { RoomAccess } from "./types";

const CODE_PATTERN = /^[23456789ABCDEFGHJKMNPQRSTVWXYZ]{8}$/;
const MAX_CHAT_MESSAGES = 200;

const appElement = document.querySelector<HTMLDivElement>("#app");
if (!appElement) {
  throw new Error("No se encontró el contenedor de la aplicación.");
}
const app: HTMLDivElement = appElement;

let settings = loadSettings();
const connectionOptions = resolveConnectionOptions();
let controller: RoomController | null = null;
let toastTimer: number | undefined;
let soundVolume = 100;
let muted = false;
let phase: RoomPhase = "connecting";
let sharingState = false;
let hostRoom = false;

function byId<T extends HTMLElement>(id: string): T | null {
  return document.getElementById(id) as T | null;
}

function isHostRole(access: RoomAccess): boolean {
  return access.participant.role === "host";
}

function formatInviteCode(code: string): string {
  const clean = code.replace(/[\s-]/g, "").toUpperCase();
  return clean.length === 8 ? `${clean.slice(0, 4)}-${clean.slice(4)}` : clean;
}

function normalizeCode(raw: string): string {
  return raw.trim().toUpperCase().replace(/[\s-]/g, "");
}

function showToast(message: string, kind: "info" | "error" = "info"): void {
  const toast = byId<HTMLDivElement>("toast");
  if (!toast) {
    return;
  }
  toast.textContent = message;
  toast.className = `toast ${kind}`;
  toast.hidden = false;
  window.clearTimeout(toastTimer);
  toastTimer = window.setTimeout(() => {
    toast.hidden = true;
  }, 4_500);
}

function setFormError(element: HTMLElement | null, message: string | null): void {
  if (!element) {
    return;
  }
  element.textContent = message ?? "";
  element.hidden = !message;
}

function setButtonBusy(
  button: HTMLButtonElement,
  busy: boolean,
  idleLabel: string,
  busyLabel: string,
): void {
  button.disabled = busy;
  button.textContent = busy ? busyLabel : idleLabel;
}

function stripJoinCodeParam(): void {
  const url = new URL(window.location.href);
  if (!url.searchParams.has("code")) {
    return;
  }
  url.searchParams.delete("code");
  const next = `${url.pathname}${url.search}${url.hash}`;
  window.history.replaceState({}, "", next === "" ? "/" : next);
}

function buildInviteLink(code: string): string {
  const url = new URL(window.location.href);
  url.search = "";
  url.hash = "";
  if (code) {
    url.searchParams.set("code", formatInviteCode(code));
  }
  return url.toString();
}

async function copyText(text: string): Promise<void> {
  try {
    await navigator.clipboard.writeText(text);
    showToast("Copiado al portapapeles.");
  } catch {
    window.prompt("Copia el contenido:", text);
  }
}

async function refreshServiceStatus(): Promise<void> {
  const pill = byId<HTMLSpanElement>("service-pill");
  const text = byId<HTMLSpanElement>("service-text");
  if (!pill || !text) {
    return;
  }

  pill.classList.remove("online", "warn", "offline");
  pill.classList.add("checking");
  text.textContent = "Comprobando servicio…";

  try {
    const health = await checkHealth(settings.serverUrl);
    pill.classList.remove("checking");
    if (health.status === "ok") {
      pill.classList.add("online");
      text.textContent = "Servicio en línea";
    } else {
      pill.classList.add("warn");
      text.textContent = "Servicio degradado";
    }
  } catch {
    pill.classList.remove("checking");
    pill.classList.add("offline");
    text.textContent = "Servicio sin conexión";
  }
}

function renderHome(notice?: string): void {
  controller = null;
  phase = "connecting";
  sharingState = false;
  hostRoom = false;
  document.title = "Tandem — Mira juntos";
  app.innerHTML = homeTemplate(connectionOptions.forceRelay);
  wireHome();
  void refreshServiceStatus();
  if (notice) {
    showToast(notice);
  }
}

function wireHome(): void {
  const createDialog = byId<HTMLDialogElement>("create-dialog");
  const settingsDialog = byId<HTMLDialogElement>("settings-dialog");

  byId<HTMLButtonElement>("open-create")?.addEventListener("click", () => {
    const nameInput = byId<HTMLInputElement>("create-name");
    if (nameInput) {
      nameInput.value = settings.displayName;
    }
    setFormError(byId("create-error"), null);
    createDialog?.showModal();
    nameInput?.focus();
  });

  byId<HTMLButtonElement>("open-join")?.addEventListener("click", () => {
    openJoinDialog();
  });

  byId<HTMLButtonElement>("open-settings")?.addEventListener("click", () => {
    const nameInput = byId<HTMLInputElement>("settings-name");
    const serverInput = byId<HTMLInputElement>("settings-server");
    if (nameInput) {
      nameInput.value = settings.displayName;
    }
    if (serverInput) {
      serverInput.value = settings.serverUrl;
    }
    setFormError(byId("settings-error"), null);
    settingsDialog?.showModal();
  });

  wireDialogClose();

  const createForm = byId<HTMLFormElement>("create-form");
  createForm?.addEventListener("submit", (event) => {
    event.preventDefault();
    void submitCreate();
  });

  const joinForm = byId<HTMLFormElement>("join-form");
  joinForm?.addEventListener("submit", (event) => {
    event.preventDefault();
    void submitJoin();
  });

  const joinCode = byId<HTMLInputElement>("join-code");
  joinCode?.addEventListener("input", () => {
    joinCode.value = joinCode.value.toUpperCase().replace(/[^A-Z0-9-]/g, "");
  });

  wireSettings(settingsDialog);
}

function openJoinDialog(initialCode?: string): void {
  const dialog = byId<HTMLDialogElement>("join-dialog");
  const codeInput = byId<HTMLInputElement>("join-code");
  const nameInput = byId<HTMLInputElement>("join-name");
  if (!dialog) {
    return;
  }

  if (codeInput) {
    codeInput.value = initialCode ? formatInviteCode(initialCode) : "";
  }
  if (nameInput) {
    nameInput.value = settings.displayName;
  }
  setFormError(byId("join-error"), null);
  dialog.showModal();

  if (codeInput && !codeInput.value) {
    codeInput.focus();
  } else {
    nameInput?.focus();
  }
}

async function submitCreate(): Promise<void> {
  const error = byId("create-error");
  const nameInput = byId<HTMLInputElement>("create-name");
  const roomNameInput = byId<HTMLInputElement>("create-room-name");
  const submit = byId<HTMLButtonElement>("create-submit");
  if (!nameInput || !submit) {
    return;
  }

  const displayName = nameInput.value.trim();
  if (!displayName) {
    setFormError(error, "Escribe tu nombre.");
    nameInput.focus();
    return;
  }

  try {
    const base = normalizeServerUrl(settings.serverUrl);
    setButtonBusy(submit, true, "Crear sala", "Creando sala…");
    const roomName = roomNameInput?.value.trim() ?? "";
    const access = await createRoom(
      base,
      displayName,
      roomName || undefined,
    );
    settings = { displayName, serverUrl: base };
    saveSettings(settings);
    saveSession({ serverUrl: base, access });
    byId<HTMLDialogElement>("create-dialog")?.close();
    stripJoinCodeParam();
    openRoom(access, base);
  } catch (caught) {
    setFormError(error, errorMessage(caught));
  } finally {
    setButtonBusy(submit, false, "Crear sala", "Creando sala…");
  }
}

async function submitJoin(): Promise<void> {
  const error = byId("join-error");
  const codeInput = byId<HTMLInputElement>("join-code");
  const nameInput = byId<HTMLInputElement>("join-name");
  const submit = byId<HTMLButtonElement>("join-submit");
  if (!codeInput || !nameInput || !submit) {
    return;
  }

  const code = normalizeCode(codeInput.value);
  if (!CODE_PATTERN.test(code)) {
    setFormError(error, "El código no es válido. Debe tener 8 caracteres.");
    codeInput.focus();
    return;
  }

  const displayName = nameInput.value.trim();
  if (!displayName) {
    setFormError(error, "Escribe tu nombre.");
    nameInput.focus();
    return;
  }

  try {
    const base = normalizeServerUrl(settings.serverUrl);
    setButtonBusy(submit, true, "Unirse a la sala", "Entrando…");
    const access = await joinRoom(base, code, displayName);
    settings = { displayName, serverUrl: base };
    saveSettings(settings);
    saveSession({ serverUrl: base, access });
    byId<HTMLDialogElement>("join-dialog")?.close();
    stripJoinCodeParam();
    openRoom(access, base);
  } catch (caught) {
    setFormError(error, errorMessage(caught));
  } finally {
    setButtonBusy(submit, false, "Unirse a la sala", "Entrando…");
  }
}

function wireSettings(dialog: HTMLDialogElement | null): void {
  const nameInput = byId<HTMLInputElement>("settings-name");
  const serverInput = byId<HTMLInputElement>("settings-server");
  const error = byId("settings-error");
  const saveButton = byId<HTMLButtonElement>("settings-save");
  const testButton = byId<HTMLButtonElement>("settings-test");
  if (!nameInput || !serverInput || !saveButton || !testButton) {
    return;
  }

  saveButton.addEventListener("click", () => {
    const displayName = nameInput.value.trim();
    if (!displayName) {
      setFormError(error, "Escribe tu nombre.");
      nameInput.focus();
      return;
    }

    try {
      const serverUrl = normalizeServerUrl(serverInput.value);
      settings = { displayName, serverUrl };
      saveSettings(settings);
      setFormError(error, null);
      dialog?.close();
      showToast("Ajustes guardados.");
      void refreshServiceStatus();
    } catch (caught) {
      setFormError(error, errorMessage(caught));
    }
  });

  testButton.addEventListener("click", () => {
    void (async () => {
      try {
        const base = normalizeServerUrl(serverInput.value);
        setButtonBusy(testButton, true, "Probar conexión", "Probando…");
        try {
          const health = await checkHealth(base, 6_000);
          setFormError(error, null);
          showToast(
            health.status === "ok"
              ? "Servicio en línea."
              : `Servicio ${health.status}.`,
          );
        } finally {
          setButtonBusy(testButton, false, "Probar conexión", "Probando…");
        }
      } catch (caught) {
        setFormError(error, errorMessage(caught));
      }
    })();
  });
}

function wireDialogClose(): void {
  document
    .querySelectorAll<HTMLButtonElement>("[data-close]")
    .forEach((button) => {
      button.addEventListener("click", () => {
        const targetId = button.dataset.close;
        if (targetId) {
          byId<HTMLDialogElement>(targetId)?.close();
        }
      });
    });
}

function openRoom(access: RoomAccess, serverUrl: string): void {
  hostRoom = isHostRole(access);
  phase = "connecting";
  sharingState = false;

  document.title = `${access.room.name} · Tandem`;
  app.innerHTML = roomTemplate(hostRoom, connectionOptions.forceRelay);

  const title = byId<HTMLElement>("room-title");
  if (title) {
    title.textContent = access.room.name;
  }
  const meta = byId<HTMLElement>("room-meta");
  if (meta) {
    meta.textContent = `Anfitrión: ${access.room.hostName}`;
  }

  const stageVideo = byId<HTMLVideoElement>("stage-video");
  if (!stageVideo) {
    renderHome("No se pudo inicializar el reproductor.");
    return;
  }

  wireRoom(access, stageVideo);
  controller = new RoomController(
    serverUrl,
    access,
    stageVideo,
    buildCallbacks(access),
    { forceRelay: connectionOptions.forceRelay },
  );
  void controller.connect();
}

function buildCallbacks(access: RoomAccess): RoomCallbacks {
  return {
    onPhase(nextPhase) {
      phase = nextPhase;
      updateConnectionBadge();
      setControlsReady(nextPhase === "connected");
    },
    onRoster(entries) {
      renderPeople(entries, access);
    },
    onChat(item) {
      appendChat(item);
    },
    onVideo(present) {
      const video = byId<HTMLVideoElement>("stage-video");
      const empty = byId<HTMLElement>("stage-empty");
      if (video) {
        video.hidden = !present;
      }
      if (empty) {
        empty.hidden = present;
      }
      updateEmptyState();
    },
    onMic(enabled) {
      const button = byId<HTMLButtonElement>("mic-button");
      if (!button) {
        return;
      }
      button.classList.toggle("active", enabled);
      button.innerHTML = `${enabled ? icons.mic : icons.micOff}<span>${enabled ? "Micrófono activo" : "Micrófono"}</span>`;
    },
    onSharing(sharing) {
      sharingState = sharing;
      const button = byId<HTMLButtonElement>("share-button");
      if (button) {
        button.classList.toggle("active", sharing);
        button.innerHTML = `${sharing ? icons.stopScreen : icons.screen}<span>${sharing ? "Detener transmisión" : "Compartir pantalla"}</span>`;
      }
      const hint = byId<HTMLElement>("share-hint");
      if (hint) {
        hint.hidden = !sharing;
      }
      updateConnectionBadge();
      updateEmptyState();
    },
    onAudioBlocked(blocked) {
      const banner = byId<HTMLButtonElement>("audio-banner");
      if (banner) {
        banner.hidden = !blocked;
      }
    },
    onRoomInfo(room) {
      const title = byId<HTMLElement>("room-title");
      if (title) {
        title.textContent = room.name;
      }
      const meta = byId<HTMLElement>("room-meta");
      if (meta) {
        meta.textContent = `Anfitrión: ${room.hostName}`;
      }
    },
    onError(message) {
      showToast(message, "error");
    },
    onEnded(message) {
      clearSession();
      controller = null;
      const overlay = byId<HTMLElement>("room-overlay");
      const overlayMessage = byId<HTMLElement>("overlay-message");
      if (!overlay) {
        renderHome(message);
        return;
      }
      if (overlayMessage) {
        overlayMessage.textContent = message;
      }
      overlay.hidden = false;
    },
  };
}

function wireRoom(access: RoomAccess, stageVideo: HTMLVideoElement): void {
  wireDialogClose();

  const tabChat = byId<HTMLButtonElement>("tab-chat");
  const tabPeople = byId<HTMLButtonElement>("tab-people");
  const chatPanel = byId<HTMLElement>("chat-panel");
  const peoplePanel = byId<HTMLElement>("people-panel");

  const selectTab = (tab: "chat" | "people"): void => {
    const isChat = tab === "chat";
    tabChat?.classList.toggle("active", isChat);
    tabPeople?.classList.toggle("active", !isChat);
    tabChat?.setAttribute("aria-selected", String(isChat));
    tabPeople?.setAttribute("aria-selected", String(!isChat));
    if (chatPanel) {
      chatPanel.hidden = !isChat;
    }
    if (peoplePanel) {
      peoplePanel.hidden = isChat;
    }
  };

  tabChat?.addEventListener("click", () => selectTab("chat"));
  tabPeople?.addEventListener("click", () => selectTab("people"));

  const chatForm = byId<HTMLFormElement>("chat-form");
  const chatInput = byId<HTMLInputElement>("chat-input");
  chatForm?.addEventListener("submit", (event) => {
    event.preventDefault();
    if (!chatInput) {
      return;
    }
    const text = chatInput.value;
    if (!text.trim()) {
      return;
    }
    chatInput.value = "";
    void controller?.sendChat(text);
  });

  const micButton = byId<HTMLButtonElement>("mic-button");
  micButton?.addEventListener("click", () => {
    void controller?.toggleMic();
  });

  const shareButton = byId<HTMLButtonElement>("share-button");
  shareButton?.addEventListener("click", () => {
    void controller?.toggleScreenShare();
  });

  const soundButton = byId<HTMLButtonElement>("sound-button");
  const volume = byId<HTMLInputElement>("volume");
  const updateSoundButton = (): void => {
    if (!soundButton) {
      return;
    }
    soundButton.classList.toggle("active", !muted);
    soundButton.innerHTML = `${muted ? icons.volumeOff : icons.volume}<span>${muted ? "Sin sonido" : "Sonido"}</span>`;
  };

  soundButton?.addEventListener("click", () => {
    if (!volume) {
      return;
    }
    if (muted || Number(volume.value) === 0) {
      volume.value = String(soundVolume || 100);
      muted = false;
    } else {
      soundVolume = Number(volume.value);
      volume.value = "0";
      muted = true;
    }
    controller?.setOutputVolume(Number(volume.value) / 100);
    updateSoundButton();
  });

  volume?.addEventListener("input", () => {
    const value = Number(volume.value);
    controller?.setOutputVolume(value / 100);
    if (value > 0) {
      soundVolume = value;
      muted = false;
    } else {
      muted = true;
    }
    updateSoundButton();
  });

  const audioBanner = byId<HTMLButtonElement>("audio-banner");
  audioBanner?.addEventListener("click", () => {
    void controller?.enableAudio();
  });

  const leaveButton = byId<HTMLButtonElement>("leave-button");
  leaveButton?.addEventListener("click", () => {
    void (async () => {
      const active = controller;
      if (!active) {
        return;
      }

      if (hostRoom) {
        const confirmed = window.confirm(
          "¿Finalizar la sala? Todos los participantes serán desconectados.",
        );
        if (!confirmed) {
          return;
        }
        leaveButton.disabled = true;
        await active.end();
        clearSession();
        renderHome("Sala finalizada.");
      } else {
        leaveButton.disabled = true;
        await active.leave();
        clearSession();
        renderHome("Has salido de la sala.");
      }
    })();
  });

  const overlayHome = byId<HTMLButtonElement>("overlay-home");
  overlayHome?.addEventListener("click", () => {
    renderHome();
  });

  const inviteButton = byId<HTMLButtonElement>("invite-button");
  inviteButton?.addEventListener("click", () => {
    const code = access.room.inviteCode ?? "";
    const codeElement = byId<HTMLElement>("invite-code");
    if (codeElement) {
      codeElement.textContent = formatInviteCode(code) || "————";
    }
    const linkInput = byId<HTMLInputElement>("invite-web-link");
    if (linkInput) {
      linkInput.value = buildInviteLink(code);
    }
    byId<HTMLDialogElement>("invite-dialog")?.showModal();
  });

  byId<HTMLButtonElement>("copy-code")?.addEventListener("click", () => {
    void copyText(formatInviteCode(access.room.inviteCode ?? ""));
  });

  byId<HTMLButtonElement>("copy-web-link")?.addEventListener("click", () => {
    void copyText(buildInviteLink(access.room.inviteCode ?? ""));
  });

  byId<HTMLButtonElement>("close-invite")?.addEventListener("click", () => {
    byId<HTMLDialogElement>("invite-dialog")?.close();
  });

  byId<HTMLElement>("people-list")?.addEventListener("click", (event) => {
    const target = event.target;
    if (!(target instanceof Element)) {
      return;
    }
    const button = target.closest<HTMLButtonElement>("[data-kick]");
    if (!button) {
      return;
    }
    const identity = button.dataset.kick;
    if (!identity || !controller) {
      return;
    }
    if (!window.confirm("¿Expulsar a este participante de la sala?")) {
      return;
    }
    void controller.kick(identity);
  });

  stageVideo.addEventListener("click", () => {
    if (!muted) {
      return;
    }
    void controller?.enableAudio();
  });

  setControlsReady(false);
  updateEmptyState();
  updateConnectionBadge();
}

function setControlsReady(ready: boolean): void {
  const mic = byId<HTMLButtonElement>("mic-button");
  const share = byId<HTMLButtonElement>("share-button");
  const chat = byId<HTMLInputElement>("chat-input");
  const chatButton = byId<HTMLButtonElement>("chat-form")?.querySelector("button");

  if (mic) {
    mic.disabled = !ready;
  }
  if (share) {
    share.disabled = !ready;
  }
  if (chat) {
    chat.disabled = !ready;
  }
  if (chatButton instanceof HTMLButtonElement) {
    chatButton.disabled = !ready;
  }
}

function updateConnectionBadge(): void {
  const pill = byId<HTMLSpanElement>("connection-pill");
  const text = byId<HTMLSpanElement>("connection-text");
  if (!pill || !text) {
    return;
  }

  pill.classList.remove("checking", "online", "warn", "offline");
  switch (phase) {
    case "connecting":
      pill.classList.add("checking");
      text.textContent = "Conectando…";
      break;
    case "connected":
      pill.classList.add("online");
      text.textContent = sharingState ? "En vivo" : "Conectado";
      break;
    case "reconnecting":
      pill.classList.add("warn");
      text.textContent = "Reconectando…";
      break;
    case "ended":
      pill.classList.add("offline");
      text.textContent = "Desconectado";
      break;
  }
}

function updateEmptyState(): void {
  const text = byId<HTMLElement>("stage-empty-text");
  if (!text) {
    return;
  }
  if (hostRoom) {
    text.textContent = sharingState
      ? "Iniciando transmisión…"
      : "Comparte tu pantalla para empezar.";
  } else {
    text.textContent = "Esperando la transmisión del anfitrión…";
  }
}

function renderPeople(entries: RosterEntry[], access: RoomAccess): void {
  const list = byId<HTMLUListElement>("people-list");
  const count = byId<HTMLElement>("people-count");
  if (count) {
    count.textContent = String(entries.length);
  }
  if (!list) {
    return;
  }

  list.replaceChildren();
  const canKick = isHostRole(access);

  for (const entry of entries) {
    const item = document.createElement("li");
    item.className = "person";

    const avatar = document.createElement("span");
    avatar.className = "avatar";
    avatar.textContent = initials(entry.name);

    const info = document.createElement("div");
    info.className = "person-info";

    const name = document.createElement("strong");
    name.textContent = entry.isLocal ? `${entry.name} (tú)` : entry.name;

    const role = document.createElement("span");
    role.textContent = entry.role === "host" ? "Anfitrión" : "Espectador";

    info.append(name, role);
    item.append(avatar, info);

    if (canKick && !entry.isLocal && entry.role === "viewer") {
      const kick = document.createElement("button");
      kick.type = "button";
      kick.className = "icon-button danger";
      kick.title = "Expulsar";
      kick.setAttribute("aria-label", `Expulsar a ${entry.name}`);
      kick.dataset.kick = entry.identity;
      kick.innerHTML = icons.close;
      item.append(kick);
    }

    list.append(item);
  }
}

function initials(name: string): string {
  const parts = name.trim().split(/\s+/).slice(0, 2);
  return parts.map((part) => part.charAt(0).toUpperCase()).join("") || "?";
}

function appendChat(item: ChatItem): void {
  const messages = byId<HTMLElement>("messages");
  if (!messages) {
    return;
  }

  byId("chat-empty")?.remove();

  const atBottom =
    messages.scrollHeight - messages.scrollTop - messages.clientHeight < 80;

  const article = document.createElement("article");
  article.className = `message${item.isMine ? " mine" : ""}`;

  const meta = document.createElement("div");
  meta.className = "message-meta";

  const sender = document.createElement("strong");
  sender.textContent = item.senderName;

  const time = document.createElement("time");
  time.dateTime = item.sentAt.toISOString();
  time.textContent = item.sentAt.toLocaleTimeString("es", {
    hour: "2-digit",
    minute: "2-digit",
  });

  meta.append(sender, time);

  const text = document.createElement("p");
  text.textContent = item.text;

  article.append(meta, text);
  messages.append(article);

  while (messages.children.length > MAX_CHAT_MESSAGES) {
    messages.firstElementChild?.remove();
  }

  if (atBottom) {
    messages.scrollTop = messages.scrollHeight;
  }
}

async function boot(): Promise<void> {
  if (connectionOptions.forceRelay) {
    console.info(
      `[tandem] TURN relay mode enabled via ${connectionOptions.source ?? "unknown"}.`,
    );
  }

  const params = new URLSearchParams(window.location.search);
  const requestedCode = params.get("code")?.trim() ?? "";
  const stored = loadSession();

  if (!requestedCode && stored) {
    app.innerHTML = splashTemplate();
    try {
      const room = await getRoom(
        stored.serverUrl,
        stored.access.room.id,
        stored.access.sessionToken,
        5_000,
      );
      if (room.status === "active") {
        const access: RoomAccess = { ...stored.access, room };
        saveSession({ serverUrl: stored.serverUrl, access });
        openRoom(access, stored.serverUrl);
        return;
      }
    } catch {
      // The stored session is no longer usable.
    }
    clearSession();
  }

  renderHome();
  if (requestedCode) {
    openJoinDialog(requestedCode);
  }
}

void boot();
