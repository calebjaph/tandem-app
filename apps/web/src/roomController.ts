import {
  DisconnectReason,
  Room,
  RoomEvent,
  Track,
  type Participant,
  type RemoteParticipant,
  type RemoteTrack,
  type RemoteTrackPublication,
  type TrackPublication,
} from "livekit-client";
import {
  ApiError,
  endRoom,
  getRoom,
  kickParticipant,
  leaveRoom,
} from "./api";
import type {
  ParticipantSummary,
  RoomAccess,
  RoomRole,
  RoomSummary,
} from "./types";

const CHAT_TOPIC = "tandem.chat";
const MAX_CHAT_LENGTH = 500;
const ROOM_POLL_INTERVAL = 12_000;

export type RoomPhase = "connecting" | "connected" | "reconnecting" | "ended";

export interface RosterEntry extends ParticipantSummary {
  isLocal: boolean;
}

export interface ChatItem {
  id: string;
  senderIdentity: string;
  senderName: string;
  text: string;
  sentAt: Date;
  isMine: boolean;
}

export interface RoomCallbacks {
  onPhase(phase: RoomPhase): void;
  onRoster(entries: RosterEntry[]): void;
  onChat(item: ChatItem): void;
  onVideo(present: boolean): void;
  onMic(enabled: boolean): void;
  onSharing(sharing: boolean): void;
  onAudioBlocked(blocked: boolean): void;
  onRoomInfo(room: RoomSummary): void;
  onError(message: string): void;
  onEnded(message: string): void;
}

export class RoomController {
  private readonly room = new Room({ adaptiveStream: true, dynacast: true });
  private readonly apiBase: string;
  private readonly access: RoomAccess;
  private readonly stageVideo: HTMLVideoElement;
  private readonly callbacks: RoomCallbacks;
  private readonly forceRelay: boolean;
  private readonly audioElements = new Map<Track, HTMLMediaElement>();
  private currentVideoTrack: Track | null = null;
  private pollTimer: number | undefined;
  private closed = false;
  private finished = false;
  private outputVolume = 1;

  constructor(
    apiBase: string,
    access: RoomAccess,
    stageVideo: HTMLVideoElement,
    callbacks: RoomCallbacks,
    options: { forceRelay: boolean } = { forceRelay: false },
  ) {
    this.apiBase = apiBase;
    this.access = access;
    this.stageVideo = stageVideo;
    this.callbacks = callbacks;
    this.forceRelay = options.forceRelay;
    this.registerEvents();
  }

  get relayMode(): boolean {
    return this.forceRelay;
  }

  get isHost(): boolean {
    return this.access.participant.role === "host";
  }

  get displayName(): string {
    return this.access.participant.name;
  }

  async connect(): Promise<void> {
    this.callbacks.onPhase("connecting");
    this.callbacks.onRoster(this.buildRoster());

    if (this.forceRelay) {
      console.info(
        "[tandem] TURN relay mode: rtcConfig.iceTransportPolicy=\"relay\". Direct host/srflx candidates are disabled.",
      );
    }

    try {
      await this.room.connect(
        this.access.livekit.url,
        this.access.livekit.token,
        this.forceRelay
          ? {
              autoSubscribe: true,
              rtcConfig: { iceTransportPolicy: "relay" },
            }
          : { autoSubscribe: true },
      );
    } catch (error) {
      if (this.closed) {
        return;
      }
      console.error("[tandem] LiveKit connect failed", error);
      this.finished = true;
      this.cleanupMedia();
      this.callbacks.onPhase("ended");
      this.callbacks.onEnded(
        this.forceRelay
          ? "No se pudo conectar usando TURN (modo relay). Comprueba que TURN_UDP_PORT, el rango relay 50101-50200 y los puertos 50000-50100/udp estén abiertos y coincidan con LiveKit. Prueba también ?relay=false o el puerto ICE/TCP 7881."
          : "No se pudo conectar con la sala. Revisa la red, el servidor y el enlace de LiveKit.",
      );
      return;
    }

    if (this.closed) {
      void this.room.disconnect();
      return;
    }

    this.callbacks.onPhase("connected");
    this.callbacks.onRoster(this.buildRoster());
    this.callbacks.onMic(this.room.localParticipant.isMicrophoneEnabled);
    this.callbacks.onSharing(this.isSharing());
    this.refreshVideo();
    await this.tryStartAudio();
    this.startPolling();
  }

