#!/usr/bin/env bash
# stt: host installer for the Docker-backed STT stack.
# Idempotent — re-run after changes. Requires sudo for: apt install, usermod.
#
# Backend services run through Docker Compose. The host only runs the CLI/daemon
# because it needs mic, evdev, and terminal-session access.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLIENT="$HERE/scriber-client"

step() { printf "\n\033[1;36m== %s ==\033[0m\n" "$*"; }
ok()   { printf "  \033[32m✓\033[0m %s\n" "$*"; }
warn() { printf "  \033[33m!\033[0m %s\n" "$*"; }
fail() { printf "  \033[31m✗\033[0m %s\n" "$*"; exit 1; }

# 1. system packages
step "system packages"
NEEDED=(golang-go build-essential pipewire-pulse libnotify-bin curl)
MISSING=()
for pkg in "${NEEDED[@]}"; do
    dpkg -s "$pkg" >/dev/null 2>&1 || MISSING+=("$pkg")
done
if [[ ${#MISSING[@]} -gt 0 ]]; then
    sudo apt-get update -qq
    sudo apt-get install -y "${MISSING[@]}"
fi
ok "apt deps installed: ${NEEDED[*]}"

# 2. input group
step "evdev access (input group)"
if id -nG "$USER" | tr ' ' '\n' | grep -qx input; then
    ok "user already in 'input' group"
else
    sudo usermod -aG input "$USER"
    warn "added $USER to 'input' group — RELOGIN REQUIRED before evdev hotkeys work"
fi

# 3. client build
step "scriber-client (native, CGO)"
cd "$CLIENT"
go mod tidy
mkdir -p "$HOME/.local/bin"
CGO_ENABLED=1 go build -trimpath -ldflags="-s -w" -o "$HOME/.local/bin/stt" ./cmd/scriber
ok "built: $HOME/.local/bin/stt"

# 4. config skeleton
step "config"
CFG="$HOME/.config/stt/config.yml"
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

storage:
  transcripts_dir: ~/.local/state/stt/transcripts
  registry_path: ~/.local/state/stt/registry.json
YAML
    ok "config written: $CFG"
else
    ok "config exists: $CFG"
fi

# 5. private backend config
step "private backend config"
cd "$HERE"
make private-config

# 6. systemd user units
step "systemd user units"
UNITDIR="$HOME/.config/systemd/user"
mkdir -p "$UNITDIR"
sed "s|@REPO@|$HERE|g" "$HERE/systemd/stt-backend.service.in" > "$UNITDIR/stt-backend.service"
sed "s|@REPO@|$HERE|g" "$HERE/systemd/stt-daemon.service.in" > "$UNITDIR/stt-daemon.service"
systemctl --user daemon-reload
systemctl --user enable stt-backend.service stt-daemon.service
ok "units installed and enabled"

step "next steps"
echo "  1) If you were just added to the 'input' group, log out and back in."
echo "  2) Start the services:"
echo "       systemctl --user start stt-backend"
echo "       systemctl --user restart stt-daemon"
echo "  3) Run 'stt doctor' to verify everything is green."
echo "  4) In a terminal: stt attach codex"
echo "  5) Run codex inside that managed terminal."
echo "  6) Hold right-Ctrl, speak, release. Text lands in the selected stream."
