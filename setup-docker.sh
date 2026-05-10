#!/usr/bin/env bash
# scriber: Docker prereqs installer.
# Installs nvidia-container-toolkit and configures the Docker runtime so that
# `docker compose up` can pass through the GPU.
#
# Run AFTER apt-installing docker.io. Requires sudo. Idempotent.
# When done, log out and back in so 'docker' group membership takes effect.

set -euo pipefail

step() { printf "\n\033[1;36m== %s ==\033[0m\n" "$*"; }
ok()   { printf "  \033[32m✓\033[0m %s\n" "$*"; }
warn() { printf "  \033[33m!\033[0m %s\n" "$*"; }

step "docker.io"
if ! command -v docker >/dev/null 2>&1; then
    sudo apt-get update -qq
    sudo apt-get install -y docker.io
fi
ok "docker: $(docker --version)"

step "docker group"
if id -nG "$USER" | tr ' ' '\n' | grep -qx docker; then
    ok "user already in 'docker' group"
else
    sudo usermod -aG docker "$USER"
    warn "added $USER to 'docker' group — RELOGIN REQUIRED"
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
sudo systemctl restart docker
ok "docker now uses the nvidia runtime"

step "next steps"
echo "  1) Log out and back in (or close+reopen this terminal session) so"
echo "     the 'docker' and 'input' groups become effective."
echo "  2) Build and start the server image:"
echo "       cd scriber-server && docker compose up -d --build"
echo "     (first build downloads ~5 GB and bakes the model in; takes a while)"
echo "  3) Watch warm-up: docker compose logs -f scriber-server"
echo "  4) Once /healthz is OK, run: scriber doctor"
