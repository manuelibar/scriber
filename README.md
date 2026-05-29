# STT / Scriber

Terminal-first, self-hosted speech-to-text for dictating into slotted terminal streams. The repo is still named `scriber`, but the user-facing command is `stt`.

## What it does

- Hold right-Ctrl for one second, speak, release.
- The daemon transcribes locally through the Whisper backend at `127.0.0.1:8765`.
- Final text is inserted into exactly one selected stream.
- Each stream is an STT-owned PTY session; no terminal multiplexer is required.
- Streams automatically take slots 1-9 and can be selected with right-Ctrl + number.
- `stt monitor` shows daemon state, selected target, streams, monitor-session transcript history, recording duration, and a live audio level meter.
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

3. Start STT:

```bash
stt start
```

This creates missing private backend config, starts the Docker backend, waits for `127.0.0.1:8765/healthz`, and starts the host daemon in the background. The daemon log is written to `~/.local/state/stt/daemon.log`.

4. Run diagnostics:

```bash
stt doctor
```

The hotkey/audio/PTY daemon stays host-native because it needs host mic, `/dev/input/*`, and user-session access. This project does not install or enable user services; start STT explicitly with `stt start` when you need it.

5. Stop STT:

```bash
stt shutdown
```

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
stt monitor --once
stt select codex-main
stt cycle
stt paste
stt history prune --dry-run
stt detach 1
stt monitor
```

`stt attach [NAME]` starts a managed terminal, optionally labels it with `NAME`, assigns it a slot, and selects it. `stt attach [NAME] -- codex` starts `codex` directly inside that managed terminal. `stt detach SLOT` removes an unnamed or named stream by slot number. `stt select NAME` chooses a named stream that receives final dictated text.
`stt paste [N]` replays the last N non-empty transcripts into the selected stream; without N it pastes the latest one.
`stt monitor` starts its transcript history at monitor launch, keeps the stats/stream header visible, and shows a sliding history window under each attached terminal. Use `stt monitor --history-limit 20` to keep only 20 session records, `--history-limit 0` to hide history, or `--history-stream NAME` to show one stream's session history.
`stt history prune` previews transcript JSON/WAV cleanup stats and asks for confirmation unless `--force` is passed. Use filters such as `--empty`, `--failed`, `--stream NAME`, `--older-than 7d`, `--before 2026-05-01`, `--keep-last 50`, and `--orphan-audio`.

Use right-Ctrl + `1` through `9` to select an automatically slotted stream without returning to the CLI. Use right-Ctrl + `0` to show the selected target. Press Escape to cancel the current capture. Holding right-Ctrl for one second records to the currently selected stream.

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
- `make daemon`: run the host STT daemon in the foreground.
- `make doctor`: run `stt doctor`.
- `make test`: run Go tests and Python compile checks.
- `make install`: build/install the host `stt` CLI.

## Status

Implemented now: private Compose backend orchestration, `stt` CLI install, STT state defaults, STT-owned PTY streams, selected-stream-only routing, stream slot hotkeys, and live monitor/VU meter. Future work: partial transcript preview and optional clipboard/Meet/Discord targets.
