# STT Terminal Streams Roadmap Plan

> **For Hermes:** This is a planning-only artifact. Do not implement from this file until the user explicitly asks to execute it.

## Goal

Turn the current Scriber POC into a cleaner terminal-first STT system with:

- No transcript/audio spam in the repository root.
- A user-facing `stt` binary/command surface.
- A single private Docker Compose orchestration for backend services.
- Logical named streams/channels as the core abstraction.
- Exactly one selected stream receives the final dictated text when recording stops.
- tmux kept as the first terminal backend, but not treated as the long-term architecture boundary.
- Better live UX while speaking through partial transcript feedback and lightweight terminal UI indicators.
- A path toward future non-terminal sources/destinations such as Google Meet and Discord.

## Current context

The current checkout is `/home/esquillax/Projects/scriber`.

Repository structure today:

- Root repo: orchestration/docs/setup scripts.
- `scriber-server/`: Python FastAPI server wrapping OpenAI Whisper.
- `scriber-client/`: Go CLI/daemon handling hotkeys, audio capture, IPC, target registry, and tmux output.

Important current implementation details:

- `scriber-client/cmd/scriber/daemon.go` records audio until key release, then sends the entire PCM buffer to the server.
- `scriber-server/scriber_server/app.py` exposes only non-streaming `POST /transcribe` over raw PCM.
- `scriber-client/internal/output/registry.go` stores attached tmux panes as aliases and active target state.
- `scriber-client/internal/output/tmux.go` sends final text with `tmux send-keys -l`.
- `scriber-client/internal/persist/transcripts.go` writes WAV and JSON transcript records.
- Root docs currently mention the local daemon running with `--transcripts-dir ~/Projects/scriber`, which is why the root directory is full of timestamped `.wav` and `.json` files.
- The installed `~/.local/bin/scriber` on this machine currently points to Hermes profile dispatch, not the Go Scriber binary, so command naming/install must be handled carefully.
- There is no root-level one-command setup/orchestration contract yet. Docker exists only at the server repo level, while the user wants one private Compose surface that can start all backend services required by STT.

## Product vocabulary

Use these terms going forward:

- **STT**: the user-facing command/product identity. The repo can remain `scriber` temporarily, but installed CLI should become `stt`.
- **Stream**: a logical destination for dictated text. Examples: `codex-main`, `claude-review`, `notes`, future `meet-standup`, future `discord-lobby`.
- **Stream target / attachment**: the concrete terminal/backend endpoint for a stream. In the terminal-first MVP, a stream maps to one terminal target; dictation goes only to the currently selected stream.
- **Source**: where speech/audio comes from. First source: local mic hotkey capture. Future sources: Google Meet, Discord, uploaded audio.
- **Target/backend**: how a stream receives text. First backend: tmux pane. Future backends: PTY/terminal supervisor, focused window, clipboard, browser/Meet bot, Discord bot.
- **Preview renderer**: the UI surface that shows live feedback while speaking. First renderer can be terminal notifications/status line/log output; later richer TUI overlay.

Avoid making `tmux` part of the conceptual model. A tmux pane should be one implementation of a stream target.

## Proposed approach

Implement this in phases, with the first phase solving the annoying POC misconfigurations and later phases adding architecture without overbuilding.

Recommended priority:

1. Single private Compose orchestration, storage cleanup, and install naming.
2. Stream abstraction on top of the existing registry, still backed by tmux.
3. `stt attach [NAME]` and `stt select NAME` semantics, with exactly one active destination stream.
4. Multi-stream selection hotkeys.
5. Partial/live feedback with a pragmatic chunking approach.
6. Optional visual polish: colors, waveform/VU meter, names/status display.
7. Later: replace/de-emphasize tmux with a terminal/session supervisor backend.

The core plan should not be derailed by fancy UI. The central user experience is: “I press a hotkey, speak, and know which stream/terminal I am speaking into.”

## Phase 0: Single private Docker Compose orchestration

### Objective

Provide one root-level setup/orchestration path that starts every backend service STT needs, while keeping host-only pieces native where Linux permissions require it.

