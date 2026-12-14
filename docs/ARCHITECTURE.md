# Tandem Architecture

## 1. System overview

```text
┌──────────────────┐        HTTPS/JSON         ┌───────────────────┐
│  Tandem (macOS)  │ ────────────────────────► │  Fastify API      │
│                  │ ◄──── room + JWT ──────── │  sessions/Redis   │
│  ScreenCaptureKit│                           └─────────┬─────────┘
│  LiveKit SDK     │                                     │ signed LiveKit JWT
└────────┬─────────┘                                     │
         │ WebRTC (DTLS-SRTP, UDP/TCP/TURN)               │
         ▼                                               ▼
┌───────────────────────────────────────────────────────────────┐
│                Self-hosted LiveKit SFU (single node)          │
│                Redis (rooms/routing)                          │
└───────────────────────────────────────────────────────────────┘
         ▲
         │ WebRTC
┌────────┴─────────┐
│  Tandem (iOS)    │
│  ScreenCaptureKit│
│  or ReplayKit    │
└──────────────────┘

┌──────────────────┐
│  Tandem Web      │  Vite + TypeScript, livekit-client
│  getDisplayMedia │  macOS / Windows / Linux browser
└──────────────────┘
```

The web client uses the same API and LiveKit tokens as the Apple clients. A browser participant can join a native-hosted room as a viewer, and a browser host can be watched from macOS/iOS.

The API is a control plane only. It never receives video, audio, chat content, or screen frames. Redis stores temporary room/session state. LiveKit relays media between the two participants.

## 2. Client architecture (Swift 6 / SwiftUI)

Layers:

- **Design system / components**: monochrome theme, buttons, fields, banners, video stage, chat.
- **Models**: Codable API payloads, `SessionState`, chat envelope, stats.
- **Networking**: `APIClient` (URLSession), `RoomAPIService` (room API).
- **Services**:
  - `IdentityService`: persistent anonymous installation ID in UserDefaults and local guest name. It is not a credential.
  - `KeychainStore` / `SessionCredentialStore`: active room session tokens, written off the main actor so a blocked Keychain never stalls the UI. The active session also keeps its token in memory.
  - `PermissionService`: microphone via `AVAudioApplication`, screen TCC via CoreGraphics on macOS.
  - `RoomDelegateProxy`: bridges LiveKit delegate callbacks onto the main actor.
  - macOS `MacScreenCaptureController`; iOS `IOSScreenCaptureController`.
- **View models** (`@MainActor @Observable`): `CreateRoomViewModel`, `JoinRoomViewModel`, `RoomViewModel`, plus app-level `AppModel`.
- **Views**: shared Home/Create/Join/Settings/Diagnostics; platform room layouts.

`RoomViewModel` owns the LiveKit `Room`, screen-share publication, chat, roster, connection state, volume, diagnostics, and cleanup. It is the single source of truth for the room UI.

### Web client (`apps/web`)

- Vite 8 + TypeScript 6 single-page app, no UI framework; `livekit-client` 2.26.
- `APIClient` mirrors the native networking layer: create/join/read/leave/end/kick with `Authorization: Bearer <sessionToken>`. The server URL defaults to the same origin in production and to the Vite `/api` proxy in development; it can be overridden in Settings or at build time with `VITE_DEFAULT_SERVER_URL`.
- Settings (display name, server URL) live in `localStorage`. The active room session, including the short-lived session token, lives in `sessionStorage` so a page refresh can resume the room; it is cleared on leave, kick, or room end. This is a different tradeoff from the Apple clients' Keychain storage and is documented in `docs/SECURITY.md`.
- Deep links use `?code=ABCD-2345` instead of the `tandem://` scheme. The join dialog prefills the code; the host's invite dialog builds a web URL for the current deployment.
- `RoomController` shares the same LiveKit grants as the native clients. It publishes a microphone track (`setMicrophoneEnabled`), renders remote screen-share video, attaches remote audio tracks to hidden media elements, and applies the local volume slider to those elements.
- The web client can force TURN for diagnostics or restrictive networks. `?relay=1` (or `?turn=1`, or `VITE_FORCE_RELAY=true` at build time) passes `rtcConfig: { iceTransportPolicy: "relay" }` to `room.connect()`. TURN servers come from the LiveKit join response; if none are advertised, the relay attempt fails. See `docs/MEDIA_CONNECTIVITY.md`.
- Chat is interoperable with the Swift clients: reliable LiveKit data packets on topic `tandem.chat` carrying `{ id, senderName, text, sentAt }` with an ISO-8601 timestamp and a 500-character limit.
- Host roles come from the signed LiveKit token metadata (`{"role":"host"|"viewer"}`). The web host can end the room and kick viewers through the API; all participants poll `GET /api/rooms/:id` every 12 seconds to detect ended/revoked sessions in addition to LiveKit's disconnect events.
- No React or component library is used; the UI is rendered with small DOM helpers, and user-provided text is inserted with `textContent`.

