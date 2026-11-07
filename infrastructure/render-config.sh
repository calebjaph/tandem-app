#!/usr/bin/env sh
set -eu
cd "$(dirname "$0")"

if [ ! -f .env ]; then
  echo "Crea infrastructure/.env a partir de .env.example antes de continuar." >&2
  exit 1
fi

exec python3 render-config.py