### Files likely to change

- `README.md`
- `Makefile` at repo root, or a root `justfile`/`scripts/stt-setup.sh` if Make is not preferred
- `setup.sh`
- `setup-docker.sh`
- New template: `docker-compose.private.yml.example` or `compose.stt.yml`
- Generated/private file: `.private/docker-compose.yml` (should be gitignored if it contains machine-specific paths/secrets)
- `.gitignore`
- `scriber-server/docker-compose.yml` may become an implementation detail or be referenced by the root Compose file

### Plan

1. Add a root setup command that creates a private runtime directory:
   - `.private/`
   - `.private/docker-compose.yml`
   - `.private/.env`
   - `.private/state/` only if local repo-contained state is explicitly requested; otherwise prefer `~/.local/state/stt`.

2. Make the root Compose file the single backend entry point:
   - `stt-server` / Whisper ASR service on `127.0.0.1:8765`.
   - Future optional services can be added here: monitor API, websocket preview service, Meet/Discord workers.
   - Keep GPU settings and model cache configuration here.

3. Keep the local hotkey/audio/terminal daemon as a host-native process for now.
   - Reason: the daemon needs host mic, `/dev/input/*`, tmux/terminal access, and user session permissions.
   - Compose starts backend services; `stt daemon` or a systemd user service runs the host integration.

4. Add a root `Makefile` as the main operator interface:
   - `make setup` installs/builds the host CLI and creates private Compose config.
   - `make up` runs `docker compose -f .private/docker-compose.yml up -d`.
   - `make down` stops services.
   - `make logs` follows backend logs.
   - `make doctor` runs `stt doctor`.
   - `make install` installs the `stt` CLI.

5. Update root `README.md` to document the whole setup from a fresh checkout:
   - Prerequisites.
   - `make setup`.
   - `make up`.
   - Start/enable host daemon.
   - Attach/select streams from terminals.
   - Run `stt doctor`.

### Tests / validation

- `make setup` creates `.private/docker-compose.yml` without overwriting local edits unless explicitly requested.
- `make up` starts the ASR backend.
- `curl http://127.0.0.1:8765/healthz` becomes healthy after warmup.
- `make doctor` reaches the backend and validates the host daemon path.

## Phase 1: Storage cleanup and local install sanity

### Objective

Stop writing WAV/JSON files into the repository root and make the local command identity unambiguous.

### Files likely to change

- `scriber-client/internal/config/config.go`
- `scriber-client/internal/persist/transcripts.go`
- `scriber-client/systemd/scriber-daemon.service`
- `scriber-client/README.md`
- `README.md`
- `setup.sh`
- `setup-docker.sh` if docs mention runtime paths
- `.gitignore`

### Plan

1. Change the default transcript directory from Scriber-root usage to a state directory:
   - Preferred default: `~/.local/state/stt/transcripts`
   - Backward-compatible fallback/alias can remain `~/.local/state/scriber/transcripts` only if needed.

2. Add or confirm config supports:
   - `storage.transcripts_dir`
   - `storage.registry_path`
   - Later optional `storage.preview_dir` if partial transcripts are persisted.

3. Update the daemon service so it does not pass `--transcripts-dir ~/Projects/scriber`.
   - Native service should rely on default config or explicitly use `~/.local/state/stt/transcripts`.

4. Update docs to say:
   - WAV/JSON are diagnostic artifacts.
   - They live under `~/.local/state/stt/transcripts` by default.
   - The repo root should not be used as a runtime transcript sink.

5. Add `.gitignore` protections for accidental root artifacts:
   - Timestamped `*.wav` / `*.json` capture files in root.
   - Optional `.stt/` or `transcripts/` if a local dev override is used.

6. Decide how to handle existing root spam.
   - Do not delete automatically in implementation unless user asks.
   - Provide a one-time migration command/documented cleanup path.
   - Suggested target: `/home/esquillax/.local/state/stt/transcripts/imported-from-poc/`.

### Tests / validation

