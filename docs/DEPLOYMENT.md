# Server Deployment

This document describes a single-node Ubuntu deployment with Docker Compose, LiveKit, Redis, and optional Caddy HTTPS. The compose stack was exercised locally with Docker in this workspace; a public VPS deployment has not been performed here. Treat this as an operator runbook, not a claim that a server is already live.

## 1. Host requirements

- Ubuntu 24.04 LTS (or a similar current Linux), 2 vCPU / 2 GB RAM minimum.
- Docker Engine + Compose v2.
- Public IPv4 address (or a NAT that forwards the required UDP/TCP ports).
- DNS records:
  - `tandem.browncorps.com` → Apache/API and LiveKit signalling at `/livekit`.
  - No second subdomain is required for the recommended Apache path-based setup.
- Ports reachable from the internet:
  - `80/tcp`, `443/tcp` (Apache/Caddy + TLS)
  - `7881/tcp` (LiveKit ICE/TCP fallback)
  - `50000–50100/udp` (LiveKit RTC)
  - `3478/udp` (embedded TURN/UDP)
  - `50101–50200/udp` (embedded TURN relay range)
- Do **not** publish Redis. Do not rely on a normal HTTP reverse proxy or Cloudflare Tunnel to carry WebRTC UDP media; it only proxies signalling. Media must reach the LiveKit node directly.

## 2. Configure production values

```bash
git clone <your-repository> tandem
cd tandem/infrastructure
cp .env.production.example .env
chmod 600 .env
```

Generate secrets:

```bash
openssl rand -hex 16   # LIVEKIT_API_KEY
openssl rand -hex 48   # LIVEKIT_API_SECRET
openssl rand -hex 24   # REDIS_PASSWORD
```

Production `.env` example:

```dotenv
NODE_ENV=production
LIVEKIT_API_KEY=<generated>
LIVEKIT_API_SECRET=<generated>
REDIS_PASSWORD=<generated>

LIVEKIT_PUBLIC_URL=wss://tandem.browncorps.com/livekit
LIVEKIT_USE_EXTERNAL_IP=true
LIVEKIT_NODE_IP=

PUBLIC_APP_URL=tandem://join
CORS_ORIGINS=
MAX_PARTICIPANTS=2
ROOM_TTL_SECONDS=21600
TRUST_PROXY=true
LOG_LEVEL=info
API_BIND_ADDRESS=127.0.0.1
API_PORT=4125
LIVEKIT_SIGNAL_BIND=127.0.0.1
```

Notes:

- Set exactly one of `LIVEKIT_USE_EXTERNAL_IP=true` or `LIVEKIT_NODE_IP=<public/LAN IP>`. The render script rejects both. Use `use_external_ip` on a normal cloud VPS with a public IP; use `node_ip` when the public address is mapped ahead of the container.
- `API_BIND_ADDRESS=127.0.0.1` prevents direct public access to the API when Apache/Caddy is in use. Apache reaches `127.0.0.1:4125` on the host; Caddy reaches `api:8080` over the Compose network.
- `NODE_ENV=production` makes the API reject placeholder credentials and non-`wss://`/`https://` LiveKit public URLs.
- Do not set `CORS_ORIGINS=*`. Native apps do not need CORS; add explicit origins only if a web client is added later.

Render the LiveKit config:

```bash
./render-config.sh
```

This writes `livekit.generated.yaml` (mode 0600, git-ignored), substituting API credentials and Redis password. Re-run it after changing `.env`, then restart LiveKit.

## 3. Firewall

With UFW:

```bash
sudo ufw allow 22/tcp
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw allow 7881/tcp
sudo ufw allow 50000:50100/udp
sudo ufw allow 3478/udp
sudo ufw allow 50101:50200/udp
sudo ufw enable
```

Leave `7880/tcp` closed externally when using Apache/Caddy. Apache proxies `wss://tandem.browncorps.com/livekit` to `127.0.0.1:7880` on the host. If you skip the proxy for a private test, publish/allow 7880 and set `LIVEKIT_PUBLIC_URL=ws://<host>:7880` (do not use that for production).

If the provider has its own firewall/security group, open the same ports there too. LiveKit's own documentation recommends checking that inbound UDP is not blocked.

## 4. Start with Apache in front

The current intended deployment is:

- `https://tandem.browncorps.com` → Apache → `http://127.0.0.1:4125` (Tandem API).
- `wss://tandem.browncorps.com/livekit` → Apache → `http://127.0.0.1:7880` (LiveKit signalling).
- WebRTC media goes directly to the host's public IP on `7881/tcp` and the UDP ranges; Apache does not proxy media. This avoids needing a second subdomain.

Copy `infrastructure/.env.production.example` to `infrastructure/.env` (or use it as the template), fill the generated secrets, render LiveKit, then start:

```bash
./render-config.sh
docker compose up -d --build
```

The API is now published only on loopback port `4125`; LiveKit signalling is published only on loopback port `7880`. Copy/edit the Apache examples:

```bash
sudo cp infrastructure/apache/tandem-api.conf /etc/apache2/sites-available/
sudo cp infrastructure/apache/livekit.conf /etc/apache2/sites-available/
sudo a2enmod proxy proxy_http proxy_wstunnel ssl rewrite headers remoteip
sudo a2ensite tandem-api livekit
# Edit certificate paths and Cloudflare remote-IP settings first.
sudo apachectl configtest
sudo systemctl reload apache2
```