  async toggleMic(): Promise<void> {
    const local = this.room.localParticipant;
    const next = !local.isMicrophoneEnabled;

    try {
      await local.setMicrophoneEnabled(next);
    } catch (error) {
      this.callbacks.onError(microphoneErrorMessage(error));
      return;
    }

    this.callbacks.onMic(local.isMicrophoneEnabled);
  }

  async enableAudio(): Promise<void> {
    await this.tryStartAudio();
  }

  async toggleScreenShare(): Promise<void> {
    if (!this.isHost) {
      return;
    }

    const local = this.room.localParticipant;
    const sharing = this.isSharing();

    if (sharing) {
      try {
        await local.setScreenShareEnabled(false);
      } catch {
        this.callbacks.onError("No se pudo detener la transmisión.");
      }
    } else {
      try {
        await local.setScreenShareEnabled(true, {
          audio: true,
          systemAudio: "include",
          selfBrowserSurface: "exclude",
        });
      } catch (error) {
        if (isCancellation(error)) {
          return;
        }
        try {
          await local.setScreenShareEnabled(true, {
            audio: false,
            selfBrowserSurface: "exclude",
          });
          this.callbacks.onError(
            "Compartes solo vídeo: este navegador no permite capturar el audio del sistema.",
          );
        } catch (retryError) {
          if (!isCancellation(retryError)) {
            this.callbacks.onError(screenShareErrorMessage(retryError));
          }
          return;
        }
      }
    }

    this.callbacks.onSharing(this.isSharing());
    this.callbacks.onMic(local.isMicrophoneEnabled);
    this.refreshVideo();
  }

  async sendChat(raw: string): Promise<void> {
    const text = raw.trim().slice(0, MAX_CHAT_LENGTH);
    if (!text) {
      return;
    }

    const envelope = {
      id: crypto.randomUUID(),
      senderName: this.displayName,
      text,
      sentAt: new Date().toISOString(),
    };

    try {
      await this.room.localParticipant.publishData(
        new TextEncoder().encode(JSON.stringify(envelope)),
        { reliable: true, topic: CHAT_TOPIC },
      );
    } catch {
      this.callbacks.onError("No se pudo enviar el mensaje.");
      return;
    }

    this.callbacks.onChat({
      id: envelope.id,
      senderIdentity: this.access.participant.identity,
      senderName: envelope.senderName,
      text: envelope.text,
      sentAt: new Date(envelope.sentAt),
      isMine: true,
    });
  }

  setOutputVolume(volume: number): void {
    this.outputVolume = Math.min(1, Math.max(0, volume));
    for (const element of this.audioElements.values()) {
      element.volume = this.outputVolume;
    }
  }

  async kick(identity: string): Promise<void> {
    try {
      const room = await kickParticipant(
        this.apiBase,
        this.access.room.id,
        this.access.sessionToken,
        identity,
      );
      this.callbacks.onRoomInfo(room);
      this.callbacks.onRoster(this.buildRoster());
    } catch (error) {
      this.callbacks.onError(
        error instanceof ApiError ? error.message : "No se pudo expulsar al participante.",
      );
    }
  }

  async leave(): Promise<void> {
    if (this.closed) {
      return;
    }
    this.closed = true;
    this.stopPolling();

    try {
      await leaveRoom(
        this.apiBase,
        this.access.room.id,
        this.access.sessionToken,
      );
    } catch {
      // Leaving locally is still the right behavior if the API is unreachable.
    }

    this.cleanupMedia();
    try {
      await this.room.disconnect();
    } catch {
      // Ignore teardown failures.
    }
  }

