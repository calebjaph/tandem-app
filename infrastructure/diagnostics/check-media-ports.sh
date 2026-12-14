#!/usr/bin/env bash
#
# Comprueba desde FUERA de la red del servidor si los puertos de medios de
# Tandem/LiveKit son alcanzables.
#
# Uso:
#   ./check-media-ports.sh <host-o-ip-publica> [turn-udp-port] [turn-tls-port]
#
# Ejemplos:
#   ./check-media-ports.sh tandem.browncorps.com 3479
#   ./check-media-ports.sh 190.32.99.12 3479 443
#
# Importante:
# - Ejecútalo desde otra red (datos móviles, otra VPS, casa de un tercero).
#   Desde dentro de la LAN el resultado puede fallar por hairpin NAT y no es
#   concluyente.
# - Los puertos UDP 50000-50100 solo existen mientras hay una sesión ICE
#   activa. El test definitivo de UDP es el STUN/TURN del puerto TURN.
# - El rango de relay TURN (50101-50200 por defecto) también debe estar
#   abierto; este script recuerda comprobarlo.

set -u

HOST="${1:-}"
TURN_PORT="${2:-3479}"
TURN_TLS_PORT="${3:-0}"

if [[ -z "$HOST" ]]; then
  cat <<'EOF'
Uso: ./check-media-ports.sh <host-o-ip-publica> [turn-udp-port] [turn-tls-port]

Ejemplos:
  ./check-media-ports.sh tandem.browncorps.com 3479
  ./check-media-ports.sh 190.32.99.12 3479 443

Ejecútalo desde fuera de la red del servidor.
EOF
  exit 1
fi