### Session state

```swift
enum SessionState {
    case idle, creating, connecting, connected, broadcasting, reconnecting, disconnected, failed(String)
}
```

`RoomViewModel` maps LiveKit connection-state and reconnect callbacks onto these states. UI shows connecting, reconnecting, failure, room-ended, and broadcast-waiting states explicitly. `RoomViewModel.leave()` ends a host room, leaves a viewer room, stops capture/microphone, disconnects LiveKit, clears the keychain session, and returns to Home.

## 3. Backend

Fastify 5, TypeScript 6, Node 24, Zod validation, Redis 7 (ioredis), LiveKit server SDK 2.19.x.

### Endpoints

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| POST | `/api/rooms` | none, rate limited | Create private room, host session, LiveKit token |
| POST | `/api/rooms/join` | invite code, rate limited 12/min/IP | Join as viewer, LiveKit token |
| GET | `/api/rooms/:id` | bearer session | Room state visible to a participant |
| POST | `/api/rooms/:id/leave` | bearer session | Leave; host leave ends room |
| POST | `/api/rooms/:id/end` | host session | Destroy room and LiveKit room |
| POST | `/api/rooms/:id/kick` | host session | Revoke/kick a viewer |
| GET | `/api/health` | none | API, Redis, LiveKit health |

Responses use `{ error: { code, message, details? } }` for failures.

### Room/session model

Redis keys (not exposed publicly):

- `tandem:room:<uuid>` → JSON room record (`participants[]`, host identity, expiry, max participants).
- `tandem:code:<code>` → room UUID.
- `tandem:room:<uuid>:lock` → short-lived mutation lock.

Mutations (`join`, `leave`, `kick`, `delete`) take a Redis lock and rewrite the JSON room. Room and code keys carry the room TTL (default 6 hours). Session tokens are random 32-byte values; only their SHA-256 hashes are stored in the room record.

LiveKit room name = internal room UUID. LiveKit identities are random per session (`host_…`, `viewer_…`). Hosts get `roomAdmin` and can publish screen share, system audio, and microphone. Viewers get `canPublish: true` with `canPublishSources: [microphone]`: they can talk but cannot publish camera or screen share. Both can subscribe and publish data (chat). The signed JWT is enforced by LiveKit, so a modified client cannot exceed those grants.

### Security controls

- Secrets only on the server/infrastructure env; no LiveKit secret or private key in the app.
- Short-lived participant JWTs (default 2 hours) and room TTL (default 6 hours).
- 8 characters from a 32-symbol ambiguity-free alphabet (40 bits) plus join rate limiting.
- Invite code hidden from viewer room reads; viewer join responses omit the invite link.
- Host-only end/kick enforced by stored roles, not by hiding UI.
- Strict Zod schemas, 16 KB request limit, Helmet headers, configurable CORS.
- API logs redact authorization/cookies; request bodies and secrets are not logged.
- Redis is never published by Compose; it uses a password on the internal network.
- Production config rejects placeholder LiveKit credentials and non-TLS public LiveKit URLs.

## 4. Media and capture

### macOS

- LiveKit `MacOSScreenCapturer` enumerates `SCShareableContent` displays and windows.
- Tandem presents its own native source sheet (display/window list); macOS TCC prompts for Screen Recording.
- `LocalVideoTrack.createMacOSScreenShareTrack` → `LocalParticipant.publish(videoTrack:)`.
- ScreenCaptureKit audio is enabled through `ScreenShareCaptureOptions(appAudio:)` when the user includes system audio.
- Quality: 720p or 1080p target, 30 FPS, H.264 preferred, hardware encoding via WebRTC, `adaptiveStream`/`dynacast` enabled. Screen-share simulcast is disabled; WebRTC bandwidth adaptation still adjusts encoding.

The LiveKit macOS capturer consumes enumerated `MacOSDisplay`/`MacOSWindow` sources, not an `SCContentSharingPicker` filter. Tandem therefore uses a native source picker backed by ScreenCaptureKit enumeration. See “Known limitations”.

### iOS 27+

- LiveKit's `IOSScreenCapturer` presents `SCContentSharingPicker` and starts an in-process `SCStream` after the user chooses content.
- No broadcast extension or app group is needed on iOS 27 for this path.
- Requires user interaction; cancel is mapped to a non-fatal cancellation state.

### iOS 17–26 fallback

- `TandemBroadcast` Broadcast Upload Extension with `LKSampleHandler`.
- App group `group.com.calebbrown.tandem`; extension bundle `com.calebbrown.tandem.broadcast`.
- `LiveKit` automatically publishes the broadcast track when the extension starts.
- The extension target is embedded in the iOS app and configured via `RTCAppGroupIdentifier` / `RTCScreenSharingExtension`.

### Web (browser host and viewer)