  async end(): Promise<void> {
    if (this.closed) {
      return;
    }
    this.closed = true;
    this.stopPolling();

    try {
      await endRoom(this.apiBase, this.access.room.id, this.access.sessionToken);
    } catch (error) {
      this.callbacks.onError(
        error instanceof ApiError
          ? error.message
          : "No se pudo finalizar la sala en el servidor.",
      );
    }

    this.cleanupMedia();
    try {
      await this.room.disconnect();
    } catch {
      // Ignore teardown failures.
    }
  }

  private registerEvents(): void {
    this.room
      .on(RoomEvent.Reconnecting, () => this.callbacks.onPhase("reconnecting"))
      .on(RoomEvent.SignalReconnecting, () =>
        this.callbacks.onPhase("reconnecting"),
      )
      .on(RoomEvent.Reconnected, () => {
        this.callbacks.onPhase("connected");
        this.callbacks.onRoster(this.buildRoster());
        this.refreshVideo();
        void this.tryStartAudio();
      })
      .on(RoomEvent.Disconnected, (reason?: DisconnectReason) =>
        this.handleDisconnected(reason),
      )
      .on(RoomEvent.ParticipantConnected, () => {
        this.callbacks.onRoster(this.buildRoster());
        this.refreshVideo();
      })
      .on(RoomEvent.ParticipantDisconnected, () => {
        this.callbacks.onRoster(this.buildRoster());
        this.refreshVideo();
      })
      .on(RoomEvent.ParticipantMetadataChanged, () =>
        this.callbacks.onRoster(this.buildRoster()),
      )
      .on(
        RoomEvent.TrackSubscribed,
        (track: RemoteTrack, publication: RemoteTrackPublication) =>
          this.handleTrackSubscribed(track, publication),
      )
      .on(RoomEvent.TrackUnsubscribed, (track: RemoteTrack) =>
        this.handleTrackUnsubscribed(track),
      )
      .on(RoomEvent.TrackUnpublished, () => this.refreshVideo())
      .on(RoomEvent.TrackMuted, (publication: TrackPublication) => {
        this.refreshVideo();
        this.syncMic(publication);
      })
      .on(RoomEvent.TrackUnmuted, (publication: TrackPublication) => {
        this.refreshVideo();
        this.syncMic(publication);
      })
      .on(RoomEvent.LocalTrackPublished, () => {
        this.callbacks.onSharing(this.isSharing());
        this.callbacks.onMic(
          this.room.localParticipant.isMicrophoneEnabled,
        );
        this.refreshVideo();
      })
      .on(RoomEvent.LocalTrackUnpublished, () => {
        this.callbacks.onSharing(this.isSharing());
        this.callbacks.onMic(
          this.room.localParticipant.isMicrophoneEnabled,
        );
        this.refreshVideo();
      })
      .on(
        RoomEvent.DataReceived,
        (
          payload: Uint8Array,
          participant: RemoteParticipant | undefined,
          _kind: unknown,
          topic: string | undefined,
        ) => this.handleData(payload, participant, topic),
      )
      .on(RoomEvent.AudioPlaybackStatusChanged, () =>
        this.callbacks.onAudioBlocked(!this.room.canPlaybackAudio),
      );
  }

  private handleTrackSubscribed(
    track: RemoteTrack,
    publication: RemoteTrackPublication,
  ): void {
    if (track.kind === Track.Kind.Audio) {
      const element = track.attach();
      element.style.display = "none";
      element.volume = this.outputVolume;
      document.body.appendChild(element);
      this.audioElements.set(track, element);
      void this.tryStartAudio();
    }

    if (publication.source === Track.Source.ScreenShare) {
      this.refreshVideo();
    }
  }