IP=""
if [[ "$HOST" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  IP="$HOST"
fi
if [[ -z "$IP" ]] && command -v dig >/dev/null 2>&1; then
  IP="$(dig +short A "$HOST" | head -n 1)"
fi
if [[ -z "$IP" ]] && command -v getent >/dev/null 2>&1; then
  IP="$(getent ahostsv4 "$HOST" | awk 'NR==1 {print $1}')"
fi
if [[ -z "$IP" ]]; then
  IP="$HOST"
fi

if [[ -z "$IP" ]]; then
  echo "No se pudo resolver $HOST" >&2
  exit 1
fi

echo "== Tandem / LiveKit media check =="
echo "Host:       $HOST"
echo "IPv4:       $IP"
echo "TURN/UDP:   $TURN_PORT/udp"
echo "TURN/TLS:   $([[ "$TURN_TLS_PORT" == "0" ]] && echo "no probado" || echo "$TURN_TLS_PORT/tcp")"
echo

LOCAL_PUBLIC="$(curl -fsS --max-time 5 https://api.ipify.org 2>/dev/null || true)"
if [[ -n "$LOCAL_PUBLIC" && "$LOCAL_PUBLIC" == "$IP" ]]; then
  echo "AVISO: tu IP pública es $IP. Parece que estás ejecutando esto desde el"
  echo "propio servidor o su misma salida a Internet; el resultado no valida Internet."
  echo
fi

check_tcp() {
  local label="$1"
  local port="$2"
  if nc -z -w 5 "$IP" "$port" >/dev/null 2>&1; then
    echo "OK   $label: TCP $port alcanzable"
    return 0
  fi
  echo "FAIL $label: TCP $port NO alcanzable"
  return 1
}

check_stun() {
  local port="$1"
  local label="$2"
  if ! command -v python3 >/dev/null 2>&1; then
    echo "SKIP $label: python3 no está disponible; instala stuntman o usa nmap"
    return 2
  fi

  python3 - "$IP" "$port" "$label" <<'PY'
import os
import socket
import struct
import sys

host = sys.argv[1]
port = int(sys.argv[2])
label = sys.argv[3]

txid = os.urandom(12)
request = struct.pack("!HHI12s", 0x0001, 0, 0x2112A442, txid)
sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.settimeout(5)

try:
    sock.sendto(request, (host, port))
    data, addr = sock.recvfrom(2048)
except (socket.timeout, TimeoutError):
    print(f"FAIL {label}: sin respuesta STUN/UDP en {host}:{port}")
    raise SystemExit(2)
except OSError as exc:
    print(f"FAIL {label}: {exc}")
    raise SystemExit(2)
finally:
    sock.close()

if len(data) < 20:
    print(f"FAIL {label}: respuesta demasiado corta ({len(data)} bytes)")
    raise SystemExit(2)

message_type, length, cookie = struct.unpack("!HHI", data[:8])
if cookie != 0x2112A442:
    print(f"FAIL {label}: respuesta UDP no es STUN")
    raise SystemExit(2)
if (message_type & 0x0110) != 0x0100:
    print(f"FAIL {label}: respuesta STUN de error (0x{message_type:04x})")
    raise SystemExit(2)

mapped = None
attrs = data[20 : 20 + length]
offset = 0
while offset + 4 <= len(attrs):
    attr_type, attr_len = struct.unpack("!HH", attrs[offset : offset + 4])
    offset += 4
    body = attrs[offset : offset + attr_len]
    offset += (attr_len + 3) & ~3
    if attr_type == 0x0020 and len(body) >= 8:
        xor_port = struct.unpack("!H", body[2:4])[0] ^ 0x2112
        xor_ip = bytes(
            byte ^ mask
            for byte, mask in zip(body[4:8], struct.pack("!I", 0x2112A442))
        )
        mapped = f"{socket.inet_ntoa(xor_ip)}:{xor_port}"

suffix = f" (mapped {mapped})" if mapped else ""
print(f"OK   {label}: STUN/TURN responde por UDP en {host}:{port}{suffix}")
PY
}

echo "== TCP =="
check_tcp "HTTPS/API" 443
check_tcp "LiveKit ICE/TCP (fallback)" 7881
if [[ "$TURN_TLS_PORT" != "0" ]]; then
  check_tcp "TURN/TLS" "$TURN_TLS_PORT"
fi
echo

echo "== TURN/UDP (STUN binding) =="
check_stun "$TURN_PORT" "TURN/UDP"
echo

if command -v nmap >/dev/null 2>&1; then
  echo "== Barrido UDP informativo =="
  if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    nmap -sU -Pn -T4 --host-timeout 90s \
      -p "$TURN_PORT,50000,50050,50100,50101,50150,50200" "$IP" || true
    echo "Nota: 'open|filtered' en 50000-50200 es normal sin una sesión activa."
  else
    echo "SKIP: nmap -sU requiere privilegios. Ejecuta 'sudo $0 $HOST $TURN_PORT $TURN_TLS_PORT'"
  fi
  echo
fi

if command -v curl >/dev/null 2>&1 && [[ ! "$HOST" =~ ^[0-9.]+$ ]]; then
  echo "== HTTPS / API =="
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "https://$HOST/api/health" 2>/dev/null || true)"
  if [[ "$code" == "200" || "$code" == "503" ]]; then
    echo "OK   https://$HOST/api/health -> HTTP $code"
  else
    echo "FAIL https://$HOST/api/health -> ${code:-sin respuesta}"
  fi
  echo
fi

cat <<EOF
== Interpretación rápida ==
- TURN/UDP OK y TCP 7881 OK, pero no hay video: abre la web con ?relay=1.
  Si con relay funciona, el problema está en el camino UDP directo (NAT/OPNsense)
  o en los puertos 50000-50100.
- TURN/UDP FAIL: OPNsense no está reenviando el puerto TURN/UDP, o
  TURN_UDP_PORT en infrastructure/.env no coincide con la regla NAT
  (el repo usa 3478 por defecto; si tu regla es 3479, pon TURN_UDP_PORT=3479
  y ejecuta ./render-config.sh + reinicia LiveKit).
- TCP 7881 FAIL: no hay fallback ICE/TCP. Redirige 7881/tcp y ábrelo en el firewall.
- No olvides abrir/redirigir también 50101-50200/udp para las asignaciones TURN.
- Si todo funciona desde fuera pero falla desde tu LAN, revisa hairpin NAT /
  NAT reflection en OPNsense, o prueba desde datos móviles.
- Si el navegador no muestra ningún ICE server TURN en chrome://webrtc-internals,
  LiveKit no está anunciando TURN: revisa el bloque turn: del config generado.
EOF
