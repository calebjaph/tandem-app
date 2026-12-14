# Troubleshooting and Known Limitations

## Build and project

### Swift Package resolution fails with “invalid archive” for LiveKitWebRTC

The WebRTC XCFramework is large (~680 MB). An interrupted download leaves a bad cache entry.

```bash
rm -rf ~/Library/Developer/Xcode/DerivedData/Tandem-*/SourcePackages
# Reopen the project or:
cd apps/apple
xcodebuild -resolvePackageDependencies -project Tandem.xcodeproj -scheme TandemiOS
```

Allow the download to finish. The pinned versions are LiveKit `2.19.0`, WebRTC `150.7871.04`, and LiveKitFFI `0.13.1`.

### `TandemTests` scheme is not configured / sources missing

`project.yml` is the source of truth. Regenerate:

```bash
cd apps/apple
xcodegen generate
```

Then run the test scheme again. Do not add source files only in Xcode without updating `project.yml`; the next generation will drop them.

### Build succeeds with `CODE_SIGNING_ALLOWED=NO` but Xcode cannot run on device

That flag is for CI compilation checks. Running on a device requires a team, signing certificates, and provisioning profiles. See `docs/TESTFLIGHT.md`.

## API and networking

### “Servidor no disponible” / offline status

- Verify the API is running: `curl http://<host>:8080/api/health`.
- Verify the app's server address in Settings.
- On a physical device, `127.0.0.1` points to the phone itself. Use the Mac's LAN IP for Debug local tests, or an HTTPS public endpoint.
- The Debug app allows HTTP; the Release app only allows local networking/HTTPS. A TestFlight build pointing to `http://192.168.x.x` will fail; use HTTPS.
- Confirm the phone and host are on the same network for LAN tests; guest Wi‑Fi may isolate clients.

### Room created but viewers cannot join / 404

- Codes are 8 characters and exclude `0`, `1`, `I`, `L`, `O`, `U`. Copy the displayed code exactly.
- The room has a TTL and a two-participant cap. `ROOM_FULL` is expected if the host + one viewer are already present (including a host record left by a crashed app until room expiry).
- After a host leaves, the room is destroyed. Create a new one.

### LiveKit connects to signalling but video never arrives

See `docs/MEDIA_CONNECTIVITY.md` for the full ICE/TURN/OPNsense runbook and the port-check script. Quick checks:

- Open the web client with `?relay=1` to force TURN. If that works, the direct UDP path or OPNsense UDP forwards are the problem; if it also fails, TURN itself is unreachable or not advertised.
- Check LiveKit logs for RTC session/ICE lines.
- Ensure UDP ports `50000–50100`, TURN relay `50101–50200`, and the configured TURN/UDP port are reachable; test from cellular, not only the LAN.
- Check `LIVEKIT_USE_EXTERNAL_IP`/`LIVEKIT_NODE_IP`. If the candidates show container/private IPs unreachable by clients, fix this and restart LiveKit. Use only one of the two settings.
- Make sure the TURN port in LiveKit (`turn.udp_port` / `TURN_UDP_PORT`) matches the OPNsense forward exactly.
- Do not assume an HTTP reverse proxy or standard Cloudflare Tunnel carries WebRTC media. Only signalling is proxied; media needs direct ports/TURN.
- For restrictive networks, verify embedded TURN/UDP is running and the configured TURN port (3478 by default, 3479 in the reference deployment) is open.

### API returns HTTP 429

Join attempts are rate limited (12/minute/IP by default) to slow invite-code guessing. Wait and retry. A third participant returns 409, not 429.

## macOS capture

### Screen recording permission

1. System Settings → Privacy & Security → Screen Recording → enable Tandem.
2. Quit and relaunch Tandem; macOS often requires a restart for a newly granted permission.
3. In the source sheet use **Solicitar permiso** or **Abrir Ajustes del Sistema**.
4. Tandem checks `CGPreflightScreenCaptureAccess`; if denied, it shows a permission gate instead of starting capture.