- Run `go test ./...` in `scriber-client/`.
- Run `python3 -m compileall -q scriber_server` in `scriber-server/`.
- Run the built client with a temporary config and verify `config.Defaults()` points outside repo root.
- Start daemon in foreground with a temporary transcripts dir and confirm JSON/WAV are written there, not repo root.

## Phase 2: Rename command surface to `stt` without risky repo-wide churn

### Objective

Expose `stt` as the binary/command while avoiding a giant package/module rename until the architecture settles.

### Files likely to change

- `scriber-client/Makefile`
- `scriber-client/cmd/scriber/main.go` or new `scriber-client/cmd/stt/main.go`
- `setup.sh`
- `README.md`
- `scriber-client/README.md`
- `scriber-client/systemd/scriber-daemon.service`

### Plan

1. Build/install a binary named `stt`.
   - Keep Go module path as `scriber` for now to reduce churn.
   - Either move `cmd/scriber` to `cmd/stt`, or keep source path and set output binary to `dist/stt`.

2. Keep a temporary compatibility alias only if useful:
   - `scriber` may remain as an old command during transition.
   - Prefer docs and service units to use `stt`.

3. Avoid overwriting the existing `~/.local/bin/scriber` Hermes wrapper.
   - Install to `~/.local/bin/stt`.
   - Docs should warn that `scriber` is legacy and may conflict locally.

4. Rename CLI help and examples:
   - `stt daemon`
   - `stt attach [NAME]`, e.g. `stt attach workbench`
   - `stt streams`
   - `stt select NAME`, e.g. `stt select workbench`
   - `stt switch NAME` may remain as a compatibility alias for `select`
   - `stt status`
   - `stt doctor`

5. Define attach/select semantics clearly:
   - `stt attach workbench` attaches the current terminal target to stream `workbench`, creates the stream if needed, and selects it by default.
   - `stt attach` with no name generates a stable human-readable stream name or ID, attaches the current terminal to it, selects it, and prints the generated name.
   - `stt select workbench` selects an existing stream by name and requires a name argument.
   - Final dictated text goes only to the currently selected stream/terminal when recording stops.

### Tests / validation

- `make build` produces `dist/stt`.
- `dist/stt --help` shows STT naming.
- `dist/stt doctor` runs the intended Go binary, not Hermes.
- `dist/stt attach workbench` creates/selects the `workbench` stream for the current terminal when run inside a supported terminal backend.
- `dist/stt select workbench` selects that stream by name.
- Existing tests still pass.

## Phase 3: Introduce streams as the core abstraction

### Objective

Replace “attached tmux panes” as the user-facing model with named streams, while keeping tmux as the first target backend.

### Files likely to change

- `scriber-client/internal/ipc/protocol.go`
- `scriber-client/internal/output/registry.go`
- `scriber-client/internal/output/tmux.go`
- Potentially new package: `scriber-client/internal/stream/`
- `scriber-client/cmd/scriber/cli.go` or renamed `cmd/stt/cli.go`
- `scriber-client/cmd/scriber/daemon.go`
- Tests under `scriber-client/internal/...`

### Proposed data model

A stream record should contain:

- `id`: stable generated ID, e.g. `stream_...`
- `name`: human-readable name, e.g. `codex-main`
- `slot`: optional number 1-9 for hotkey selection
- `target`: the terminal/backend endpoint for this stream
- `status`: active/dead/disabled
- `attached_at`
- `last_used_at`

A target record should contain:

- `id`: stable target ID
- `stream_id`: owning stream
- `target_type`: first value `tmux`
- `target_ref`: backend-specific ref, first value tmux pane ID like `%1`
- `label`: optional terminal label, e.g. `codex`, `hermes`, `workbench-left`
- `session`: optional backend session metadata, e.g. tmux session name
- `attached_at`
- `last_seen_at`

Keep aliases backward-compatible at first by mapping old `alias` to `stream.name`.

### Plan

1. Add stream-oriented IPC types while preserving enough compatibility to avoid breaking all code at once.

