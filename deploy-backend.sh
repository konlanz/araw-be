#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

if ! command -v docker >/dev/null 2>&1; then
  echo "ERROR: Docker is required to run the backend stack."
  exit 1
fi

if ! docker compose version >/dev/null 2>&1; then
  echo "ERROR: Docker Compose v2 is required."
  exit 1
fi

echo "Building and starting the backend, PostgreSQL, and MinIO containers..."
compose_env=()
if [[ -f ".env.deploy" ]]; then
  compose_env+=(--env-file .env.deploy)
elif [[ -f ".env" ]]; then
  compose_env+=(--env-file .env)
fi

docker compose "${compose_env[@]}" -f compose.yaml up -d --build --remove-orphans
docker compose "${compose_env[@]}" -f compose.yaml ps
echo "Backend API: http://localhost:${HOST_BACKEND_PORT:-8081}"
echo "Containers restart automatically unless explicitly stopped."