### No source windows appear

- The current app's own windows are intentionally excluded by the SDK to avoid recursion.
- Minimized/offscreen windows may not be listed. Open the window in Safari/Chrome first and press refresh.
- If permission was revoked, the source sheet returns to the permission state.

### Black window/DRM content

This is expected for protected players. Tandem cannot and will not bypass HDCP/DRM. Try a compatible source (for example a non-protected video page or your own content). UI/desktop content is fully capturable where macOS permits.

### No system audio from a browser

- Enable **Incluir audio del sistema** in Settings before creating the room.
- macOS/ScreenCaptureKit and the source app determine whether audio is capturable.
- The SDK requires a published microphone track to carry app audio. Grant microphone permission; Tandem sets its microphone mix to 0 and shows that the auxiliary track is published in Diagnostics.
- If permission is denied, Tandem continues with video and displays a limitation message; it does not silently enable the microphone.

### The shared window closes

The ScreenCaptureKit stream stops or tears down. Tandem's state returns to connected/waiting and an error or status message is shown. Stop sharing and pick a new source.

## iOS capture and audio

### iOS 27 ScreenCaptureKit picker does not appear

- Requires iOS 27+ and a device where the picker reports available; simulators may not support capture.
- The app must be foregrounded and the call initiated by a user gesture.
- If the user cancels, Tandem returns to connected with a cancellation message and releases the microphone carrier.

### Broadcast extension (iOS 17–26)

- Broadcast testing requires a physical device; the extension does not run in the simulator.
- Verify app group `group.com.calebbrown.tandem` on both app and extension, and matching `RTCAppGroupIdentifier`/`RTCScreenSharingExtension`.
- Ensure the extension is embedded (`Tandem.app/PlugIns/TandemBroadcast.appex`) and signed with the same team.
- Start the broadcast via the system prompt, switch to Safari, then verify the viewer receives video.
- If the host screen changes to another app and the broadcast stops, check iOS background policy and the broadcast status in Control Center.
- Use Console.app with a `LKSampleHandler` filter for extension logs.

### Video present, audio missing

Possible causes, in order of likelihood:

1. The content app does not allow audio capture (iOS restriction/DRM).
2. Microphone permission was denied; neither system audio nor voice can use the microphone track.
3. **Incluir audio del sistema** was disabled when the room was created.
4. The output is routed to a Bluetooth device with an incompatible profile; check the system audio route.
5. A system call/audio interruption is active; wait for it to end.

Tandem does not promise capture of every application's audio. The Diagnostics panel shows whether the microphone track is published and whether the system-audio carrier is active.

### Two-way voice microphone

- Voice is off by default and only activates when a participant taps the microphone button.
- The server grants viewers microphone-only publish permission. If a viewer cannot talk, verify the API was rebuilt after the voice feature and the token contains microphone-only `canPublishSources`.
- On the host, voice and system audio share one microphone track. Tapping the microphone while sharing with system audio keeps the track alive for system audio but mutes the voice input.
- Use headphones during two-way voice to avoid echo/feedback. WebRTC echo cancellation is enabled, but speaker audio can still leak.
- The output volume slider silences playback, not necessarily your outgoing microphone; use the microphone button for the mic.

### Echo or duplicated audio

Tandem keeps the microphone mix muted for system-audio-only sharing and does not capture a voice track unless the mic button is enabled. With two-way voice, use headphones; otherwise the other participant may hear an echo of their own voice or the shared content. Do not run more than one Tandem session on the same device.

## iOS background and lifecycle

iOS may stop a ScreenCaptureKit stream when Tandem is backgrounded without an appropriate background mode. Tandem declares the `audio` background mode and publishes the auxiliary audio track while sharing, but actual system-wide background capture is governed by iOS and the SDK. If the stream stops when switching apps, capture must be restarted (or use the ReplayKit fallback on pre-iOS 27 devices). Do not claim background continuity until it has been physically verified on the target iOS version.

