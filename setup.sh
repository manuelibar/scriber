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

# 1. system packages
step "system packages"
NEEDED=(golang-go build-essential pipewire-pulse libnotify-bin)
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
step "stt client (native, CGO)"
cd "$CLIENT"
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
  cancel_key: KEY_ESC
  query_key: KEY_SLASH
  finalize_key: KEY_RIGHTSHIFT
  command_key: KEY_M
  hold_threshold_ms: 1000
  double_tap_window_ms: 300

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

command_mode:
  codex_command: codex
  timeout_ms: 60000
YAML
    ok "config written: $CFG"
else
    ok "config exists: $CFG"
fi

# 5. private backend config
step "private backend config"
cd "$HERE"
make private-config

# 6. manual startup
step "manual startup"
ok "no user services installed; start STT explicitly when needed"

step "next steps"
echo "  1) If you were just added to the 'input' group, log out and back in."
echo "  2) Start STT:"
echo "       stt start"
echo "  3) Run 'stt doctor' to verify everything is green."
echo "  4) In a terminal: stt attach codex"
echo "  5) Run codex inside that managed terminal."
echo "  6) Hold right-Ctrl for one second, speak, release. The checkpoint streams and enters the hidden buffer."
echo "  7) Press right-Ctrl + right-Shift to end and finalize the selected buffer; tap right-Shift again while holding right-Ctrl to paste the finalized text."
echo "  8) Press right-Ctrl + M to toggle command mode for spoken buffer edits."
echo "  9) Stop STT when done:"
echo "       stt shutdown"
