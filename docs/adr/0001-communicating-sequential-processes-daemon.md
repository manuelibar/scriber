# ADR 0001: Communicating Sequential Processes Daemon

Status: Accepted

Date: 2026-05-29

Context:

- Originating postmortem: [STT Daemon Stuck In Transcribing](../postmortem/2026-05-29-stuck-transcribing.md)
- Governing spec: [Fault-Tolerant Scriber Workflow](../specs/fault-tolerant-scriber-workflow.md)

## Decision

The daemon is structured as small owning processes connected by bounded Go
channels:

- `KeyEventReader`: evdev reader in `internal/hotkey`.
- `GestureRecognizer`: semantic hotkey recognizer that emits commands only.
- `CommandRouter`: daemon main loop that routes semantic commands.
- `Recorder`: owns the microphone and durable capture writer.
- `Finalizer`: queues finalized audio for ASR.
- `ASRWorker`: owns ASR calls and transcription result persistence.
- `DeliveryWorker`: owns PTY delivery attempts and final history writes.
- `HistoryStore`: transcript JSON plus append-only redemption records.
- `StreamRegistry`: stream selection, slot assignment, and target metadata.
- `NotificationWorker`: bounded best-effort desktop notifications.
- `MonitorPublisher`: IPC monitor response from state snapshots.

Workers communicate through bounded channels. Hotkey recognition never calls
audio, registry, notification, ASR, or PTY delivery directly. The recorder owns
microphone state, and downstream workers operate only on durable capture IDs.

## Backpressure

Notification overload drops queued notification work before it can block the
gesture path. Recorder, ASR, and delivery queues are bounded; if a recorder
command queue is full, the router logs explicit overload instead of blocking the
key event path.

## Consequences

A blocked microphone stop can stall the recorder worker, but it cannot block
slot selection, target query, monitor reads, or shutdown routing. State is
observable through monitor snapshots and durable capture metadata rather than
through shared mutable worker internals.
