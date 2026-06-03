# Fault-Tolerant Scriber Workflow

Status: Approved

Approved: 2026-05-29

Date: 2026-05-29

## Initial Context

This specification starts from the incident described in
[STT Daemon Stuck In Transcribing](../postmortem/2026-05-29-stuck-transcribing.md).
That postmortem documents a daemon stuck in `Transcribing`, likely before audio
was persisted, and motivates a workflow that can recover from failures in every
intermediate step.

## Goals

- Keep hotkey handling responsive even when audio, ASR, notification, history,
  or PTY delivery work is slow or stuck.
- Make every meaningful intermediate artifact durable enough to resume,
  retry, inspect, or fix after a failure.
- Model the daemon as communicating sequential processes: independent workers
  communicate by explicit messages over bounded channels or durable queues.
- Preserve terminal-first dictation into slotted PTY streams.
- Support a shortcut grammar where push-to-talk, locked dictation, slot
  selection, target query, cancel, and fix commands compose without
  interfering with each other.

## Non-Goals

- Removing text already pasted into an incorrect PTY stream.
- Replacing the local Whisper backend.
- Requiring a distributed broker when an in-process channel and local durable
  spool can satisfy the same recovery property.

## User Experience

The final shortcut experience must provide:

- Push-to-talk: hold the talk key for at least one full second, speak, and
  release to finalize.
- Locked recording: double-stroke the talk key to start recording without
  holding it, then stroke the talk key again to stop and finalize.
- Slot switching: use a talk-key chord plus a function key to select a stream.
  For example, talk key + `F1` selects slot 1.
- Current stream query: use a talk-key chord plus a query key to report the
  selected stream.
- Fix: move the last N transcript messages from one stream history to another
  stream history and stage the fixed text into the destination buffer.
  Removing already-pasted text from the wrong PTY is out of scope.

The talk key must not consume unrelated shortcuts. It acts as a local gesture
prefix only until the gesture recognizer has enough information to classify the
input as push-to-talk, locked recording, slot selection, target query, cancel,
or ordinary keyboard use.

## Shortcut Grammar

The gesture recognizer is a sequential process that receives raw key events and
emits semantic commands. It must not perform audio, registry, notification, or
PTY work inline.

Suggested defaults:

- Talk key: `KEY_RIGHTCTRL`
- Cancel key: `KEY_ESC`
- Slot keys: `KEY_F1` through `KEY_F9`, mapped to slots 1 through 9
- Query key: `KEY_SLASH`

Timing parameters should be configurable:

- Hold threshold: `1000ms`
- Double-stroke window: `300ms`
- Chord window: from talk-key down until talk-key up, or until a semantic chord
  is emitted

Gesture rules:

1. Talk key down starts a pending gesture. No recording starts yet.
2. If the talk key remains down for the hold threshold and no chord key was
   observed, emit `StartMomentaryCapture`.
3. If a momentary capture is active, talk key up emits `FinalizeCapture`.
4. If talk key down and up both happen before the hold threshold, treat it as a
   tap candidate.
5. If a second talk-key tap arrives within the double-stroke window, emit
   `ToggleLockedCapture`.
6. If a slot function key is pressed while the talk key is down, emit
   `SelectSlot(slot)` and cancel the pending capture gesture. `KEY_F1` maps to
   slot 1, `KEY_F2` maps to slot 2, and so on through `KEY_F9`.
7. If the query key is pressed while the talk key is down, emit
   `ReportActiveStream` and cancel the pending capture gesture.
8. If the cancel key is pressed while a capture is active, emit
   `DiscardCapture`.
9. Once a chord is emitted, the matching talk-key up is suppressed by the
   gesture recognizer and must not finalize or start capture.

This grammar prevents a held talk key from interfering with slot chords or
target query chords. Chords win before the hold threshold. After the hold
threshold, the key press is owned by capture until release or cancel.

## CSP Architecture

