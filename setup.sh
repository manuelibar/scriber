#!/usr/bin/env bash
# scriber: native installer for both server and client.
# Idempotent — re-run after changes. Requires sudo for: apt install, usermod.
#
# For the Docker server path instead, use: cd scriber-server && docker compose up -d
# (the native client is built either way).

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SERVER="$HERE/scriber-server"
CLIENT="$HERE/scriber-client"

step() { printf "\n\033[1;36m== %s ==\033[0m\n" "$*"; }
ok()   { printf "  \033[32m✓\033[0m %s\n" "$*"; }
warn() { printf "  \033[33m!\033[0m %s\n" "$*"; }
fail() { printf "  \033[31m✗\033[0m %s\n" "$*"; exit 1; }

# 1. system packages
step "system packages"
NEEDED=(golang-go build-essential tmux pipewire-pulse libnotify-bin curl)
MISSING=()
for pkg in "${NEEDED[@]}"; do
    dpkg -s "$pkg" >/dev/null 2>&1 || MISSING+=("$pkg")
done
if [[ ${#MISSING[@]} -gt 0 ]]; then
    sudo apt-get update -qq
    sudo apt-get install -y "${MISSING[@]}"
fi
ok "apt deps installed: ${NEEDED[*]}"

# 2. uv
step "uv (Python venv manager)"
if ! command -v uv >/dev/null 2>&1; then
    curl -LsSf https://astral.sh/uv/install.sh | sh
    export PATH="$HOME/.local/bin:$PATH"
fi
ok "uv: $(uv --version)"

# 3. input group
step "evdev access (input group)"
if id -nG "$USER" | tr ' ' '\n' | grep -qx input; then
    ok "user already in 'input' group"
else
    sudo usermod -aG input "$USER"
    warn "added $USER to 'input' group — RELOGIN REQUIRED before evdev hotkeys work"
fi

# 4. server install
step "scriber-server (native)"
cd "$SERVER"
if [[ ! -d .venv ]]; then
    uv venv --python 3.12
fi
uv pip install -e . --quiet
ok "scriber-server installed in $SERVER/.venv"

# 5. client build
step "scriber-client (native, CGO)"
cd "$CLIENT"
go mod tidy
mkdir -p "$HOME/.local/bin"
CGO_ENABLED=1 go build -trimpath -ldflags="-s -w" -o "$HOME/.local/bin/scriber" ./cmd/scriber
ok "built: $HOME/.local/bin/scriber"

# 6. config skeleton
step "config"
CFG="$HOME/.config/scriber/config.yml"
if [[ ! -f "$CFG" ]]; then
    mkdir -p "$(dirname "$CFG")"
    cat > "$CFG" <<'YAML'
hotkey:
  device: auto
  talk_key: KEY_RIGHTCTRL
  cycle_key: KEY_RIGHTMETA
  hold_threshold_ms: 180
  double_tap_window_ms: 350

audio:
  device: default
  sample_rate: 16000

server:
  url: http://127.0.0.1:8765
  timeout_ms: 5000

ui:
  beeps: false
  notifications: true
YAML
    ok "config written: $CFG"
else
    ok "config exists: $CFG"
fi

# 7. systemd user units
step "systemd user units"
UNITDIR="$HOME/.config/systemd/user"
mkdir -p "$UNITDIR"
cp "$SERVER/systemd/scriber-server.service" "$UNITDIR/"
cp "$CLIENT/systemd/scriber-daemon.service" "$UNITDIR/"
systemctl --user daemon-reload
systemctl --user enable scriber-server scriber-daemon
ok "units installed and enabled"

step "next steps"
echo "  1) If you were just added to the 'input' group, log out and back in."
echo "  2) Start the services:"
echo "       systemctl --user start scriber-server   # cold start ~10s, downloads model on first run"
echo "       systemctl --user start scriber-daemon"
echo "  3) Run 'scriber doctor' to verify everything is green."
echo "  4) In a tmux pane: scriber attach --alias claude && claude"
echo "  5) Hold right-Ctrl, speak, release. Text lands in your tmux pane."
