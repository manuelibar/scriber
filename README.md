# STT / Scriber

Terminal-first, self-hosted speech-to-text for dictating into named streams. The repo is still named `scriber`, but the user-facing command is `stt`.

## What it does

- Hold right-Ctrl, speak, release.
- The daemon transcribes locally through the Whisper backend at `127.0.0.1:8765`.
- Final text is inserted into exactly one selected stream.
- Each stream is an STT-owned PTY session; no terminal multiplexer is required.
- Streams can be assigned slots 1-9 and selected with right-Ctrl + number.
- `stt monitor` shows selected stream, recording duration, and a live audio level meter.
- Raw WAV and JSON transcript diagnostics live under `~/.local/state/stt/transcripts` by default, not the repo root.

## Components

- `scriber-server/`: Python FastAPI + OpenAI Whisper backend.
- `scriber-client/`: Go daemon + `stt` CLI for hotkeys, audio capture, IPC, stream registry, and PTY output.
- `.private/docker-compose.yml`: generated, machine-local Compose orchestration for backend services.

## Fresh setup

Requirements: Docker, NVIDIA driver + `nvidia-container-toolkit` for GPU use, PipeWire/PulseAudio, `input` group access for evdev hotkeys, and either Go+gcc or Docker for building the client.

1. Install Docker/GPU prerequisites if needed:

```bash
./setup-docker.sh
# then log out and back in if group membership changed
```

2. Create private orchestration config and install the host CLI:

```bash
make setup
```

This creates `.private/.env`, copies `docker-compose.private.yml.example` to `.private/docker-compose.yml` without overwriting local edits, and installs `~/.local/bin/stt`. It intentionally does not touch the existing `~/.local/bin/scriber` Hermes wrapper.

3. Install and start the user services:

```bash
make services-start
make logs
curl http://127.0.0.1:8765/healthz
```

4. Run diagnostics:

```bash
stt doctor
```

The hotkey/audio/PTY daemon stays host-native because it needs host mic, `/dev/input/*`, and user-session access. `make services-install` installs user services for the backend and daemon; `make services-start` starts them.

## Daily terminal workflow

Start a managed terminal stream:

```bash
stt attach codex-main
```

This opens a shell inside an STT-owned PTY. Run your terminal app inside it, then speak into the selected stream:

```bash
codex
```

From another terminal, create or manage more streams:

```bash
stt attach notes
stt stream set-slot codex-main 1
stt stream set-slot notes 2
stt streams
stt select codex-main
stt cycle
stt monitor
```

`stt attach NAME` starts a managed terminal, registers it as stream `NAME`, and selects it. `stt attach NAME -- codex` starts `codex` directly inside that managed terminal. `stt select NAME` chooses the one stream that receives final dictated text.

Use right-Ctrl + `1` through `9` to select a slotted stream without returning to the CLI. Holding right-Ctrl still records to the currently selected stream.

## Storage and cleanup

Default state paths:

- Config: `~/.config/stt/config.yml`
- Registry: `~/.local/state/stt/registry.json`
- Transcript diagnostics: `~/.local/state/stt/transcripts/`
- IPC socket: `$XDG_RUNTIME_DIR/stt/daemon.sock`

If older POC captures exist in this repo root, move them manually instead of deleting them automatically:

```bash
mkdir -p ~/.local/state/stt/transcripts/imported-from-poc
mv ~/Projects/scriber/*.wav ~/Projects/scriber/*.json ~/.local/state/stt/transcripts/imported-from-poc/ 2>/dev/null || true
```

The `.gitignore` also protects against accidental timestamped root WAV/JSON artifacts.

## Make targets

- `make setup`: create `.private/` config and install `stt`.
- `make up`: start backend services via `.private/docker-compose.yml`.
- `make down`: stop backend services.
- `make logs`: follow backend logs.
- `make doctor`: run `stt doctor`.
- `make test`: run Go tests and Python compile checks.
- `make install`: build/install the host `stt` CLI.
- `make services-install`: install and enable user services.
- `make services-start`: start backend and daemon user services.

## Status

Implemented now: private Compose backend orchestration, `stt` CLI install, STT state defaults, STT-owned PTY streams, selected-stream-only routing, stream slot hotkeys, live monitor/VU meter, and user services. Future work: partial transcript preview and optional clipboard/Meet/Discord targets.
