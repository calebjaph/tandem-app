# Media Connectivity Diagnostics

Use this runbook when LiveKit signalling (the WebSocket join) succeeds but no
audio/video flows. Typical LiveKit log lines:

```text
[remote][filtered][trickle] udp host :61940
participant closing ... "connectionType":"unknown", "reason":"SIGNAL_SOURCE_CLOSE"
```

`connectionType: "unknown"` means the SFU never got an ICE candidate pair. The
`filtered` host candidate with an empty IP is a client candidate that LiveKit
discarded as unusable; it is a symptom, not necessarily the root cause.

## 1. Quick test with forced TURN (relay)

Build the web app as usual, then open it with the relay flag:

```text
https://<web-host>/?relay=1
```

`?relay=1` (or `?turn=1`) sets `rtcConfig.iceTransportPolicy = "relay"` on
`room.connect()`. The room header shows a **TURN forzado** pill. Use `?relay=0`
to override a build that enables relay by default.

- Works with relay, fails without it → the direct UDP path is blocked or
  mis-forwarded. Fix OPNsense/firewall or keep relay for that network.
- Fails with relay too → TURN is not reachable or not advertised correctly.
- Works from cellular but fails from your LAN → hairpin NAT / NAT reflection.

> **Testing note:** Chromium may refuse TURN/ICE to loopback or private
> addresses (Local Network Access protections), even when `stunclient` gets a
> response. A local Docker test with `node_ip: 127.0.0.1` can therefore show
> `iceTransportPolicy: "relay"` and the correct TURN server/credentials in the
> peer-connection config while gathering zero relay candidates. Verify forced
> relay against the public deployment (public IP/hostname), not a loopback TURN
> URL.

For a build-wide default:

```bash
cd apps/web
VITE_FORCE_RELAY=true npm run build
```

The browser console logs the active mode:

```text
[tandem] TURN relay mode enabled via url.
[tandem] TURN relay mode: rtcConfig.iceTransportPolicy="relay". ...
```

In `chrome://webrtc-internals`, select the connection and check:

- `iceServers` contains a `turn:` URL ending with the external TURN port.
- ICE connection state reaches `connected/completed`.
- The selected candidate pair exists. With relay mode both candidates should be
  `relay`; without relay, a working direct pair is `host`/`srflx`.
- If there is no TURN URL in `iceServers`, the server is not advertising TURN;
  fix the LiveKit `turn:` block, not the client.

## 2. Port check from outside the server network

Run from cellular, another VPS, or another home network. From inside the LAN the
result can be a false negative because of NAT reflection.

```bash
# Repo script: TCP + STUN/TURN + optional nmap UDP sweep
./infrastructure/diagnostics/check-media-ports.sh tandem.example.com 3479

# Equivalent manual checks
curl -sS -o /dev/null -w '%{http_code}\n' https://tandem.example.com/api/health
nc -vz tandem.example.com 7881                 # ICE/TCP fallback
nc -vzu tandem.example.com 3479                # UDP: inconclusive alone; see STUN below
sudo nmap -sU -Pn -T4 -p 3479,50000-50100,50101-50200 tandem.example.com

# Definitive TURN/UDP + STUN test (embedded TURN also answers STUN)
brew install stuntman                          # macOS
# sudo apt install stuntman-client             # Debian/Ubuntu
stunclient tandem.example.com 3479
```

An `xor-mapped-address` response from `stunclient` proves that the TURN/STUN UDP
port is reachable from the Internet. A timeout means the NAT forward is missing,
points at the wrong internal port, or the ISP/VPS network blocks UDP.

UDP scans of `50000-50200` are only informational: LiveKit allocates those ports
per ICE session, so they may be closed when nobody is connected. TCP `7881` and
the TURN/STUN port are the persistent listeners.

## 3. LiveKit configuration review

Check the generated config (never commit it; it contains secrets):

```bash
cd infrastructure
grep -nE 'tcp_port|port_range|use_external_ip|node_ip|turn:|udp_port|relay_range|domain|tls_port' livekit.generated.yaml
grep -E '^(TURN_UDP_PORT|LIVEKIT_USE_EXTERNAL_IP|LIVEKIT_NODE_IP)=' .env
```

Expected for the reference deployment:

```yaml
rtc:
  tcp_port: 7881              # forward 7881/tcp for ICE/TCP fallback
  port_range_start: 50000     # forward 50000-50100/udp
  port_range_end: 50100
  use_external_ip: true       # OR node_ip, never both

turn:
  enabled: true
  udp_port: 3479              # must equal TURN_UDP_PORT and the OPNsense rule
  relay_range_start: 50101    # forward 50101-50200/udp too
  relay_range_end: 50200
```

Common mistakes:

- `TURN_UDP_PORT` defaults to `3478`, while the OPNsense rule forwards `3479`.
  Set `TURN_UDP_PORT=3479` in `infrastructure/.env`, run `./render-config.sh`,
  and recreate LiveKit.
- The TURN relay range (`50101-50200/udp`) is forwarded only for direct ICE.
  TURN allocations use this range; open it in OPNsense as well.
