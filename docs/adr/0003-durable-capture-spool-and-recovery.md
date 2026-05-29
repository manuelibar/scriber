# ADR 0003: Durable Capture Spool And Recovery

Status: Accepted

Date: 2026-05-29

Context:

- Originating postmortem: [STT Daemon Stuck In Transcribing](../postmortem/2026-05-29-stuck-transcribing.md)
- Governing spec: [Fault-Tolerant Scriber Workflow](../specs/fault-tolerant-scriber-workflow.md)

## Decision

Each capture gets a stable `capture_id` and a directory under:

```text
<transcripts_dir>/captures/<capture_id>/
```

The capture directory contains:

- `capture.json`: durable metadata and current stage.
- `audio.inflight.pcm`: append-only PCM written while recording.
- `audio.final.pcm`: finalized PCM used for ASR.
- `audio.wav`: diagnostic WAV for inspection and history records.

Startup recovery scans capture directories. `Recording`, `StoppingCapture`, and
unfinished `SavingAudio` captures with sufficient in-flight PCM are finalized
and queued for ASR. Captures without enough audio are marked `Failed`.

## Consequences

A daemon restart can recover audio that was recorded before a blocked or crashed
stop path returned. The old failure mode, where the only copy of an utterance
lived in memory until `mic.Stop()` returned, is removed.
