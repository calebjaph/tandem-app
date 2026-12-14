# Tandem Infrastructure (Docker)

Services:

- `api`: Fastify room/token service (port 8080, ideally bound to loopback behind Caddy).
- `livekit`: pinned `livekit/livekit-server:v1.13.11`.
- `redis`: `redis:7.4-alpine`, password-protected, not published to the host.
- `caddy` (optional profile `proxy`): HTTPS for the API and LiveKit signalling.

WebRTC media is **not** proxied by Caddy. Open/direct the LiveKit ports:

| Port | Protocol | Purpose |
| --- | --- | --- |
| 80, 443 | TCP/UDP | Caddy HTTPS/HTTP3 (optional) |
| 7880 | TCP | LiveKit signalling (direct or via Caddy) |
| 7881 | TCP | LiveKit ICE/TCP fallback |
| 50000–50100 | UDP | LiveKit RTC |
| `TURN_UDP_PORT` (default 3478) | UDP | Embedded TURN/UDP; must match the firewall/NAT rule |
| 50101–50200 | UDP | Embedded TURN relay range |

## Deploy

```bash
cd infrastructure
cp .env.example .env
chmod 600 .env
# Fill secrets/domains, then:
./render-config.sh
docker compose --profile proxy up -d --build
```

For a LAN/local test without Caddy:

```dotenv
NODE_ENV=development
LIVEKIT_PUBLIC_URL=ws://<LAN_IP>:7880
LIVEKIT_USE_EXTERNAL_IP=false
LIVEKIT_NODE_IP=<LAN_IP>
API_BIND_ADDRESS=0.0.0.0
```

```bash
docker compose up -d --build
```

For production with Apache/Cloudflare:

```dotenv
NODE_ENV=production
LIVEKIT_PUBLIC_URL=wss://tandem.browncorps.com/livekit
LIVEKIT_USE_EXTERNAL_IP=true
LIVEKIT_NODE_IP=
API_BIND_ADDRESS=127.0.0.1
API_PORT=4125
LIVEKIT_SIGNAL_BIND=127.0.0.1
TRUST_PROXY=true
```

For a Cloudflare Tunnel with TLS terminated at the edge, use `apache/tandem-tunnel.conf` (HTTP origin on port 80, no origin certificate). For direct Apache TLS use `apache/tandem-api.conf`. The API is proxied at
`https://tandem.browncorps.com/api/`; LiveKit signalling is proxied under the
same hostname at `wss://tandem.browncorps.com/livekit` (Apache strips the
`/livekit` prefix). No second subdomain is needed. WebRTC media is never proxied
by Apache or Cloudflare: expose `7881/tcp`, `50000-50100/udp`, the configured
TURN/UDP port (`TURN_UDP_PORT`), and `50101-50200/udp` directly. Run
`../diagnostics/check-media-ports.sh <host> <TURN_UDP_PORT>` from outside the network
to verify reachability.

## Verify

```bash
curl https://api.example.com/api/health     # or http://127.0.0.1:8080/api/health locally
docker compose ps
docker compose logs -f api livekit caddy
```

`render-config.sh` writes `livekit.generated.yaml` with mode 0600. It is git-ignored. Never commit `.env` or the generated file.

## Notes

- A standard HTTP reverse proxy or Cloudflare Tunnel does not carry WebRTC UDP media. Use direct ports/TURN; see the Cloudflare notes in `docs/DEPLOYMENT.md`.
- Redis is only on the internal Docker network; do not publish it.
- TURN/UDP is enabled in the generated config. TURN/TLS requires certificates and a dedicated listener/port or IP; see `docs/DEPLOYMENT.md`.
- The stack is single-node. No HA/multi-region in this MVP.
- Full production and TestFlight instructions are in `docs/DEPLOYMENT.md` and `docs/TESTFLIGHT.md`.
