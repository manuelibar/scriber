# scriber

Self-hosted, push-to-talk dictation that targets a tmux pane. Built to dictate prompts into Claude Code (or any TUI) running inside tmux.

## Why

Wispr Flow has no Linux client. This is a minimal, self-hosted equivalent that focuses on one workflow: speak → text appears in a chosen tmux pane, no Enter, you review and submit.

Inference runs locally on a NVIDIA GPU using `nvidia/parakeet-tdt-0.6b-v2` (English-only). No API costs.

## Components

```
scriber/
├── scriber-server/    # Python — FastAPI + NeMo Parakeet (independent repo)
└── scriber-client/    # Go — daemon + CLI (independent repo)
```

The two are separate repos so they can be released independently. After you push them to remotes, formalize as submodules — see `.gitignore` for the commands.

## Install

Two paths. The server can run native or in Docker; the client is always a host-installed Go binary (it talks to the host's tmux, mic, and `/dev/input/*`).

### Path A — Docker server + native client (recommended for distribution)

Requirements: NVIDIA driver, Docker, tmux, pipewire-pulse, and `nvidia-container-toolkit` (so `--gpus` works).

```bash
# one-shot installer for Docker + nvidia-container-toolkit + group membership:
./setup-docker.sh
# then LOG OUT and back in (so the 'docker' and 'input' groups become effective)

# server (image build downloads model — first build is slow, ~5 GB):
cd scriber-server
docker compose up -d --build
docker compose logs -f scriber-server   # watch warm-up

# client (uses Docker just to build — output is a host binary):
cd ../scriber-client
make build-docker
make install                            # copies dist/scriber to ~/.local/bin/
# or natively, if you have Go + gcc on the host:
make build install
```

### Path B — native server + native client

Requirements: NVIDIA driver, Go 1.23+, gcc / build-essential, [`uv`](https://github.com/astral-sh/uv), tmux, pipewire-pulse.

```bash
./setup.sh
```

`setup.sh` installs system packages, creates a Python 3.12 venv with NeMo + Parakeet, builds the Go client, drops systemd user units, and enables them. See `scriber-server/README.md` and `scriber-client/README.md` for per-repo manual steps.

### Required regardless of path

```bash
sudo usermod -aG input $USER     # then log out / log in (one-time)
```

evdev needs `input` group membership to read keyboard devices.

## Workflow

```bash
tmux new -s work

# in a tmux pane:
scriber attach --alias claude-main
claude

# split tmux: Ctrl-b "
# in the new pane:
scriber attach --alias claude-aux
claude

scriber list
# active → claude-main (%1)
#         claude-aux  (%3)

# anywhere on the desktop, hold right-Ctrl and speak:
# → text appears in claude-main's input box (no Enter — you review & submit)

# switch active target:
#   tap right-Super (global hotkey) — notification shows new active
#   or: scriber switch claude-aux

# pane closed / claude exited → scriber auto-detaches with notification
```

Lock-toggle: double-tap right-Ctrl to start a locked recording, single-tap to stop. Same as Wispr Flow.

## Troubleshooting

- `scriber doctor` — runs every check and prints actionable fixes.
- `journalctl --user -u scriber-server -f` — server logs (native path).
- `docker compose logs -f scriber-server` — server logs (Docker path).
- `journalctl --user -u scriber-daemon -f` — client/daemon logs.
- `~/.local/state/scriber/transcripts/*.json` — failsafe per-transcript records (always written, even when output fails).

## Status

MVP. v1 supports tmux output only. Deferred to v2: type-into-focused-window, clipboard mode, LLM cleanup, streaming long-form, screen multiplexer, click-overlay window picker.
