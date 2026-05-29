#!/usr/bin/env bash
# stt: Docker prereqs installer.
# Installs Docker Engine from Docker's official apt repository, then installs
# nvidia-container-toolkit and configures the rootful Docker runtime for GPU
# passthrough.
#
# Requires sudo. Idempotent.
# When done, log out and back in so 'docker' group membership takes effect.

set -euo pipefail

step() { printf "\n\033[1;36m== %s ==\033[0m\n" "$*"; }
ok()   { printf "  \033[32m✓\033[0m %s\n" "$*"; }
warn() { printf "  \033[33m!\033[0m %s\n" "$*"; }
fail() { printf "  \033[31m✗\033[0m %s\n" "$*"; exit 1; }

step "Docker Engine apt repository"
source /etc/os-release
DOCKER_OS="ubuntu"
if [[ "${ID:-}" == "debian" ]]; then
    DOCKER_OS="debian"
fi
CODENAME="${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"
if [[ -z "$CODENAME" ]]; then
    fail "could not determine Docker apt codename from /etc/os-release"
fi

sudo apt-get update -qq
sudo apt-get install -y ca-certificates curl gnupg
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL "https://download.docker.com/linux/$DOCKER_OS/gpg" -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
cat <<EOF | sudo tee /etc/apt/sources.list.d/docker.sources >/dev/null
Types: deb
URIs: https://download.docker.com/linux/$DOCKER_OS
Suites: $CODENAME
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF
ok "Docker apt repository configured for $DOCKER_OS/$CODENAME"

step "Docker Engine"
for pkg in docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc; do
    sudo apt-get remove -y "$pkg" >/dev/null 2>&1 || true
done
sudo apt-get update -qq
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
if command -v systemctl >/dev/null 2>&1; then
    sudo systemctl enable --now docker
fi
ok "docker: $(docker --version)"
ok "docker compose: $(docker compose version)"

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
    curl -fsSL https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list \
        | sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' \
        | sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list >/dev/null
    sudo apt-get update -qq
    sudo apt-get install -y nvidia-container-toolkit
fi
ok "nvidia-ctk: $(nvidia-ctk --version | head -1)"

step "docker runtime configuration"
sudo nvidia-ctk runtime configure --runtime=docker
if command -v systemctl >/dev/null 2>&1; then
    sudo systemctl restart docker
    ok "Docker restarted with NVIDIA runtime configuration"
else
    warn "Docker runtime configuration updated; restart Docker manually before starting STT"
fi

step "docker socket"
if [[ -S /var/run/docker.sock ]]; then
    ok "rootful docker socket available at /var/run/docker.sock"
else
    warn "rootful Docker socket is not available yet. Start Docker manually, then rerun: docker info"
fi

step "next steps"
echo "  1) Log out and back in (or close+reopen this terminal session) so"
echo "     the 'docker' and 'input' groups become effective."
echo "  2) From the repo root, create private config and install the CLI:"
echo "       make setup"
echo "  3) Start STT:"
echo "       stt start"
echo "  4) Once startup completes, run: stt doctor"
