#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

compose_env=()
if [[ -f ".env.deploy" ]]; then
  compose_env+=(--env-file .env.deploy)
elif [[ -f ".env" ]]; then
  compose_env+=(--env-file .env)
fi

docker compose "${compose_env[@]}" -f compose.yaml stop
echo "Backend stack stopped. Persistent database and media volumes were kept."