- `LIVEKIT_USE_EXTERNAL_IP=true` and `LIVEKIT_NODE_IP=<ip>` are both set.
  `render-config.sh` rejects that combination, and a stale `livekit.generated.yaml`
  may still advertise the wrong address. Keep exactly one:
  - Public IP directly on the server: `LIVEKIT_USE_EXTERNAL_IP=true`.
  - Port-forwarded/OPNsense setup: `LIVEKIT_USE_EXTERNAL_IP=true` (LiveKit learns
    the WAN IP via STUN) or `LIVEKIT_NODE_IP=<public WAN IP>` with
    `LIVEKIT_USE_EXTERNAL_IP=false`; never an old/different IP.
- `7881/tcp` is not forwarded, so there is no ICE/TCP fallback when UDP fails.

To force the embedded TURN/TLS path (best for corporate firewalls), LiveKit needs
a TURN DNS name, a certificate, and a TCP port; when there is no L4 load balancer
in front, the advertised port must be `443`. Do not share `443` with Apache/Caddy
on the same address; use a separate public IP or an L4 proxy:

```yaml
turn:
  enabled: true
  udp_port: 3479
  tls_port: 443
  domain: turn.example.com
  cert_file: /etc/livekit/turn.crt
  key_file: /etc/livekit/turn.key
  relay_range_start: 50101
  relay_range_end: 50200
```

Mount the certificate files into the LiveKit container and forward
`443/tcp` (and `50101-50200/udp`) before enabling it.

There is no server switch that forces every client to use TCP or TURN. ICE
chooses a path automatically; the client opts in with
`rtcConfig.iceTransportPolicy = "relay"` (TURN) or relies on ICE/TCP when the
UDP path fails and `7881/tcp` is reachable.

After changing `.env` or the LiveKit template:

```bash
cd infrastructure
./render-config.sh
docker compose up -d --force-recreate livekit
docker compose logs --since 10m livekit | grep -iE 'turn|external|ice|error'
```

## 4. OPNsense checklist

For WAN `190.32.99.12` → LiveKit host `192.168.1.105`:

- [ ] NAT port forwards (WAN address → LAN host):
  - `50000-50100/udp` → `192.168.1.105:50000-50100`
  - `50101-50200/udp` → `192.168.1.105:50101-50200` (TURN relay range)
  - `<TURN_UDP_PORT>/udp` (e.g. `3479`) → `192.168.1.105:<TURN_UDP_PORT>`
  - `7881/tcp` → `192.168.1.105:7881` (ICE/TCP fallback)
- [ ] Each forward has an associated firewall pass rule (or an existing broad
      rule) on the WAN interface.
- [ ] NAT reflection / hairpin is enabled if clients on the LAN use the public
      hostname. Better: test from outside; hairpin failures are a common false
      alarm.
- [ ] `Firewall → Log Files → Live View` shows passes for the client IP while a
      room is connecting. Blocks identify the missing rule.
- [ ] `Diagnostics → States` shows UDP states to the LiveKit host during a call.
- [ ] No client VLAN/outbound rule blocks UDP to the public IP or `7881/tcp`.
- [ ] The WAN address is really public (not CGNAT `100.64.0.0/10`).

## 5. Server checklist

```bash
cd infrastructure
docker compose ps
curl -s http://127.0.0.1:4125/api/health      # adjust API port
docker compose logs --since 10m livekit | grep -iE 'starting|external|turn|ice|error'
docker port $(docker compose ps -q livekit)   # confirm UDP/TCP mappings
```

- LiveKit startup log should show the public IP `190.32.99.12` (or the configured
  `node_ip`) and no errors about TURN or external IP detection.
- The generated config must contain the expected `turn.udp_port` and relay range.
- If LiveKit is recreated, verify the mounted generated config is current
  (`render-config.sh` must be re-run after `.env` changes).
- Check UFW/iptables on the host as well as OPNsense if the host has its own
  firewall.

## 6. Client checklist

- Try a different network: phone hotspot, another Wi-Fi, or wired. If it works
  outside the original network, the issue is that network's firewall/VPN.
- Disable VPN/proxy extensions, corporate TLS inspection, and ad-blocking
  extensions for the site.
- Open the web app with `?relay=1`; confirm the **TURN forzado** pill and the
  console message.
- Open `chrome://webrtc-internals`:
  - No TURN entry under `iceServers` → server not advertising TURN.
  - `relay` candidate missing when `?relay=1` → the client cannot reach the TURN
    port/credentials.
  - A selected pair with `relay` → TURN works; the direct path is the problem.
- Use a current Chrome/Edge. Safari and Firefox have different capture and
  audio behavior; test Chrome first for network diagnosis.
- Ensure the page is HTTPS and the `wss://` LiveKit URL is not blocked by a
  proxy. Mixed HTTP/HTTPS content will fail before ICE.

## 7. Decision tree

| Observation | Most likely cause |
| --- | --- |
| `?relay=1` works, direct fails | Direct UDP path/NAT; fix port forwards or keep relay |
| `?relay=1` also fails | TURN port mismatch, relay range closed, or TURN not advertised |
| `stunclient` to TURN port times out from outside | OPNsense forward wrong/absent, ISP blocks UDP |
| `nc -vz <host> 7881` fails | No ICE/TCP fallback; forward `7881/tcp` |
| Works on cellular, fails on LAN | Hairpin NAT / NAT reflection |
| Works for everyone else, fails for one client | Client firewall/VPN/proxy |
| No TURN URL in `chrome://webrtc-internals` | LiveKit `turn:` config/`TURN_UDP_PORT` mismatch |
| LiveKit advertises old IP | `LIVEKIT_NODE_IP` stale or both external-IP modes set |
