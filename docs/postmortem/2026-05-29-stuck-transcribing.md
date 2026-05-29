# STT Daemon Stuck In Transcribing

Date: 2026-05-29

## Summary

The STT daemon became stuck reporting `state: Transcribing` while stream selection still partially worked through `stt select <name>`. Hotkey-driven slot switching and normal dictation appeared non-responsive.

The daemon was recovered by backing up persisted STT state, stopping only the host daemon, and restarting it against the already healthy backend. Existing transcripts and stream registry state were preserved. The in-progress utterance was likely lost because no new recovery WAV or JSON had been written for that capture.

## Impact

- Dictation stopped working until the daemon was restarted.
- Slot switching from hotkeys appeared stuck.
- The active stream could still be changed through IPC with `stt select <name>`.
- Existing transcript history was preserved.
- The current in-flight utterance was not recoverable.

## Evidence

Monitor showed:

```text
state:         Transcribing
daemon pid:    1597091
server:        ok
active target: slot=4 name=scriber
recording:     0.0s
audio level:   [--------------------] 0.0000
stream count:  4
```

The latest transcript artifact was older than the stuck state:

```text
2026-05-29 09:08:37 -0300 .../transcripts/20260529T120837.577425Z.wav
2026-05-29 09:08:37 -0300 .../transcripts/20260529T120837.577425Z.json
```

The ASR backend was healthy:

```json
{"ok":true,"backend":"openai-whisper","model":"base.en","device":"cuda"}
```

No orphan transcript audio was found by:

```bash
stt history prune --dry-run --orphan-audio
```

## Likely Root Cause

The daemon sets state to `Transcribing` before stopping the microphone capture:

```go
state.stopRecording()
state.setState("Transcribing")
pcm, err := mic.Stop()
```

Raw audio is only persisted after `mic.Stop()` returns and `transcribeAndSend()` starts. Since no newer WAV or JSON was present, the daemon most likely blocked during `mic.Stop()` or the underlying audio device shutdown path before it could save the in-flight audio.

This made the visible state misleading: the daemon said `Transcribing`, but it probably had not reached ASR inference yet.

## Recovery

1. Backed up persisted state:

   ```text
   ~/.local/state/stt/recovery-20260529T091851-0300
   ```

2. Stopped only the host daemon:

   ```bash
   stt shutdown --no-backend
   ```

3. Restarted only the host daemon:

   ```bash
   stt start --no-backend
   ```

4. Verified recovery:

   ```text
   state:         Idle
   daemon pid:    1779186
   server:        ok
   active target: slot=4 name=scriber
   stream count:  4
   ```

## Contributing Factors

### Audio Stop Runs On The Main Action Loop

`ActionStopAndSend` calls `mic.Stop()` synchronously. If the audio backend blocks, the daemon cannot continue processing capture actions normally.

### In-Flight Audio Is Not Crash Recoverable

Audio is buffered in memory during capture. The recovery WAV is only written after capture stops successfully. A hang before that point loses the current utterance.

### State Names Are Too Coarse

`Transcribing` currently includes multiple phases:

- stopping the capture device
- saving WAV diagnostics
- sending audio to ASR
- sending text to the selected stream

That makes diagnosis harder.

### Notifications Can Block Hotkey Handling

Desktop notifications are sent by shelling out to `notify-send` synchronously. Slot and target notification calls happen inline from hotkey event handling. If `notify-send` blocks or is slow, hotkey responsiveness can degrade even when the daemon itself is otherwise healthy.

### Registry Liveness Checks Hold A Lock

Stream pruning calls socket/process liveness checks while holding the registry mutex. Slow socket checks can delay unrelated registry operations.

## Follow-Up Specification

Forward-looking recommendations are tracked in
[Fault-Tolerant Scriber Workflow](../specs/fault-tolerant-scriber-workflow.md).
That spec uses this postmortem as its initial context and describes the desired
communicating-sequential-processes workflow, durable recovery stages, shortcut
grammar, and redemption behavior.