Health check through Apache:

```bash
curl https://tandem.browncorps.com/api/health
curl -I https://tandem.browncorps.com/livekit/
```

Expected API health: `status: ok` with Redis and LiveKit healthy. A `degraded` response means API/Redis is up but LiveKit is not.

### Cloudflare constraints

`tandem.browncorps.com` currently resolves to Cloudflare. That is fine for the HTTPS API and WSS signalling, but:

- Cloudflare does not proxy WebRTC UDP media. Keep `7881/tcp`, `50000-50100/udp`, `3478/udp`, and `50101-50200/udp` open directly to the LiveKit host/public IP.
- No second subdomain is required with the recommended `/livekit` path. Cloudflare WebSocket support on `tandem.browncorps.com` is sufficient for signalling; media still needs the direct ports. If you prefer a separate hostname, `infrastructure/apache/livekit.conf` remains available as an alternative.
- If the origin is reachable only through a Cloudflare Tunnel and has no public IP/ports, LiveKit media will not work. Use a host with a public IP/port mapping or LiveKit Cloud.
- When Cloudflare proxies the API, configure `mod_remoteip` with `CF-Connecting-IP` and Cloudflare's current IP ranges so the API rate limiter sees real client IPs.
- If `https://tandem.browncorps.com/api/health` returns HTTP 502, Cloudflare cannot reach the origin: verify Apache, the certificate, the origin address, and Cloudflare SSL mode (Full/Full strict).

The app uses `https://tandem.browncorps.com` as its API base URL. The API returns `wss://tandem.browncorps.com/livekit` as the LiveKit URL; the Swift SDK appends `/rtc/v1`, and Apache strips `/livekit` before forwarding to LiveKit. Release/TestFlight builds use the production API by default; Debug builds can still point at the LAN address.

### Optional Caddy alternative

If you prefer Caddy instead of Apache, use the optional compose profile and set `LIVEKIT_DOMAIN`/`TANDEM_API_DOMAIN`:

```bash
docker compose --profile proxy up -d --build
```

Do not run Caddy and Apache on the same host ports. Caddy also only proxies signalling; WebRTC media still needs direct ports.

## 5. Verify from outside the network

1. From a phone on cellular data, open the app and configure `https://api.example.com`.
2. Confirm the Home status reads “Servicio disponible”.
3. Create a room and join from another network.
4. Watch the host's share. If signalling works but media never connects, inspect UDP/TURN reachability and LiveKit logs.
5. Test stopping and ending the room; then confirm the Redis key/room is gone or expires.

LiveKit logs should show participant sessions and ICE connectivity. If candidates only contain container IPs, fix `LIVEKIT_USE_EXTERNAL_IP`/`LIVEKIT_NODE_IP` and restart LiveKit.

## 6. TURN and restrictive networks

The stack enables LiveKit's embedded TURN/UDP on `3478` with a relay range (`50101–50200/udp`). This covers networks that block direct UDP without requiring a separate coturn deployment.

TURN/TLS (best for corporate firewalls) needs TLS certificates and a listener on port 443. That conflicts with Caddy's HTTPS listener unless you use a separate public IP/L4 load balancer or another port that clients are willing to reach. If you need it, follow LiveKit's official TURN/TLS guide and add:

```yaml
turn:
  enabled: true
  tls_port: 443
  domain: turn.example.com
  cert_file: /path/turn.crt
  key_file: /path/turn.key
```

Then mount the certificate files into the LiveKit container and open the corresponding port. Do not expose Redis while changing networking.

## 7. Operations

Useful commands:

```bash
docker compose ps
docker compose up -d --build          # apply code/config changes
docker compose restart livekit        # after render-config.sh
docker compose logs -f --tail=200 api livekit
docker compose exec redis redis-cli -a "$REDIS_PASSWORD" PING
```

- Redis is ephemeral room state; do not back it up as user data. Restarting Redis invalidates live rooms.
- Caddy certificates live in the `caddy-data` volume.
- Rotate LiveKit API keys by updating `.env`, re-rendering, and restarting the API and LiveKit together. Existing tokens remain valid until expiry; create new rooms for the new key.
- Keep the LiveKit image version pinned (`v1.13.11` in `compose.yaml`). Test upgrades in staging before production.
- Set the host firewall and provider firewall; do not expose the API or Redis unnecessarily.
- The API logs do not include request bodies or session tokens; do not add them.

## 8. Known deployment limits

- Single LiveKit node; no multi-region or load-balanced SFU.
- No LiveKit webhook reconciliation: if a host app crashes without leaving, the room record remains until TTL (6 h) even though LiveKit's empty-room timeout may close the media room. This is a known MVP limitation.
- A normal HTTP proxy/Cloudflare Tunnel does not carry the UDP/TCP WebRTC media required by LiveKit. Use direct ports and, if needed, TURN.
- No E2EE beyond WebRTC DTLS-SRTP; the self-hosted SFU is trusted infrastructure.
- No recording/egress.

See `docs/TESTFLIGHT.md` for Apple distribution and `docs/TROUBLESHOOTING.md` for diagnostics.
