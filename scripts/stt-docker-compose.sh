#!/usr/bin/env bash
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

if [[ "${1:-}" == "config" ]]; then
    exec docker compose -f "$REPO/.private/docker-compose.yml" --env-file "$REPO/.private/.env" "$@"
fi

if [[ ! -S /var/run/docker.sock ]]; then
    cat >&2 <<'EOF'
Rootful Docker is not available at /var/run/docker.sock.

Run ./setup-docker.sh, then log out and back in if group membership changed.
EOF
    exit 1
fi

unset DOCKER_HOST
exec docker compose -f "$REPO/.private/docker-compose.yml" --env-file "$REPO/.private/.env" "$@"