2. Rename user-facing commands:
   - `attach [NAME]` should attach the current terminal target to stream `NAME`.
   - `attach` with no name should create a generated stream name/ID, select it, and print it.
   - `list` can become `streams`, with `list` as an alias.
   - `select NAME` selects active stream by name and should be the primary verb.
   - `switch NAME` can remain as an alias for `select NAME`.
   - `cycle` cycles active stream.

3. Modify registry internals to store streams rather than panes.
   - The implementation can still use tmux-specific fields inside the target metadata.

4. Make active selection stream-based.
   - Daemon should ask registry for `ActiveStream()`, then route final text only to that stream's target.
   - Dead targets should be pruned or marked dead without deleting the stream name itself.

5. Introduce a target backend interface conceptually:
   - `Alive(target) bool`
   - `SendText(target, text) error`
   - `Describe(target) string`
   - tmux implements this first.
   - Sending reports success/failure for the selected stream target in transcript metadata.

6. Keep backend extensibility simple.
   - Do not build Google Meet/Discord now.
   - Only ensure the stream model can support them later.

### Tests / validation

- Unit tests for registry attach/list/switch/cycle/detach using stream terminology.
- Unit tests for attaching named streams and selecting exactly one active destination.
- Tests for migration/loading old registry shape if backward compatibility is desired.
- Manual verification:
   - Start a tmux pane.
   - Run `stt attach workbench`.
   - Run `stt streams` and verify active marker.
   - Run `stt select workbench`.
   - Attach a second terminal under a different name and verify selecting each name routes dictation to only that terminal.

## Phase 4: Multi-stream hotkey selection

### Objective

Allow the user to select which stream they are speaking to without returning to the CLI.

### Files likely to change

- `scriber-client/internal/hotkey/keys.go`
- `scriber-client/internal/hotkey/evdev.go`
- `scriber-client/internal/hotkey/statemachine.go`
- `scriber-client/cmd/scriber/daemon.go`
- `scriber-client/internal/config/config.go`
- `scriber-client/README.md`

### Proposed UX

Start with the simplest reliable behavior:

- Hold/talk key remains right-Ctrl.
- Cycle key can remain right-Super or become configurable.
- Add stream slots 1-9.
- Press right-Ctrl + number to switch active stream by slot.
- Optionally support double-tap right-Ctrl + Tab to cycle streams, but do not block core work on this.

Recommended first version:

- `stt stream set-slot codex-main 1`
- `stt stream set-slot notes 2`
- Right-Ctrl + `1` selects stream slot 1.
- Right-Ctrl + `2` selects stream slot 2.
- Notification/status output shows selected stream name.

### Design notes

The existing FSM is focused on one talk key. Multi-key chords may be cleaner if handled outside the talk-key FSM:

- Hotkey listener emits keydown/keyup for talk key, cycle key, tab, and number keys.
- A small chord tracker tracks whether right-Ctrl is currently down.
- If right-Ctrl is down and a number key is pressed quickly, treat it as stream selection and suppress capture if appropriate.
- If right-Ctrl is held beyond the hold threshold without a number chord, treat it as recording.

This needs careful testing to avoid accidental recordings when selecting streams.

### Tests / validation

- Unit tests for chord/selection behavior.
- Existing hotkey FSM tests must keep passing.
- Manual test with two streams:
   - Select slot 1, dictate, verify text goes to stream 1 target.
   - Select slot 2, dictate, verify text goes to stream 2 target.
   - Cycle command still works.

## Phase 5: Partial/live transcript feedback

### Objective

Give the user confidence that speech is being captured before the speaking session ends.

### Important constraint

The current server uses OpenAI Whisper in a whole-buffer style. True low-latency streaming ASR is not the same as repeatedly calling Whisper on tiny fragments. We should avoid pretending this is solved by simply chunking every few words.

### Recommended staged approach

#### 5A: Immediate capture feedback, no ASR streaming yet

First add feedback that recording is active:

- Show active stream name.
- Show elapsed recording time.
- Show simple audio level / VU meter from PCM RMS.
- Show color per selected stream/slot.

This proves “the system hears me” without needing streaming transcription.

Implementation options:

