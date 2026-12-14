# Moving Tandem to a New Public-IP VPS

This is the clean production topology. It removes the home-server OPNsense/NAT and the Cloudflare Tunnel from the media path.

```text
Clients
  │  HTTPS / WSS (Cloudflare edge → VPS Apache)
  ▼
tandem.browncorps.com
  /api       → Apache → 127.0.0.1:4125 (Tandem API)
  /livekit   → Apache → 127.0.0.1:7880 (LiveKit signalling)
  │
  └── WebRTC media directly to VPS public IP:
      7881/tcp, 50000-50100/udp, 3479/udp, 50101-50200/udp
```

No second subdomain is needed. No Cloudflare Tunnel is needed on the new VPS. The media ports must be exposed directly.

## 1. DNS and Cloudflare

Create an `A` record:

```text
tandem.browncorps.com  A  <VPS_PUBLIC_IP>  (Proxied / orange cloud)
```

Remove any old tunnel CNAME or public hostname for `tandem.browncorps.com` so the new VPS is the only origin.

If using a Cloudflare Origin Certificate:

1. Cloudflare → SSL/TLS → Origin Server → Create Certificate.
2. Hostnames: `tandem.browncorps.com` (and `browncorps.com` only if needed).
3. Save the certificate and private key on the VPS at `/etc/ssl/cloudflare/`.
4. Set SSL/TLS mode to **Full (strict)**.

Alternative: set the DNS record to **DNS only** and use Let's Encrypt/certbot on Apache instead of an Origin Certificate.

## 2. Prepare the VPS

Ubuntu 24.04 LTS:

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y git docker.io docker-compose-v2 apache2 ufw curl openssl
sudo usermod -aG docker "$USER"
newgrp docker
```

Copy or clone the repository to `/home/developments/tandem-app`.

## 3. Environment

```bash
cd /home/developments/tandem-app/infrastructure
cp .env.production.example .env
chmod 600 .env
nano .env
```

Set at minimum:

```dotenv
NODE_ENV=production
LIVEKIT_API_KEY=<openssl rand -hex 16>
LIVEKIT_API_SECRET=<openssl rand -hex 48>
REDIS_PASSWORD=<openssl rand -hex 24>

LIVEKIT_PUBLIC_URL=wss://tandem.browncorps.com/livekit
LIVEKIT_USE_EXTERNAL_IP=false
LIVEKIT_NODE_IP=<VPS_PUBLIC_IP>

API_BIND_ADDRESS=127.0.0.1
API_PORT=4125
LIVEKIT_SIGNAL_BIND=127.0.0.1
TURN_UDP_PORT=3479

# Point at the web app (for example https://tandem.browncorps.com) so native
# hosts generate browser invite links; keep tandem://join for native links.
PUBLIC_APP_URL=tandem://join
# Add the web origin here only if it differs from the API origin.
CORS_ORIGINS=
MAX_PARTICIPANTS=2
ROOM_TTL_SECONDS=21600
TRUST_PROXY=true
LOG_LEVEL=info
```

Using an explicit `LIVEKIT_NODE_IP` avoids STUN/DNS failures and makes the advertised media address deterministic. The VPS public IP must be the address that serves the RTC ports.

Render and start:

```bash
./render-config.sh
docker compose up -d --build
curl http://127.0.0.1:4125/api/health
curl http://127.0.0.1:7880/
```

Expected: health `ok`; LiveKit root `OK`.

## 4. Firewall

On the VPS:

```bash
sudo ufw allow OpenSSH
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw allow 7881/tcp
sudo ufw allow 50000:50100/udp
sudo ufw allow 3479/udp
sudo ufw allow 50101:50200/udp
sudo ufw enable
sudo ufw status verbose
```

Open the same ports in the VPS provider's firewall/security group. Do not expose Redis or port 7880; 7880 is bound to loopback and Apache reaches it locally.

## 5. Apache and TLS

Copy the vhost:

```bash
sudo cp infrastructure/apache/tandem-api.conf /etc/apache2/sites-available/tandem-browncorps.conf
```

If using a Cloudflare Origin Certificate, edit the certificate paths:

```apache
SSLCertificateFile    /etc/ssl/cloudflare/tandem-origin.pem
SSLCertificateKeyFile /etc/ssl/cloudflare/tandem-origin.key
```

If using Let's Encrypt with DNS-only, install a certificate for `tandem.browncorps.com` and keep the `/etc/letsencrypt/live/tandem.browncorps.com/` paths.

Enable and test:

```bash
sudo a2enmod proxy proxy_http proxy_wstunnel ssl rewrite headers remoteip
sudo a2ensite tandem-browncorps
sudo apachectl configtest
sudo systemctl restart apache2
sudo apache2ctl -S | grep -i tandem
```

Verify:

```bash
curl https://tandem.browncorps.com/api/health
curl https://tandem.browncorps.com/livekit/
curl https://tandem.browncorps.com/livekit/rtc/validate
```

Expected: API health `ok`; `/livekit/` returns `OK`; `/rtc/validate` returns HTTP 401 with `no permissions to access the room`.

The SSL certificate is for the origin/edge connection. Media never goes through Apache or Cloudflare.

## 6. Verify media from outside

From a network outside the VPS:

```bash
nc -vz <VPS_PUBLIC_IP> 7881
```

It must connect, not return `Connection refused`. The UDP ports cannot be verified with `nc`; open them in both UFW and the provider firewall. Then test with the iPhone on cellular data:

1. App → Ajustes → Servidor → `https://tandem.browncorps.com`.
2. Create/join a room.
3. Share the Mac screen; verify video/audio on the iPhone.
4. Test the two-way microphone and chat.
5. Open the web client (or `https://tandem.browncorps.com/?code=<code>`) on Windows/macOS and confirm it joins the same room. Build and host `apps/web/dist` as described in `docs/DEPLOYMENT.md`; set `CORS_ORIGINS` only when the web origin differs from the API.

If the room connects but screen/audio never appears, re-check the media ports and `docker compose logs -f livekit`; this is not an API/SSL issue.

## 7. Cut over and clean up the old server

1. Remove/disable the old Cloudflare Tunnel hostname or old DNS record.
2. Stop the old Compose stack and tunnel.
3. Rotate the LiveKit API key/secret if desired; then re-render and restart API + LiveKit. Existing rooms/tokens become invalid; create a new room.
4. Keep the same domain; no Apple app rebuild is required.
5. The iOS Release/TestFlight build already uses `https://tandem.browncorps.com` and receives `wss://tandem.browncorps.com/livekit` from the API.

## 8. TestFlight

The backend move does not require rebuilding the IPA. The IPA in `dist/` already targets the production domain. It still needs an App Store Connect app record and upload. TestFlight builds use the same API domain; local LAN URLs are only used by Debug builds.

## Notes

- Cloudflare Tunnel is optional and not used in this topology. If you keep it, point the tunnel only at Apache and do **not** expect it to carry WebRTC media.
- Cloudflare proxy works for HTTPS/WSS `/api` and `/livekit`, but the RTC ports must be reachable directly on the VPS public IP.
- If using Cloudflare proxy, configure `mod_remoteip` with `CF-Connecting-IP`/Cloudflare ranges for accurate API rate limiting.
- Redis is ephemeral; there is no user media or room database to migrate.