- Screen capture uses `navigator.mediaDevices.getDisplayMedia` through LiveKit's `setScreenShareEnabled(true, { audio: true })`. The browser's own picker chooses a tab, window, or screen; Tandem cannot enumerate sources or preselect a window like ScreenCaptureKit.
- If audio capture is rejected or unsupported, the client retries video-only and tells the user that system audio is unavailable. Audio availability depends on browser/OS: Chrome/Edge on Windows can include full-screen audio, Chrome on macOS usually offers tab audio only, and Safari is limited.
- Capture stops when sharing is stopped, the tab is closed, or the browser revokes it. The page must stay open; browsers do not continue screen capture in the background.
- WebRTC needs the LiveKit URL returned by the API (`ws://` or `wss://`) to be reachable from the browser, including UDP/TURN per the server configuration. A normal HTTP reverse proxy in front of the web app does not proxy media.

### Audio and voice path (important)

The LiveKit Swift SDK's system/app-audio path mixes captured app audio into the local participant's microphone track. Tandem manages this carefully:

1. The screen-share audio carrier uses the microphone track with microphone input muted (`mixer.micVolume = 0`) unless the user enables voice.
2. The in-room microphone button lets either participant publish their microphone. Viewers receive a microphone-only LiveKit grant; they cannot publish screen/video.
3. On the host, optional voice and system audio are mixed into the same microphone track. On the viewer, the microphone is a separate voice track.
4. When voice is disabled while system audio is active, the track stays published but the microphone mix is zero; system audio continues. When neither is needed, the track is unpublished.
5. Microphone and system-audio state are reconciled on start/stop sharing, reconnect, and leave. The microphone is never activated silently.

Remote voice and screen audio are played by LiveKit's audio engine. The in-room volume slider controls the mixer output volume; mute is implemented as volume 0. Audio routes, interruptions, and Bluetooth are managed by the SDK/AVAudioSession on iOS. Echo cancellation is provided by the SDK/WebRTC, but headphones are strongly recommended when two people talk while system audio is playing.

### Chat and invites

- Chat uses LiveKit reliable data packets on topic `tandem.chat`, JSON `ChatEnvelope`, limited to 500 characters and 200 in-memory messages. No chat history is persisted.
- Invite links use the `tandem://join?code=…` custom URL scheme; the API returns the link only to the host.

## 5. Reconnection and cleanup

- LiveKit reconnects automatically; `RoomViewModel` shows `reconnecting` and returns to `connected`/`broadcasting`.
- If the host deletes the LiveKit room, the viewer sees a room-ended state with a return-to-home action.
- Stopping a share unpublishes the track and stops capture (`stopLocalTrackOnUnpublish`), stops the auxiliary microphone track, and resets mixer volumes.
- Leaving/disconnecting stops stats polling, capture, microphone, LiveKit media, and removes the keychain session token.
- No recording/egress is configured on LiveKit; no media is written to disk by Tandem.

Token expiry is intentionally short. A session connected for longer than the token TTL can keep running, but a full reconnect after expiry requires creating/joining a new session. There is no token-refresh endpoint in this MVP.

## 6. Known architecture limits

- Single-node LiveKit/Redis deployment; the compose file is not a multi-region setup.
- No additional E2EE; trust is in the self-hosted SFU and WebRTC transport encryption. Tandem does not claim E2EE.
- No host-session resume after a crash. The room stays until its TTL/LiveKit empty timeout; the API does not yet reconcile LiveKit webhooks.
- No screen-capture of protected/DRM content.
- macOS uses enumerated ScreenCaptureKit sources rather than Apple's content-sharing picker because the public LiveKit macOS capturer does not accept a picker-filtered stream. The capture itself is still ScreenCaptureKit and requires explicit TCC permission.
- iOS system-wide background capture depends on iOS background policy; Tandem declares the `audio` background mode and the SDK may stop a stream when background capture is not permitted.
- No camera. Optional voice microphones are implemented; host voice and system audio share one microphone track due to the current SDK mixing path.
- Echo behavior depends on device audio routing; headphones are recommended for two-way voice while system audio plays.
- Browser capture is limited to `getDisplayMedia`: the user must pick a source each time, system audio is browser/OS-dependent, and protected content may be black or silent. The web client also keeps the session token in `sessionStorage` rather than the Keychain.
- The web client has no diagnostics panel or camera preview; its UI is optimized for a two-participant room, matching the MVP cap.

## 7. Verified versions

| Component | Version |
| --- | --- |
| Xcode / SDKs | 27.2 (Swift 6.4.2) |
| Deployment targets | macOS 15.0, iOS 17.0 |
| LiveKit Swift SDK | 2.19.0 |
| LiveKit JS SDK | 2.26.x |
| Vite | 8.4.x |
| LiveKit server | 1.13.11 |
| Node.js | 24 (LTS) |
| Fastify | 5.12.x |
| TypeScript | 6.0.x |
| Redis | 7.4-alpine |
| Docker Compose | v2+ |
