#!/usr/bin/env python3
"""Render the LiveKit configuration from the environment without leaking secrets."""

from __future__ import annotations

import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
ENV_FILE = ROOT / ".env"
TEMPLATE = ROOT / "livekit.yaml"
OUTPUT = ROOT / "livekit.generated.yaml"


def parse_env_file(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    if not path.exists():
        return values

    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in {'"', "'"}:
            value = value[1:-1]
        values[key] = value
    return values


def main() -> int:
    values = parse_env_file(ENV_FILE)
    values.update(
        {
            key: value
            for key, value in os.environ.items()
            if key in values or key.startswith("LIVEKIT_") or key == "TURN_UDP_PORT"
        }
    )
    values.setdefault("TURN_UDP_PORT", "3478")

    required = ["LIVEKIT_API_KEY", "LIVEKIT_API_SECRET", "REDIS_PASSWORD"]
    missing = [key for key in required if not values.get(key)]
    if missing:
        print(f"Faltan variables en infrastructure/.env: {', '.join(missing)}", file=sys.stderr)
        return 1

    turn_port = values.get("TURN_UDP_PORT", "3478").strip()
    if not turn_port.isdigit() or not 1 <= int(turn_port) <= 65535:
        print("TURN_UDP_PORT debe ser un puerto UDP válido (1-65535).", file=sys.stderr)
        return 1

    if len(values["LIVEKIT_API_SECRET"]) < 32:
        print("LIVEKIT_API_SECRET debe tener al menos 32 caracteres.", file=sys.stderr)
        return 1

    if len(values["REDIS_PASSWORD"]) < 16:
        print("REDIS_PASSWORD debe tener al menos 16 caracteres.", file=sys.stderr)
        return 1

    use_external_ip = values.get("LIVEKIT_USE_EXTERNAL_IP", "false")
    node_ip = values.get("LIVEKIT_NODE_IP", "").strip()

    if use_external_ip not in {"true", "false"}:
        print("LIVEKIT_USE_EXTERNAL_IP debe ser true o false.", file=sys.stderr)
        return 1

    if node_ip and use_external_ip == "true":
        print("Usa LIVEKIT_NODE_IP o LIVEKIT_USE_EXTERNAL_IP=true, no ambos.", file=sys.stderr)
        return 1

    template = TEMPLATE.read_text(encoding="utf-8")

    def substitute(match: re.Match[str]) -> str:
        key = match.group(1)
        if key not in values:
            raise KeyError(key)
        return values[key]

    rendered = re.sub(r"\$\{([A-Z0-9_]+)\}", substitute, template)
    rendered = rendered.replace(
        "__NODE_IP_LINE__",
        f"node_ip: {node_ip}" if node_ip else "# node_ip: set LIVEKIT_NODE_IP for LAN/VPS testing",
    )

    OUTPUT.write_text(rendered, encoding="utf-8")
    OUTPUT.chmod(0o600)
    print(f"Configuración generada en {OUTPUT}")
    print(
        "Puertos a abrir/redirigir: 7881/tcp, 50000-50100/udp, "
        f"{turn_port}/udp (TURN/STUN) y 50101-50200/udp (TURN relay)."
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except KeyError as error:
        print(f"Falta la variable {error.args[0]} en infrastructure/.env", file=sys.stderr)
        raise SystemExit(1)
