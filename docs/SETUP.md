# Local Setup

This guide gets Tandem running on a Mac plus one or two physical devices. The server and both Apple targets were verified to build in this workspace; physical capture/TestFlight checks are listed in `docs/TEST_MATRIX.md`.

## 1. Prerequisites

- macOS with Xcode 27+ and the iOS SDK.
- XcodeGen 2.46+: `brew install xcodegen`.
- Node.js 24 LTS and npm.
- Docker Desktop or Docker Engine with Compose v2.
- A Mac on the same network as the devices for the initial test (internet testing uses the same steps with public DNS/HTTPS).

## 2. Configure and start the backend

```bash
cd infrastructure
cp .env.example .env
```

Generate secrets (do not use the example values):

```bash
openssl rand -hex 16   # LIVEKIT_API_KEY
openssl rand -hex 48   # LIVEKIT_API_SECRET
openssl rand -hex 24   # REDIS_PASSWORD
```

Find your Mac's LAN IP:

```bash
ipconfig getifaddr en0
```

Edit `infrastructure/.env` for same-network testing:

```dotenv
NODE_ENV=development
LIVEKIT_API_KEY=<generated>
LIVEKIT_API_SECRET=<generated>
REDIS_PASSWORD=<generated>
LIVEKIT_PUBLIC_URL=ws://<MAC_LAN_IP>:7880
LIVEKIT_USE_EXTERNAL_IP=false
LIVEKIT_NODE_IP=<MAC_LAN_IP>
PUBLIC_APP_URL=tandem://join
API_BIND_ADDRESS=0.0.0.0
```

Generate the LiveKit config and start everything:

```bash
./render-config.sh
docker compose up -d --build
curl http://127.0.0.1:8080/api/health
```

Expected health response: `status: ok` and `livekit: ok`. Useful commands:

```bash
docker compose logs -f api
docker compose logs -f livekit
docker compose ps
```

`infrastructure/.env` and `infrastructure/livekit.generated.yaml` are git-ignored and contain secrets. Never commit them.

## 3. Prepare the Xcode project

```bash
cd apps/apple
xcodegen generate
open Tandem.xcodeproj
```

In Xcode:

1. The project already has Team `SQ6Q7KU8F5` and the iOS bundle IDs `com.calebbrown.tandem` / `com.calebbrown.tandem.broadcast`.
2. Open Signing & Capabilities for `TandemiOS` and confirm Automatically manage signing and the App Group `group.com.calebbrown.tandem` are selected. Xcode automatic signing registered this group for the current team; if you use another team, register it in the Developer portal and assign it to both App IDs.
3. Repeat the team/signing check for `TandemBroadcast` and `TandemMac`.
4. For a physical iPhone, enable Developer Mode (iOS Settings → Privacy & Security → Developer Mode), trust the Mac, unlock the phone, select it as the run destination, and run the `TandemiOS` scheme.
5. To test iPhone ↔ Mac on the same Wi-Fi, keep the backend configured with `LIVEKIT_PUBLIC_URL=ws://<MAC_LAN_IP>:7880` and `LIVEKIT_NODE_IP=<MAC_LAN_IP>`, and set the iPhone's Debug server to `http://<MAC_LAN_IP>:8080`. The Debug plists are currently set to the workspace LAN URL used during setup; change them if your IP changes.
6. Release/TestFlight builds do not allow arbitrary HTTP. Use a public HTTPS/WSS deployment before uploading, or set the Release server URL to that deployment.

The Debug build uses `Info-Debug.plist`, which permits local HTTP (`NSAllowsArbitraryLoads`) for development. The Release build only permits local networking; use HTTPS/WSS for TestFlight and production. Do not ship the Debug ATS exception.

On macOS, the app is sandboxed with network client, network server, and audio-input entitlements. Screen Recording is a macOS TCC permission, not a sandbox entitlement.

## 4. Point the apps at the backend

On launch, open the gear icon → Settings → **Servidor**:

- iOS Simulator: `http://127.0.0.1:8080`
- Mac and physical devices on the same LAN: `http://<MAC_LAN_IP>:8080`
- Production/TestFlight: `https://tandem.browncorps.com` with `LIVEKIT_PUBLIC_URL=wss://tandem.browncorps.com/livekit`
- Web client: set the same address under **Ajustes → Dirección del servidor** if it does not use the Vite proxy. Leave it empty for a same-origin deployment.