The daemon should be decomposed into small sequential processes. Each process
owns its state and communicates with the others only through messages.

Required processes:

- `KeyEventReader`: reads device events and publishes raw key events.
- `GestureRecognizer`: converts raw key events into semantic commands.
- `CommandRouter`: validates commands, assigns IDs, and routes them.
- `Recorder`: owns microphone start, streaming PCM chunks, stop, and discard.
- `CaptureSpooler`: persists in-flight audio chunks and capture metadata.
- `Finalizer`: turns completed captures into transcript jobs.
- `ASRWorker`: sends audio to ASR and records transcription results.
- `DeliveryWorker`: streams checkpoint text and appends it to the selected
  stream buffer.
- `CommandWorker`: applies spoken command captures to a specific stream buffer.
- `BufferFinalizationWorker`: serializes end-buffer and paste-finalized jobs,
  finalizes staged buffer text through Codex before visible history
  persistence, and keeps the buffer intact on finalization or persistence
  failure.
- `HistoryStore`: records transcript status, stream ownership, and fix
  events.
- `StreamRegistry`: owns stream selection, slot assignment, target liveness,
  and active-stream state.
- `NotificationWorker`: sends desktop notifications with bounded timeouts.
- `MonitorPublisher`: serves monitor state from snapshots rather than blocking
  on workers.

Channels must be bounded. On overload, the daemon should prefer explicit
backpressure, coalescing, or dropped notifications over blocking the key event
path.

## Durable Workflow

Every capture should move through durable stages with a stable `capture_id`:

1. `PendingGesture`: shortcut recognition only, no durable artifact required.
2. `Recording`: create `captures/<capture_id>/capture.json` and append PCM
   chunks to `audio.inflight.pcm`.
3. `StoppingCapture`: request recorder stop through a message and keep the
   monitor responsive while waiting.
4. `AudioFinalized`: close the inflight PCM file and write a WAV or finalized
   PCM manifest.
5. `QueuedForASR`: persist an ASR job referencing the finalized audio.
6. `Transcribed`: persist transcript text, raw ASR output, timing, and errors.
7. `QueuedForDelivery`: persist intended stream and target at delivery time.
8. `Buffered`: persist that dictated text has been staged in the stream buffer.
9. `QueuedForCommand`: persist a spoken command targeting a stream buffer.
10. `ApplyingCommand`: run the command-mode buffer edit.
11. `CommandApplied`: persist command-mode success.
12. `Delivered`: persist explicit PTY delivery success for direct paste/fix
   style operations.
13. `Failed`: persist the failed stage, error, and retry eligibility.

Startup recovery must scan durable captures and jobs:

- `Recording` or `StoppingCapture` with an inflight PCM file becomes
  `AudioFinalized` if enough audio exists, otherwise `Failed`.
- `AudioFinalized` or `QueuedForASR` becomes an ASR retry candidate.
- Dictation `Transcribed` or `QueuedForDelivery` becomes a delivery retry
  candidate.
- Command `Transcribed`, `QueuedForCommand`, or `ApplyingCommand` becomes a
  command retry candidate.
- `Buffered`, `CommandApplied`, and `Delivered` remain immutable except for
  later fix or command metadata.

The monitor state should expose the current stage and age of each active job.
The UI should never collapse `StoppingCapture`, `SavingAudio`, `Transcribing`,
and `Delivering` into a single ambiguous state.

## Fix Workflow

Fixing operates on transcript history, not on terminal screen state.

Required behavior:

1. User requests a fix of the last N messages from source stream A to
   destination stream B.
2. `HistoryStore` selects the last N visible, non-empty transcript messages
   owned by stream A.
3. A `FixMessages` command records a history mutation:
   `from_stream=A`, `to_stream=B`, `message_ids=[...]`.
4. `DeliveryWorker` stages the fixed text in stream B's current buffer.
5. Any previously streamed or pasted text in stream A remains in the PTY. The
   history view marks those messages as fixed out of A and into B.

