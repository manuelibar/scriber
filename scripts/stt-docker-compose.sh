#!/usr/bin/env bash
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

if [[ "${1:-}" == "config" ]]; then
    exec docker compose -f "$REPO/.private/docker-compose.yml" --env-file "$REPO/.private/.env" "$@"
fi

if [[ -n "${XDG_RUNTIME_DIR:-}" && -S "$XDG_RUNTIME_DIR/docker.sock" ]]; then
    export DOCKER_HOST="unix://$XDG_RUNTIME_DIR/docker.sock"
elif [[ -S /var/run/docker.sock ]]; then
    unset DOCKER_HOST
else
    cat >&2 <<'EOF'
No Docker daemon socket is available.

Expected either:
  - rootful Docker at /var/run/docker.sock, or
  - rootless Docker at $XDG_RUNTIME_DIR/docker.sock.

Run ./setup-docker.sh, then log out and back in if group membership changed.
EOF
    exit 1
fi

exec docker compose -f "$REPO/.private/docker-compose.yml" --env-file "$REPO/.private/.env" "$@"
