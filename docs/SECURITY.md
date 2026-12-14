# Security and Privacy Model

## Trust boundaries

- **Apple clients** are untrusted from the server's perspective. Roles, room membership, and token grants are enforced by the API/LiveKit, not by hidden UI.
- **Web client** is likewise untrusted. It uses the same API and LiveKit grants, keeps its active session token in `sessionStorage` (not persistent storage), and inserts participant/chat data with `textContent`. Serve it over HTTPS in production.
- **API** is the control plane. It owns LiveKit API credentials, creates rooms, issues short-lived participant JWTs, stores temporary room records, and revokes sessions.
- **Redis** holds ephemeral room/session state and is only reachable on the internal Docker network.
- **LiveKit SFU** relays media. It is trusted infrastructure operated by the deployer. Tandem does not add an E2EE layer, so the SFU can process media in memory for forwarding.
- **Invite code** is the initial access secret for a viewer. **Session token** is a bearer credential for room actions. **LiveKit JWT** is a bearer credential for media/data access.

## Controls implemented

### Authentication and authorization

- No user accounts. A random anonymous installation ID is stored locally in UserDefaults; it is not a credential. Display names are user-chosen. Active session tokens are stored in the Keychain off the main actor. The web client stores its active room session in `sessionStorage` only for the tab's lifetime and clears it on leave/end/kick.
- Host/viewer roles are assigned at room creation/join and stored server-side.
- Room mutation endpoints require a bearer session token. The API stores only SHA-256 hashes and compares them in constant time.
- Host actions (`end`, `kick`) check the stored host role; viewer requests get 403.
- LiveKit grants are signed server-side:
  - Host: `roomJoin`, `roomAdmin`, `canPublish`, `canSubscribe`, `canPublishData`.
  - Viewer: `roomJoin`, `canSubscribe`, `canPublishData`, `canPublish` with `canPublishSources: [microphone]` only.
- Kicked/leaving sessions are removed from the room record and their LiveKit participant is removed. Ended rooms are deleted from Redis and LiveKit.

### Access and abuse resistance

- 8-character invite codes from a 32-symbol alphabet (40 bits) with an unambiguous character set.
- Join endpoint rate limited per IP (12/minute by default), plus a global limit.
- Room and code keys expire (default 6 h). LiveKit tokens expire after 2 h by default.
- Two-participant maximum by default (configurable up to 8; the UI assumes two).
- Viewer room reads omit the invite code; viewer join responses omit the invite link.
- Strict Zod validation, 16 KB body limit, strict not-found responses, and no room enumeration endpoint.
- Helmet headers, configurable CORS, proxy trust configurable (disabled by default).

### Transport and secrets

- Production requires HTTPS for the API and `wss://`/`https://` for LiveKit public URLs.
- Release Apple builds use ATS restrictions; Debug builds permit local HTTP for development only.
- Web deployments should use HTTPS. Cross-origin deployments must list the exact web origin in `CORS_ORIGINS`; never use `*` in production. The supplied web container sets a restrictive Content-Security-Policy; other static hosts should add equivalent headers.
- LiveKit API key/secret and Redis password stay in `infrastructure/.env` (git-ignored) and the generated LiveKit config (git-ignored). They are never embedded in the app.
- The API redacts authorization/cookie headers from logs and does not log request bodies.
- Redis is password-protected and not published by the supplied Compose file.
- macOS app: App Sandbox, network client + server, audio-input entitlements, and hardened runtime for distribution.
- iOS app/extension: App Groups only for the broadcast extension IPC.

### Privacy and retention

- No recording/egress is configured; Tandem does not write video or audio to disk or backend storage.
- No analytics, advertising trackers, browsing history, contacts, or account data.
- Chat exists only in memory per client, capped at 200 messages; it is not stored by the server and disappears when participants leave/end.
- Temporary server room state expires automatically.
- Screen/microphone capture requires explicit user interaction and OS authorization. Voice is off until the user taps the microphone button; screen/system audio is off until sharing starts.
- The app always displays capture state and provides stop/leave controls.

## WebRTC/LiveKit encryption

- LiveKit uses DTLS-SRTP for WebRTC transport encryption between each client and the SFU, plus HTTPS/WSS for signalling.
- Because the architecture is SFU-based, media is decrypted at the SFU to route it. This is **not** end-to-end encryption between participants unless LiveKit E2EE (insertable streams/frame encryption) is explicitly configured and verified.
- Tandem does not claim E2EE, does not implement key exchange between participants, and does not hide media from the server operator.

## Residual risks and explicit non-guarantees

- Anyone with a valid invite code can join while a slot is free; share codes only with intended participants.
- Browser clients add the usual browser risks: extensions or injected scripts in the user's browser can read what the page can read. Tandem ships no third-party scripts, but use a clean browser profile for sensitive sessions and serve the app over HTTPS.
- A viewer can always record/screenshot what is displayed on their own device. Tandem cannot prevent local capture by a recipient.
- Voice participants can be recorded by the other side; Tandem does not store audio. Use headphones to reduce echo/feedback.
- Server operators and anyone with access to the VPS/Redis/LiveKit secrets can access room metadata and media metadata. Protect the host.
- No host-session recovery after a crash; a stale room record can occupy both slots until TTL/live-room timeout.
- No webhook reconciliation with LiveKit in this MVP. Ended/kicked states are enforced through API calls; if those calls fail while LiveKit remains up, token expiry and room deletion are the backstops.
- DRM/HDCP content may be black/silent; Tandem will not bypass protections.
- Debug-only auto-join helpers are compiled out of Release. Do not ship Debug builds to external testers.
- The checked-in app icon is a placeholder; review branding/privacy materials before external TestFlight distribution.
- No security audit has been performed. Treat this MVP accordingly and commission a review before handling sensitive content at scale.

## Reporting

For a private deployment, document a security contact for your organization and a process for rotating LiveKit/Redis credentials if a compromise is suspected. Rotate the LiveKit key/secret pair, re-render the LiveKit config, restart API/LiveKit, and invalidate active rooms.