  private handleTrackUnsubscribed(track: RemoteTrack): void {
    const element = this.audioElements.get(track);
    if (element) {
      track.detach(element);
      element.remove();
      this.audioElements.delete(track);
    }
    this.refreshVideo();
  }

  private handleData(
    payload: Uint8Array,
    participant: RemoteParticipant | undefined,
    topic: string | undefined,
  ): void {
    if (topic !== CHAT_TOPIC) {
      return;
    }

    let value: unknown;
    try {
      value = JSON.parse(new TextDecoder().decode(payload));
    } catch {
      return;
    }

    if (!value || typeof value !== "object") {
      return;
    }

    const record = value as Record<string, unknown>;
    const text =
      typeof record.text === "string"
        ? record.text.trim().slice(0, MAX_CHAT_LENGTH)
        : "";
    if (!text) {
      return;
    }

    const senderName =
      typeof record.senderName === "string" && record.senderName.trim()
        ? record.senderName.trim().slice(0, 40)
        : (participant?.name ?? "Participante");
    const id =
      typeof record.id === "string" && record.id
        ? record.id
        : crypto.randomUUID();
    const parsedDate =
      typeof record.sentAt === "string" ? new Date(record.sentAt) : null;
    const sentAt =
      parsedDate && !Number.isNaN(parsedDate.getTime())
        ? parsedDate
        : new Date();

    this.callbacks.onChat({
      id,
      senderIdentity: participant?.identity ?? "",
      senderName,
      text,
      sentAt,
      isMine: participant?.identity === this.access.participant.identity,
    });
  }

  private async tryStartAudio(): Promise<void> {
    try {
      await this.room.startAudio();
    } catch {
      // The browser may require an explicit user gesture.
    }
    this.callbacks.onAudioBlocked(!this.room.canPlaybackAudio);
  }

  private isSharing(): boolean {
    return (
      this.room.localParticipant.getTrackPublication(
        Track.Source.ScreenShare,
      ) !== undefined
    );
  }

  private refreshVideo(): void {
    const next = this.pickVideoTrack();

    if (next === this.currentVideoTrack) {
      this.callbacks.onVideo(next !== null);
      return;
    }

    if (this.currentVideoTrack) {
      this.currentVideoTrack.detach(this.stageVideo);
      this.currentVideoTrack = null;
    }

    if (next) {
      next.attach(this.stageVideo);
      this.currentVideoTrack = next;
    }

    this.callbacks.onVideo(next !== null);
  }

  private pickVideoTrack(): Track | null {
    const local = this.room.localParticipant.getTrackPublication(
      Track.Source.ScreenShare,
    );
    if (local && !local.isMuted && local.videoTrack) {
      return local.videoTrack;
    }

    for (const participant of this.room.remoteParticipants.values()) {
      const publication = participant.getTrackPublication(
        Track.Source.ScreenShare,
      );
      if (publication && !publication.isMuted && publication.videoTrack) {
        return publication.videoTrack;
      }
    }

    return null;
  }

  private buildRoster(): RosterEntry[] {
    const entries: RosterEntry[] = [];
    const local = this.room.localParticipant;

    const add = (participant: Participant): void => {
      entries.push({
        identity: participant.identity,
        name: participant.name || participant.identity,
        role: this.roleOf(participant),
        isLocal: participant === local,
      });
    };

    add(local);
    for (const participant of this.room.remoteParticipants.values()) {
      add(participant);
    }

    return entries.sort((a, b) => {
      if (a.role !== b.role) {
        return a.role === "host" ? -1 : 1;
      }
      return a.name.localeCompare(b.name, "es");
    });
  }

  private roleOf(participant: Participant): RoomRole {
    if (participant === this.room.localParticipant) {
      return this.access.participant.role;
    }

    const metadata = participant.metadata;
    if (metadata) {
      try {
        const parsed = JSON.parse(metadata) as { role?: unknown };
        if (parsed.role === "host" || parsed.role === "viewer") {
          return parsed.role;
        }
      } catch {
        // Fall through to the default role.
      }
    }

    return "viewer";
  }