Use the **Probar conexión** button. The Home status dot must read “Servicio disponible”.

## 5. Web client (viewer or browser host)

The browser client lives in `apps/web` and uses the same API and LiveKit deployment. In development, Vite proxies `/api` to `http://127.0.0.1:8080`, so no CORS configuration is needed:

```bash
cd apps/web
npm ci
npm run dev
```

Open `http://127.0.0.1:5173` in Chrome or Edge.

1. Create a room to host from the browser, or paste an invite code (also accepted directly as `?code=...`).
2. To host, press **Compartir pantalla** and choose a screen, window, or tab in the browser picker. System audio depends on the browser/OS; if it is unavailable, sharing continues as video-only with a notice.
3. The room is interoperable with the Apple clients: a web viewer can watch a Mac/iOS host, and a Mac/iOS viewer can watch a web host. Chat, voice, kick, and room ending work across clients.
4. The active session is kept in `sessionStorage` so a refresh can resume the room; it is cleared on leave, end, or kick.
5. For restrictive networks, append `?relay=1` to force TURN (`rtcConfig.iceTransportPolicy = "relay"`). The room shows a **TURN forzado** pill. Use `?relay=0` to override, or build with `VITE_FORCE_RELAY=true`. See `docs/MEDIA_CONNECTIVITY.md` if media never connects.

For a production build:

```bash
cd apps/web
VITE_DEFAULT_SERVER_URL=https://tandem.browncorps.com npm run build
# Serve dist/ on the web origin.
```

Set `CORS_ORIGINS` only when the web origin differs from the API origin. See `docs/DEPLOYMENT.md`.

## 6. First two-device test

1. Start Tandem on the Mac. Press **Crear sala**.
2. Choose **Transmitir**, create the room, and copy the invite code.
3. The source picker opens. Grant macOS Screen Recording permission if needed, then choose a display or a Safari/Chrome window.
4. On the iPhone, press **Unirse a sala**, enter the code and a name. Alternatively, open the invite link in a browser on Windows/macOS to join from the web client.
5. The iPhone or browser should display the shared screen. On the Mac, the live badge turns green and viewer count shows the participant.
6. Test chat, volume/mute, invitation sharing, and **Detener transmisión**.
7. Press **Finalizar** on the host; all clients should return to Home and the room should be destroyed.

The same flow works with iPhone as host (iOS 27+ system picker, or ReplayKit broadcast on earlier iOS). For older iOS, enable the broadcast extension and start the system broadcast when prompted; switch to Safari after it starts. A browser host can also share its screen with the native apps.

## 7. Build and test commands

```bash
# Server
cd server
npm ci
npm run typecheck
npm test
npm run build

# Web client
cd apps/web
npm ci
npm run typecheck
npm run build

# Swift logic tests (standalone macOS test target)
cd apps/apple
xcodebuild -project Tandem.xcodeproj -scheme TandemTests -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test

# Release compilation checks (no signing)
xcodebuild -project Tandem.xcodeproj -scheme TandemMac -configuration Release -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Tandem.xcodeproj -scheme TandemiOS -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

`xcodegen generate` is required after adding/removing source files or changing `project.yml`. The generated project is committed for convenience; `project.yml` is the source of truth.

## 8. Debug-only test helpers

Debug builds accept simulator/process environment variables (never compiled into Release):

- `TANDEM_DEBUG_JOIN_CODE=<8-char-code>` auto-joins a room as viewer on launch.
- `TANDEM_DEBUG_CREATE_ROOM=1` creates a host room and opens the share introduction automatically.

Example:

```bash
SIMCTL_CHILD_TANDEM_DEBUG_JOIN_CODE=ABCD2345 \
  xcrun simctl launch <device-id> com.calebbrown.tandem
```

## 9. iOS broadcast extension notes

- Extension bundle: `com.calebbrown.tandem.broadcast`.
- App Group: `group.com.calebbrown.tandem`.
- Info keys on both targets: `RTCAppGroupIdentifier`, `RTCScreenSharingExtension`.
- Extension principal class: `$(PRODUCT_MODULE_NAME).SampleHandler` in `iOS/BroadcastExtension/Info.plist`.
- Broadcast testing only works on a physical device; simulators do not run ReplayKit broadcast extensions.

For signing/provisioning/TestFlight, continue with `docs/TESTFLIGHT.md`.
