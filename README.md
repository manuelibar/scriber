# STT

Terminal-first, self-hosted speech-to-text for dictating into slotted terminal streams.

## What it does

- Hold right-Ctrl for one second, speak, release.
- The daemon transcribes locally through the Whisper backend at `127.0.0.1:8765`.
- Each checkpoint is immediately streamed into the selected PTY and also appended to a hidden persisted buffer.
- Right-Ctrl + right-Shift finalizes the selected stream's buffer through headless `codex exec` and saves the cleaned text to visible history. Tap right-Shift a second time while still holding right-Ctrl to paste that finalized text into the PTY.
- Right-Ctrl + M toggles command mode, where spoken captures edit the selected buffer through headless `codex exec`.
- Each stream is an STT-owned PTY session; no terminal multiplexer is required.
- Streams automatically take slots 1-9 and can be selected with right-Ctrl + F1-F9.
- `stt monitor` shows daemon stage, selected target, streams, active durable jobs, recording duration, and a live audio level meter.
- Raw WAV and JSON transcript diagnostics live under `~/.local/state/stt/transcripts` by default, not the repo root.

## Components

- `scriber-server/`: Python FastAPI + OpenAI Whisper backend.
- `scriber-client/`: Go daemon + `stt` CLI for hotkeys, audio capture, IPC, stream registry, and PTY output.
- `.private/docker-compose.yml`: generated, machine-local Compose orchestration for backend services.

## Fresh setup

Requirements: NVIDIA driver for GPU use and a Linux desktop session with PipeWire/PulseAudio.

1. Install Docker/GPU prerequisites if needed:

```bash
./setup-docker.sh
# then log out and back in if group membership changed
```

2. Install host dependencies, create private orchestration config, and install the host CLI:

```bash
./setup.sh
```

This installs the native client build dependencies, creates `.private/.env`, copies `docker-compose.private.yml.example` to `.private/docker-compose.yml`, writes the default user config if missing, and installs `~/.local/bin/stt`.

The generated Compose config uses the stable project name `stt`, NVIDIA GPU device reservations, a non-root server process, a read-only runtime filesystem, dropped Linux capabilities, a named model-cache volume, and localhost-only port publishing. Tune `.private/.env` for model, GPU count, and host port:

```bash
STT_WHISPER_MODEL=base
STT_GPU_COUNT=1
STT_SERVER_HOST=127.0.0.1
STT_SERVER_PORT=8765
BUILD_CACHE_MODEL=1
```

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
stt fix --from notes --to codex-main --last 1
stt history ls codex-main --limit 10
stt history prune --dry-run
stt detach 1
stt monitor
```

`stt attach [NAME]` starts a managed terminal, optionally labels it with `NAME`, assigns it a slot, and selects it. `stt attach --language es-ES notes` pins a stream to Spanish; locale regions are normalized to Whisper language codes. `stt attach [NAME] -- codex` starts `codex` directly inside that managed terminal. `stt detach SLOT` removes an unnamed or named stream by slot number. `stt select NAME` chooses a named stream that receives streamed checkpoints and finalized buffer paste.
`stt paste [N]` stages the last N visible, owned transcripts in the selected stream buffer; raw checkpoint diagnostics are skipped.
`stt fix --from A --to B --last N` moves the last N visible owned transcript messages from stream A's history to stream B's history and stages the fixed text in stream B's buffer. If `--from` is omitted, it defaults visibly to the active stream.
`stt history ls [STREAM]` reads persisted owned history immediately, with `--offset` and `--limit` for paging from the newest matching messages.
`stt monitor` is dashboard-only by default. Use `stt monitor --history-limit 20` to opt into a small session history window, or `--history-stream NAME` to show one stream's session history.
`stt history prune` previews transcript JSON/WAV cleanup stats and asks for confirmation unless `--force` is passed. Use filters such as `--empty`, `--failed`, `--stream NAME`, `--older-than 7d`, `--before YYYY-MM-DD`, `--keep-last 50`, and `--orphan-audio`.

Use right-Ctrl + `F1` through `F9` to select an automatically slotted stream without returning to the CLI. Use right-Ctrl + `/` to show the selected target. Use right-Ctrl + right-Shift to end and finalize the selected buffer; tap right-Shift a second time while still holding right-Ctrl to paste that finalized text. This chord does not submit a newline. Use right-Ctrl + M to toggle command mode for spoken buffer edits. Press Escape to cancel the current capture. Holding right-Ctrl for one second records to the currently selected stream, streams the checkpoint immediately, and appends it to the hidden buffer. Double-stroke right-Ctrl to start locked recording, then stroke it again to stop.

## Storage and cleanup

Default state paths:

- Config: `~/.config/stt/config.yml`
- Registry: `~/.local/state/stt/registry.json`
- Transcript diagnostics: `~/.local/state/stt/transcripts/`
- IPC socket: `$XDG_RUNTIME_DIR/stt/daemon.sock`

The `.gitignore` protects against accidental timestamped root WAV/JSON artifacts.

## Make targets

- `make setup`: create `.private/` config and install `stt`.
- `make up`: start backend services via `.private/docker-compose.yml`.
- `make down`: stop backend services.
- `make logs`: follow backend logs.
- `make daemon`: run the host STT daemon in the foreground.
- `make doctor`: run `stt doctor`.
- `make test`: run Go tests and Python compile checks.
- `make install`: build/install the host `stt` CLI.
