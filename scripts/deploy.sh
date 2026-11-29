#!/usr/bin/env bash
# Deploys the latest commit on the server and rolls back if the health check fails.
#
# Run on the server (inside the cloned repository):
#   HEALTH_URL=https://example.com/health ./scripts/deploy.sh
#
# Settings (environment variables):
#   HEALTH_URL      URL that must return HTTP 200 after the deploy (required)
#   COMPOSE_FILE    compose file to use (default: docker-compose.prod.yml)
#   HEALTH_RETRIES  health check attempts (default: 12)
#   HEALTH_DELAY    seconds between attempts (default: 5)
#
# Exit codes: 0 deployed | 1 failed, rolled back to the previous commit
#             2 failed and the rollback failed too | 3 bad setup (nothing was changed)
set -euo pipefail

COMPOSE_FILE="${COMPOSE_FILE:-docker-compose.prod.yml}"
HEALTH_URL="${HEALTH_URL:-}"
HEALTH_RETRIES="${HEALTH_RETRIES:-12}"
HEALTH_DELAY="${HEALTH_DELAY:-5}"

log() { printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"; }

cd "$(dirname "${BASH_SOURCE[0]}")/.."

if [ -z "$HEALTH_URL" ]; then
  echo "error: set HEALTH_URL, for example HEALTH_URL=https://example.com/health" >&2
  exit 3
fi

# Only one deploy at a time
exec 9>"${TMPDIR:-/tmp}/deploy.lock"
if ! flock -n 9; then
  echo "error: another deploy is already running" >&2
  exit 3
fi

# The server copy of the repository must stay clean, otherwise a rollback could lose changes
if ! git diff --quiet || ! git diff --cached --quiet; then
  echo "error: the working tree has local changes, refusing to deploy" >&2
  exit 3
fi

start_stack() {
  docker compose -f "$COMPOSE_FILE" up -d --build
}

is_healthy() {
  bash scripts/healthcheck.sh -u "$HEALTH_URL" -r "$HEALTH_RETRIES" -d "$HEALTH_DELAY"
}

previous=$(git rev-parse HEAD)
log "current commit: $previous"

git pull --ff-only
current=$(git rev-parse HEAD)
log "deploying commit: $current"

if start_stack && is_healthy; then
  log "deploy OK"
  exit 0
fi

log "deploy failed, rolling back to $previous"
git reset --hard "$previous"
if start_stack && is_healthy; then
  log "rollback OK, the previous version is running"
  exit 1
fi

log "ROLLBACK FAILED, manual intervention needed"
exit 2