- Desktop notifications are easy but too noisy for continuous feedback.
- Terminal status output from daemon logs is simple but may not be visible if user is walking around.
- A lightweight `stt monitor` TUI/CLI can connect to daemon IPC and show state.
- If inside tmux, a status-line integration could be added later.

FFmpeg note:

- FFmpeg is excellent for audio conversion, filtering, silence detection, and waveform generation.
- For live capture UI inside the Go daemon, the current miniaudio/malgo buffer already has PCM samples, so a simple RMS/VU meter in Go is likely less work than shelling out to FFmpeg.
- FFmpeg can still be useful for later diagnostics, saved waveform rendering, or normalizing audio files.

#### 5B: Pseudo-streaming partial text

Add optional chunked transcription while recording:

- Maintain a rolling PCM buffer while recording.
- Every N milliseconds, send the latest chunk/window to server for partial transcription.
- Suggested initial interval: 1000-1500 ms, not every 3 words or 15 letters.
- Use a rolling overlap window to reduce boundary artifacts, e.g. last 4-8 seconds of audio.
- Mark partial text as provisional and do not inject it as final command text unless confidence and deduping are good.
- On stop, perform final transcription over full audio and replace/commit the final text.

Potential UX:

- While speaking, preview partial text in `stt monitor` or tmux status area.
- Only send final text to the target terminal after release.
- Later, support “live insert” mode for notes, but default should avoid editing terminal prompts incorrectly.

#### 5C: True streaming ASR backend later

For a better long-term solution, evaluate a streaming-capable backend:

- faster-whisper with VAD/chunking.
- whisper.cpp streaming examples.
- sherpa-onnx streaming ASR.
- NVIDIA Riva or other local streaming stack if GPU is available.

Do not migrate ASR backend in the first refactor unless the user explicitly prioritizes streaming quality over architecture cleanup.

### Files likely to change

- `scriber-client/internal/audio/capture.go`
- `scriber-client/cmd/scriber/daemon.go`
- `scriber-client/internal/ipc/protocol.go`
- `scriber-client/internal/ipc/server.go`
- `scriber-client/internal/ipc/client.go`
- `scriber-client/internal/asr/client.go`
- `scriber-server/scriber_server/app.py` if adding `/transcribe-partial` or metadata flags
- Potential new packages:
   - `scriber-client/internal/preview/`
   - `scriber-client/internal/meter/`

### Tests / validation

- Unit test RMS/audio meter calculations from synthetic PCM.
- Unit test partial deduping/preview state if implemented.
- Manual test:
   - Start `stt monitor`.
   - Hold right-Ctrl and speak.
   - Verify monitor shows active stream, elapsed time, level meter, and provisional transcript if enabled.
   - Release and verify final transcript goes only to the selected stream's terminal.

## Phase 6: Visual stream UI polish

### Objective

Make it obvious which stream is selected and whether audio is being captured, without turning this phase into a large TUI project.

### Proposed features

1. Color per stream slot.
   - Slot 1 blue, slot 2 green, slot 3 yellow, etc.
   - Use ANSI colors in CLI/TUI output.
   - Keep color configurable later if needed.

2. `stt monitor` command.
   - Shows active stream name.
   - Shows slot number and color.
   - Shows recording/idle/transcribing state.
   - Shows audio level meter.
   - Shows latest final transcript and optional partial transcript.

3. Optional tmux status integration later.
   - Expose a small command like `stt status-line` that prints compact status for tmux status-right.
   - This keeps tmux as an integration, not the core architecture.

### Tradeoff

Do not implement an ambitious overlay/window picker yet. A simple monitor/status UI is enough for the next step.

## Phase 7: Terminal backend beyond tmux, not now but design for it

### Objective

Stop depending conceptually on tmux while keeping current implementation practical.

### Why not remove tmux immediately

Directly writing to arbitrary terminals is hard and environment-dependent:

- Need PTY ownership or shell integration.
- Need to know where to inject input safely.
- Focused-window typing has Wayland/X11/security complications.
- Terminal locking/session supervision needs a more deliberate architecture.

### Near-term compromise

Keep tmux backend, but hide it behind target interfaces and stream abstractions.

### Future options

