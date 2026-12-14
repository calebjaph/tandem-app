# TANDEM

**Watch together. Anywhere.**

Tandem is a private, native watch-party and screen-sharing app for macOS and iOS, plus a browser client for macOS, Windows, and Linux. A host shares a display or window over WebRTC; another participant joins from anywhere with a short private code.

> **Status:** functional MVP codebase. Backend integration tests and both Apple Release builds pass. The web client typechecks, builds, and passed an end-to-end browser test (create/join, screen share, chat, kick, end) against a local LiveKit stack. Mac → iOS/iPhone capture, the iOS 27 system picker, the ReplayKit extension, and TestFlight distribution still require physical devices and an Apple Developer team; see `docs/TEST_MATRIX.md` and `docs/TROUBLESHOOTING.md`. Tandem has not been published to TestFlight from this workspace.

## Reality check

Tandem transmits the video and system audio that macOS/iOS allow it to capture through public APIs.

- It does **not** bypass DRM, HDCP, or app protections. Protected video may be black or silent; Tandem explains the limitation instead of circumventing it.
- It does **not** record or store media. LiveKit relays DTLS-SRTP WebRTC media. This MVP does **not** implement an additional E2EE layer; the self-hosted SFU processes the media.
- It does **not** silently capture a screen or activate a microphone. The microphone is enabled only by an explicit in-room control or the system-audio option.
- It does **not** promise that every application's audio is capturable on iOS or in a browser.
- Browser capture uses `getDisplayMedia`. System audio is available only when the browser/OS supports it (notably Chrome/Edge on Windows for a full screen, or a tab in Chrome on macOS); Safari is limited.
- System audio is carried by the LiveKit SDK's app-audio path, mixed into a microphone track. When the user enables the optional voice microphone, their voice and system audio share that host track; viewers' voice microphones are separate tracks. See `docs/ARCHITECTURE.md`.

## Repository

```text
apps/apple/          Swift 6 + SwiftUI app, LiveKit Swift SDK 2.19.0
  Shared/            Models, networking, services, view models, UI
  macOS/             ScreenCaptureKit flow and macOS room UI
  iOS/               ScreenCaptureKit/ReplayKit flow and iOS room UI
  iOS/BroadcastExtension/  ReplayKit fallback extension
apps/web/            Vite + TypeScript browser client, LiveKit JS SDK 2.26
server/              Fastify + TypeScript room/token service, Vitest tests
infrastructure/      Docker Compose, LiveKit, Redis, optional Caddy
docs/                Architecture, setup, deployment, TestFlight, troubleshooting
```

The Xcode project is generated from `apps/apple/project.yml` with XcodeGen 2.46. The generated `Tandem.xcodeproj` is checked in so the project opens directly.

## What is implemented

- Private rooms with 8-character codes, Redis TTLs, two-participant cap, server-enforced host/viewer roles.
- Short-lived LiveKit tokens signed only on the server.
- Host-only end/kick APIs; viewer access revocation.
- macOS ScreenCaptureKit capture of displays/windows with quality selection and system-audio option.
- iOS 27 in-process ScreenCaptureKit system picker, plus a ReplayKit Broadcast Upload Extension for iOS 17–26.
- LiveKit video publication, remote rendering, H.264 preference, adaptive stream, dynacast, automatic reconnect.
- Web client: create/join rooms, screen-share hosting via `getDisplayMedia`, chat, roster, voice microphone, local volume, invite links (`?code=...`), host end/kick, session resume after refresh, and a forced-TURN diagnostic mode (`?relay=1`).
- Live data-channel chat, optional two-way voice microphones, participant roster, invite sharing (`tandem://join?code=...`), local volume/mute.
- Explicit connection/capture state, error banners, reconnect and room-ended overlays.
- Diagnostics hidden behind five taps on the version in Settings.
- Docker Compose for API, Redis, LiveKit, embedded TURN/UDP, optional Caddy HTTPS.
- Automated server tests and Swift logic tests.

## Quick start

Prerequisites: macOS with Xcode 27+, Node 24+, Docker, and XcodeGen 2.46+ (`brew install xcodegen`).

```bash
cd infrastructure
cp .env.example .env
# Edit .env: generate LIVEKIT_API_KEY, LIVEKIT_API_SECRET, REDIS_PASSWORD.
# For same-Wi-Fi device testing set LIVEKIT_PUBLIC_URL and LIVEKIT_NODE_IP to your Mac's LAN IP.
./render-config.sh
docker compose up -d --build
curl http://127.0.0.1:8080/api/health
```

Open `apps/apple/Tandem.xcodeproj`, select your team, and run `TandemMac` plus `TandemiOS` on devices. In the app, open Settings and set the server address, e.g. `http://192.168.1.20:8080` for Debug local testing, or `https://api.example.com` for production.

For the browser client, keep the backend running and start Vite (it proxies `/api` to `127.0.0.1:8080`):

```bash
cd apps/web
npm ci
npm run dev
```

Open `http://127.0.0.1:5173` in Chrome or Edge. Create a room to host from the browser, or paste an invite code (also accepted as `?code=...`). For a production build, run `npm run build`; set `VITE_DEFAULT_SERVER_URL` when the API lives on a different origin, and add that web origin to `CORS_ORIGINS` on the server. See `docs/SETUP.md` and `docs/DEPLOYMENT.md`.

The full two-device flow, signing, and network requirements are in `docs/SETUP.md`.

## Verification commands

```bash
# Server
cd server
npm install
npm run typecheck
npm test
npm run build

# Web client
cd apps/web
npm ci
npm run typecheck
npm run build

# Apple project (regenerate after adding/removing files)
cd apps/apple
xcodegen generate
xcodebuild -project Tandem.xcodeproj -scheme TandemTests -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
xcodebuild -project Tandem.xcodeproj -scheme TandemMac -configuration Release -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Tandem.xcodeproj -scheme TandemiOS -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

## Documentation

- [Architecture](docs/ARCHITECTURE.md)
- [Local setup](docs/SETUP.md)
- [Media/network diagnostics](docs/MEDIA_CONNECTIVITY.md)
- [Server deployment](docs/DEPLOYMENT.md)
- [New public-IP VPS runbook](docs/VPS_DEPLOYMENT.md)
- [TestFlight](docs/TESTFLIGHT.md)
- [Manual test matrix](docs/TEST_MATRIX.md)
- [Security and privacy model](docs/SECURITY.md)
- [Troubleshooting and known limitations](docs/TROUBLESHOOTING.md)