## Deployment: `failed to bind host port 0.0.0.0:3478/udp`

Another service (often coturn) already owns the embedded TURN/UDP port. Check it:

```bash
sudo ss -lunp | grep ':3478'
sudo docker ps --format '{{.Names}} {{.Ports}}' | grep 3478
```

Choose one:

1. **Keep the existing service** and move LiveKit's embedded TURN to a free UDP port:
   ```bash
   cd infrastructure
   # in .env:
   TURN_UDP_PORT=3479
   ./render-config.sh
   docker compose up -d
   sudo ufw allow 3479/udp
   ```
   Update your cloud/provider firewall too. The TURN URI is advertised by LiveKit to clients, so no app rebuild is needed.
2. **Remove/stop the conflicting service** if it is an unused coturn instance:
   ```bash
   sudo systemctl stop coturn
   sudo systemctl disable coturn
   ```
   Then start Compose again. Do not stop a TURN service that other applications depend on.
3. Configure LiveKit to use the existing external TURN server (`rtc.turn_servers` with its shared secret) instead of the embedded TURN. This is more work and should only be done if that coturn instance is intentionally maintained.

After either change:

```bash
docker compose ps
curl http://127.0.0.1:4125/api/health
```

If the API does not start, check `docker compose logs api`; if LiveKit starts but media fails, verify the direct media ports `7881/tcp`, `50000-50100/udp`, `3478/udp` (or the chosen TURN port), and `50101-50200/udp`.

## LiveKit crash-loop: `could not resolve external IP` / `lookup stun1.l.google.com on 127.0.0.53:53`

The container cannot reach a DNS resolver for STUN external-IP discovery. This commonly happens when Docker copies a host `systemd-resolved` stub (`127.0.0.53`) into the container. Choose one:

1. **Use an explicit node IP (recommended when the host has a known public IP):**
   ```dotenv
   LIVEKIT_USE_EXTERNAL_IP=false
   LIVEKIT_NODE_IP=<PUBLIC_IP>
   ```
   Run `./render-config.sh` and `docker compose up -d`. The public IP must be assigned to the host or forwarded to it, and the media ports must be open.
2. **Give the LiveKit container working DNS:** add this to the `livekit` service in `compose.yaml`:
   ```yaml
   dns:
     - 1.1.1.1
     - 8.8.8.8
   ```
   Then `docker compose up -d`. Keep `LIVEKIT_USE_EXTERNAL_IP=true` only if the host has a public IP/port mapping; STUN discovery alone does not make a NATed host reachable.

Verify the generated config and restart:

```bash
grep -A4 '^turn:' livekit.generated.yaml
docker compose config | grep -E '3478|3479|7880|7881|50000|50100|50101|50200'
docker compose up -d
docker compose logs --tail=80 livekit
```

If `docker compose config` still shows `3478:3478/udp` after setting `TURN_UDP_PORT=3479`, the server has an old `compose.yaml`; update it so the published UDP port uses the same value as the generated LiveKit config. If the host has only a Tailscale/private IP and no public IP or port forwarding, WebRTC media cannot work through the internet; use a public VPS or a public TURN/SFU.

## Rooms and lifecycle

### Host crash leaves a room “full”

Tandem has no host-session resume or LiveKit webhook reconciliation in the MVP. The API room record remains until its TTL (default 6 h); LiveKit may close the empty media room sooner. Create a new room, or clear Redis in development:

```bash
cd infrastructure
docker compose exec redis redis-cli -a "$REDIS_PASSWORD" FLUSHDB
```

Never do this in production: it invalidates all live rooms.

### macOS connects, then immediately disconnects (`SIGNAL_SOURCE_CLOSE`, no UDP candidates)

This occurred when the sandboxed macOS target was missing `com.apple.security.network.server`. WebRTC must bind/receive UDP, not only make outbound connections. `apps/apple/macOS/TandemMac.entitlements` now includes both `com.apple.security.network.client` and `com.apple.security.network.server`. After changing entitlements, stop the app in Xcode and run it again (do not reuse the old process); otherwise the old signed process keeps its old entitlement set.

