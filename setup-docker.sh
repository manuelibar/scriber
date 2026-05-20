#!/usr/bin/env bash
# stt: Docker prereqs installer.
# Installs nvidia-container-toolkit and configures the Docker runtime so that
# `docker compose up` can pass through the GPU.
#
# Run AFTER apt-installing docker.io. Requires sudo. Idempotent.
# When done, log out and back in so 'docker' group membership takes effect.

set -euo pipefail

step() { printf "\n\033[1;36m== %s ==\033[0m\n" "$*"; }
ok()   { printf "  \033[32m✓\033[0m %s\n" "$*"; }
warn() { printf "  \033[33m!\033[0m %s\n" "$*"; }

step "docker.io + rootless prerequisites"
if ! command -v docker >/dev/null 2>&1 || [[ ! -S /var/run/docker.sock && ! -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/docker.sock" ]]; then
    sudo apt-get update -qq
    sudo apt-get install -y docker.io
fi
sudo apt-get update -qq
sudo apt-get install -y uidmap dbus-user-session slirp4netns fuse-overlayfs
ok "docker: $(docker --version)"

step "docker group"
if id -nG "$USER" | tr ' ' '\n' | grep -qx docker; then
    ok "user already in 'docker' group"
else
    sudo usermod -aG docker "$USER"
    warn "added $USER to 'docker' group — RELOGIN REQUIRED"
fi

step "input group"
if id -nG "$USER" | tr ' ' '\n' | grep -qx input; then
    ok "user already in 'input' group"
else
    sudo usermod -aG input "$USER"
    warn "added $USER to 'input' group — RELOGIN REQUIRED"
fi

step "nvidia-container-toolkit"
if ! command -v nvidia-ctk >/dev/null 2>&1; then
    curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey \
        | sudo gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
    echo "deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://nvidia.github.io/libnvidia-container/stable/deb/$(dpkg --print-architecture) /" \
        | sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list >/dev/null
    sudo apt-get update -qq
    sudo apt-get install -y nvidia-container-toolkit
fi
ok "nvidia-ctk: $(nvidia-ctk --version | head -1)"

step "docker runtime configuration"
sudo nvidia-ctk runtime configure --runtime=docker
if systemctl list-unit-files docker.service >/dev/null 2>&1; then
    sudo systemctl enable --now docker
    sudo systemctl restart docker
    ok "rootful docker now uses the nvidia runtime"
else
    warn "docker.service not found; attempting rootless Docker setup"
fi

step "rootless docker fallback"
if command -v dockerd-rootless-setuptool.sh >/dev/null 2>&1; then
    if dockerd-rootless-setuptool.sh install; then
        systemctl --user enable --now docker.service
        ok "rootless docker service enabled"
    else
        warn "rootless Docker setup failed; rootful Docker must be available at /var/run/docker.sock"
    fi
else
    warn "dockerd-rootless-setuptool.sh not found; using rootful Docker only"
fi

step "next steps"
echo "  1) Log out and back in (or close+reopen this terminal session) so"
echo "     the 'docker' and 'input' groups become effective."
echo "  2) From the repo root, create private config and start backend services:"
echo "       make setup"
echo "       make services-start"
echo "  3) Watch warm-up: make logs"
echo "  4) Once /healthz is OK, run: stt doctor"