Possible CLI shape:

```bash
stt fix --from notes --to codex-main --last 3
stt fix --to codex-main --last 1
```

If `--from` is omitted, the command may default to the active stream at the time
the selected messages were delivered, but the exact default must be visible in
the confirmation or monitor output.

## State Ownership Rules

- The recorder owns microphone state and never calls ASR or PTY delivery.
- The stream registry owns active stream selection and slot metadata.
- Transcript history is append-only except for explicit fix records.
- Notifications are best-effort and must be safe to drop.
- Monitor reads must use snapshots and must not call slow liveness checks inline.
- Shared mutable state across workers is forbidden unless it is behind a single
  owning process that receives commands sequentially.

## Required ADRs

Implementation must produce ADRs for the architectural decisions derived from
this spec. Each ADR should cite this spec and the originating postmortem.

Required ADRs:

- `docs/adr/0001-communicating-sequential-processes-daemon.md`: decide the
  process boundaries, ownership rules, channel contracts, and backpressure
  behavior for the daemon.
- `docs/adr/0002-shortcut-gesture-grammar.md`: decide the push-to-talk,
  locked-recording, slot-selection, target-query, cancel, and chord-suppression
  semantics, including `KEY_RIGHTCTRL + KEY_F1..KEY_F9` slot selection.
- `docs/adr/0003-durable-capture-spool-and-recovery.md`: decide the on-disk
  capture layout, `capture_id` lifecycle, inflight audio recovery, and startup
  scan behavior.
- `docs/adr/0004-transcript-job-state-machine.md`: decide the durable ASR and
  delivery states, retry eligibility, failed-record shape, and monitor-visible
  stage names.
- `docs/adr/0005-stream-registry-and-delivery-ownership.md`: decide how active
  stream selection, slot assignment, liveness checks, PTY delivery, and monitor
  snapshots are owned without blocking unrelated work.
- `docs/adr/0006-transcript-history-fixes.md`: decide the append-only
  history model, fix record shape, source/destination semantics, and CLI
  behavior for moving the last N messages between streams.
- `docs/adr/0007-best-effort-notifications.md`: decide notification queueing,
  coalescing, timeout, and drop behavior so notifications cannot block hotkey
  processing.

These ADRs do not need to be written before all implementation starts, but the
ADR for a decision area must be written before or alongside the code that
implements that area.

## Acceptance Criteria

- A blocked microphone stop does not block slot selection, target query, cancel,
  monitor, or shutdown commands.
- A daemon restart can recover an in-flight audio file into a failed or queued
  transcript record.
- An ASR timeout leaves a durable failed transcript record with the audio path.
- A checkpoint streaming failure leaves transcript diagnostics available and
  keeps the hidden buffer available for retry or fixes.
- Notifications cannot delay key gesture processing.
- Stream liveness checks cannot hold the registry lock while doing I/O.
- The shortcut grammar passes tests for hold, double-stroke lock, slot chord,
  target query chord, cancel, and suppression of the chord's talk-key release.
- Ending a buffer runs Codex finalization before visible history persistence,
  and a queued finalized-buffer paste cannot overtake its preceding
  finalization.
- Fixing moves history ownership for the last N messages and stages the text
  in the destination buffer without attempting to edit the source PTY.
- The required ADRs exist for every implemented decision area and link back to
  this spec.

## Implementation Order

1. Write the relevant ADR before or alongside each implementation slice.
2. Introduce semantic command messages and isolate the gesture recognizer from
   daemon work.
3. Add asynchronous bounded notifications.
4. Split capture finalization from the main action loop and publish explicit
   stage states.
5. Add in-flight audio spooling and startup recovery.
6. Persist transcript job stages and make ASR/delivery retryable.
7. Add fix commands and history mutation records.
8. Move registry liveness checks outside locks and add IPC client timeouts.