  private syncMic(publication: TrackPublication): void {
    if (publication.source === Track.Source.Microphone) {
      this.callbacks.onMic(this.room.localParticipant.isMicrophoneEnabled);
    }
  }

  private handleDisconnected(reason?: DisconnectReason): void {
    if (this.closed || this.finished) {
      return;
    }

    this.finished = true;
    this.stopPolling();
    this.cleanupMedia();
    this.callbacks.onPhase("ended");
    this.callbacks.onEnded(disconnectMessage(reason));
  }

  private startPolling(): void {
    if (this.closed) {
      return;
    }
    this.pollTimer = window.setInterval(() => {
      void this.poll();
    }, ROOM_POLL_INTERVAL);
    void this.poll();
  }

  private stopPolling(): void {
    if (this.pollTimer !== undefined) {
      window.clearInterval(this.pollTimer);
      this.pollTimer = undefined;
    }
  }

  private async poll(): Promise<void> {
    if (this.closed || this.finished) {
      return;
    }

    try {
      const room = await getRoom(
        this.apiBase,
        this.access.room.id,
        this.access.sessionToken,
        8_000,
      );
      this.callbacks.onRoomInfo(room);
      if (room.status === "ended") {
        this.finish("La sala finalizó.");
      }
    } catch (error) {
      if (
        error instanceof ApiError &&
        (error.status === 401 || error.status === 404)
      ) {
        this.finish("La sala finalizó o se revocó tu acceso.");
      }
    }
  }

  private finish(message: string): void {
    if (this.closed || this.finished) {
      return;
    }

    this.finished = true;
    this.stopPolling();
    this.cleanupMedia();
    this.callbacks.onPhase("ended");
    this.callbacks.onEnded(message);
    void this.room.disconnect();
  }

  private cleanupMedia(): void {
    if (this.currentVideoTrack) {
      this.currentVideoTrack.detach(this.stageVideo);
      this.currentVideoTrack = null;
    }
    this.stageVideo.srcObject = null;

    for (const [track, element] of this.audioElements) {
      track.detach(element);
      element.remove();
    }
    this.audioElements.clear();
  }
}

function disconnectMessage(reason?: DisconnectReason): string {
  switch (reason) {
    case DisconnectReason.ROOM_DELETED:
      return "El anfitrión finalizó la sala.";
    case DisconnectReason.PARTICIPANT_REMOVED:
      return "El anfitrión te eliminó de la sala.";
    case DisconnectReason.DUPLICATE_IDENTITY:
      return "Te conectaste a la sala desde otra ventana.";
    case DisconnectReason.SERVER_SHUTDOWN:
      return "El servidor de la sala se está reiniciando. Inténtalo de nuevo.";
    case DisconnectReason.CLIENT_INITIATED:
      return "Has salido de la sala.";
    default:
      return "La conexión con la sala terminó.";
  }
}

function isCancellation(error: unknown): boolean {
  return (
    error instanceof DOMException &&
    (error.name === "AbortError" || error.name === "NotAllowedError")
  );
}

function screenShareErrorMessage(error: unknown): string {
  if (error instanceof DOMException) {
    if (error.name === "NotAllowedError") {
      return "Selección de pantalla cancelada.";
    }
    if (error.name === "NotSupportedError") {
      return "Este navegador no permite compartir la pantalla.";
    }
  }
  return "No se pudo compartir la pantalla.";
}

function microphoneErrorMessage(error: unknown): string {
  if (error instanceof DOMException && error.name === "NotAllowedError") {
    return "Permiso de micrófono denegado. Actívalo en los ajustes del navegador.";
  }
  if (error instanceof DOMException && error.name === "NotFoundError") {
    return "No se encontró ningún micrófono.";
  }
  return "No se pudo activar el micrófono.";
}