1. PTY supervisor backend:
   - `stt run --stream codex-main -- codex`
   - STT owns the PTY and can safely inject input.
   - This may become the best tmux-free terminal path.

2. Shell integration backend:
   - Terminal/shell sources an integration script.
   - Script connects to daemon and accepts injected text.
   - More setup, but less dependency on tmux.

3. Focused-window backend:
   - Type into focused GUI window.
   - Useful but less safe for command prompts.
   - Wayland support may require compositor-specific APIs.

4. Clipboard backend:
   - Put final transcript on clipboard.
   - Very robust fallback, not as seamless.

## Step-by-step implementation order

### Milestone 0: Root Compose and setup contract

1. Add root `Makefile` with `setup`, `up`, `down`, `logs`, `doctor`, and `install` targets.
2. Add `.private/` to `.gitignore` and create a Compose template that `make setup` copies into `.private/docker-compose.yml`.
3. Wire root Compose to start the Whisper backend at `127.0.0.1:8765`.
4. Update root `README.md` so a fresh machine can get to a working STT setup from the root directory.
5. Verify `make up`, backend health, and `make doctor`.

### Milestone 1: POC cleanup

1. Update storage defaults away from repo root.
2. Update systemd service and docs.
3. Add root artifact ignore rules.
4. Verify tests.
5. Manually verify no new captures go into repo root.

### Milestone 2: `stt` command

1. Build/install binary as `stt`.
2. Update service to use `stt daemon`.
3. Update docs/examples.
4. Verify `stt doctor` calls Go binary.

### Milestone 3: Streams over tmux

1. Add stream data model and registry tests.
2. Add target/attachment data model so each stream has one terminal target in the MVP.
3. Migrate or adapt registry persistence.
4. Update IPC protocol.
5. Update commands from panes/aliases toward `stt attach [NAME]`, `stt select NAME`, and `stt streams`.
6. Keep tmux target backend under the hood.
7. Verify attach/list/select/cycle with tmux and routing to only the selected stream.

### Milestone 4: Stream slot hotkeys

1. Add stream slot config/model.
2. Add CLI command to assign/list slots.
3. Add chord tracking for right-Ctrl + number.
4. Add tests for no accidental recording during stream selection.
5. Verify multi-target dictation manually.

### Milestone 5: Live feedback MVP

1. Add daemon state updates for active stream, recording duration, and level meter.
2. Expose state over IPC.
3. Add `stt monitor` or enhanced `stt status --watch`.
4. Add colors by stream slot.
5. Optionally add partial transcript preview behind config flag.

### Milestone 6: Partial transcript preview

1. Add rolling audio chunk extraction while recording.
2. Add partial ASR request path or reuse existing endpoint carefully.
3. Add dedupe/provisional preview logic.
4. Display provisional text only in monitor/status UI at first.
5. Keep final insertion based on full final transcript.

## Files likely to change overall

Root:

- `README.md`
- `.gitignore`
- `Makefile`
- `docker-compose.private.yml.example` or `compose.stt.yml`
- `.private/docker-compose.yml` generated locally, gitignored
- `.private/.env` generated locally, gitignored
- `setup.sh`
- `setup-docker.sh`

Client:

- `scriber-client/Makefile`
- `scriber-client/README.md`
- `scriber-client/systemd/scriber-daemon.service`
- `scriber-client/cmd/scriber/main.go`
- `scriber-client/cmd/scriber/cli.go`
- `scriber-client/cmd/scriber/daemon.go`
- `scriber-client/cmd/scriber/doctor.go`
- `scriber-client/internal/config/config.go`
- `scriber-client/internal/hotkey/keys.go`
- `scriber-client/internal/hotkey/evdev.go`
- `scriber-client/internal/hotkey/statemachine.go`
- `scriber-client/internal/output/registry.go`
- `scriber-client/internal/output/tmux.go`
- `scriber-client/internal/ipc/protocol.go`
- `scriber-client/internal/ipc/server.go`
- `scriber-client/internal/ipc/client.go`
- `scriber-client/internal/asr/client.go`
- `scriber-client/internal/audio/capture.go`
- `scriber-client/internal/persist/transcripts.go`
- New possible package: `scriber-client/internal/stream/`
- New possible package: `scriber-client/internal/target/`
- New possible package: `scriber-client/internal/preview/`
- New possible package: `scriber-client/internal/meter/`