### “La sala terminó” on the viewer

The host ended/left, or the LiveKit room was deleted. Return to Home and join a new room. A kicked viewer also loses API access because their session is revoked.

### Session token/Keychain

Active session tokens are stored in the Keychain and removed on explicit leave/end. The web client keeps its active session in `sessionStorage` for the tab's lifetime. If a test is stuck after a crash, relaunching returns Home; the room expires server-side. There is no in-app “resume last room” feature in the Apple clients yet; the web client resumes only across a refresh.

### Token expiry after very long sessions

LiveKit tokens default to 2 hours. An established connection can continue past expiry, but a forced full reconnect after expiry fails. Re-create/join a room. Do not increase token TTLs without reviewing security.

## Web client

### “Servicio sin conexión” in the browser

- Open **Ajustes** and confirm the server address. In development the default uses Vite's `/api` proxy, so the API must be on `127.0.0.1:8080`; for another host use `http://<LAN_IP>:8080` or the public HTTPS URL.
- If the web app and API are on different origins, add the exact web origin to `CORS_ORIGINS` and restart the API. Check the browser console for CORS errors.
- An HTTPS page cannot call an `http://` API (mixed content). Use HTTPS for both in production.
- The browser must also be able to reach the `LIVEKIT_PUBLIC_URL` returned by the API (`ws://` locally, `wss://` in production).

### Screen share fails or has no audio

- Use the browser picker to choose a screen/window/tab and accept the capture prompt. Cancelling shows a non-fatal notice.
- On macOS, the browser itself needs Screen Recording permission (System Settings → Privacy & Security → Screen Recording).
- System audio support is browser/OS-dependent: Chrome/Edge on Windows can capture a full screen's audio; Chrome on macOS usually offers tab audio only; Safari/Firefox may capture no audio. Tandem retries video-only and shows a notice when audio is unavailable.
- Some protected/DRM content is black or silent by design; Tandem does not bypass it.
- A page must stay open and visible to keep capturing.

### No sound from the room

- Browsers may block autoplay. Click the **Activar audio** banner, or interact with the page once.
- Check the volume slider and the page/tab mute state in the OS mixer.

### Invite link does not open the right room

- Web invites use `?code=XXXXXXXX` on the web origin. If links point at `tandem://join`, update `PUBLIC_APP_URL` to the web URL and restart the API. Web hosts generate their own browser links regardless.
- Expired, ended, or full rooms show a clear error at join time.

## Privacy/security reminders

- Tandem does not record media; LiveKit egress/recording is not enabled.
- Tandem does not implement additional E2EE. The self-hosted SFU processes decrypted media. Do not describe it as end-to-end encrypted.
- Do not log session tokens, invite codes, or API secrets. The server redacts authorization headers.
- Keep `.env`, `livekit.generated.yaml`, signing certificates, and provisioning profiles out of Git.
- Remove the Debug ATS exception before shipping; Release already uses the strict Info plist.

## Known limitations (explicit)

- Physical capture/audio/TestFlight tests were not run in this workspace; see `docs/TEST_MATRIX.md`.
- The web client was verified in headless Chrome; cross-browser styling, Safari/Firefox capture, and Windows system audio still need physical checks.
- macOS source selection is Tandem's native ScreenCaptureKit-backed list, not Apple's system content-sharing picker.
- System audio depends on the SDK's app-audio/microphone mixing path; a separate system-audio track is future work.
- No host-session resume after a crash; room records expire by TTL.
- No E2EE, recording, accounts, public rooms, or more than two participants.
- No guaranteed sub-second end-to-end latency; WebRTC adapts to network conditions.
- Single-node deployment; no multi-region or high-availability LiveKit.
- No universal DRM/Netflix/Disney+/Prime capture promise.