Server:

- `scriber-server/scriber_server/app.py`
- `scriber-server/scriber_server/asr.py`
- `scriber-server/README.md`

## Validation checklist

Before considering this refactor complete:

- `go test ./...` passes in `scriber-client/`.
- `python3 -m compileall -q scriber_server` passes in `scriber-server/`.
- `make setup` creates the private Compose configuration and installs/builds the host CLI.
- `make up` starts backend services through `.private/docker-compose.yml`.
- Root `README.md` explains full setup, service startup, attach/select workflow, and diagnostics.
- `stt doctor` runs the Go STT binary, not Hermes.
- Fresh capture writes WAV/JSON under `~/.local/state/stt/transcripts`, not repo root.
- `stt attach NAME` works in a tmux pane, creates/selects the stream, and attaches the current terminal target.
- `stt attach` with no name generates and prints a stream name/ID, selects it, and attaches the current terminal target.
- `stt streams` shows active stream and slot metadata.
- `stt select NAME` selects the active stream and requires a valid stream name.
- Multiple terminals can be attached as separate named streams, but only the selected stream receives the final dictated text.
- Right-Ctrl + number selects stream by slot without accidentally inserting/recording.
- Holding right-Ctrl records to the selected stream.
- The UI shows active stream and recording feedback while speaking.
- Final transcript is inserted only into the target attached to the selected stream.

## Risks and tradeoffs

- **Streaming ASR complexity:** True streaming is a different problem than final transcription. Start with audio-level feedback and provisional previews before promising live word-by-word insertion.
- **Terminal injection safety:** Removing tmux entirely requires owning/supervising PTYs or using shell integrations. Keep tmux as backend v1 while designing abstractions correctly.
- **Hotkey ambiguity:** Right-Ctrl is both talk key and chord modifier. Tests must ensure right-Ctrl + number does not trigger accidental capture.
- **Command naming conflict:** The current machine has `~/.local/bin/scriber` as a Hermes wrapper. Installing `stt` avoids that conflict.
- **Compose boundary:** Docker Compose should own backend services, but the hotkey/audio/terminal daemon should stay host-native until there is a safe container permissions story.
- **Wrong-destination safety:** Since the user may be walking around away from the screen, `stt select NAME`, stream status, colors, and notifications must make the selected destination obvious before recording.
- **Overbuilding UI:** Colors, waveforms, and labels are useful, but they should support the core loop rather than delaying stream/target correctness.
- **Persistence migration:** Existing registry/transcript files may use old naming. Plan compatibility or provide a documented reset/migration path.

## Open questions

1. Should the default state namespace be `~/.local/state/stt` or keep `~/.local/state/scriber` internally while exposing `stt` to users?
2. Should final text continue to be inserted only after release, with partial text shown only as preview, or should there eventually be a live-insert mode?
3. What should the first non-tmux backend be: PTY supervisor, shell integration, clipboard, or focused-window typing?
4. Should streams be globally named, or scoped by project/session?
5. How much backward compatibility is needed for existing `scriber` commands and registry files?
6. Should `.private/docker-compose.yml` be generated from a committed template, or should the committed file itself be safe and generic with only `.private/.env` ignored?
7. If `stt attach NAME` is run from a second terminal for an existing stream name, should it replace the old target, fail with a clear message, or require `--replace`?

## Recommended next execution target

Start with Milestone 0, Milestone 1, and Milestone 2 together:

- Add root `Makefile` / private Compose setup and root README setup docs.
- Clean storage defaults and docs.
- Install/build `stt` without touching the existing Hermes `scriber` wrapper.
- Keep behavior otherwise unchanged except command naming and setup orchestration.

Then implement Milestone 3 immediately after so `stt attach workbench`, `stt select workbench`, generated stream names, and selected-stream-only routing are working.
