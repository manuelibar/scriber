# ADR 0004: Transcript Job State Machine

Status: Accepted

Date: 2026-05-29

Context:

- Originating postmortem: [STT Daemon Stuck In Transcribing](../postmortem/2026-05-29-stuck-transcribing.md)
- Governing spec: [Fault-Tolerant Scriber Workflow](../specs/fault-tolerant-scriber-workflow.md)

## Decision

Durable captures use explicit stages:

- `Recording`
- `StoppingCapture`
- `SavingAudio`
- `AudioFinalized`
- `QueuedForASR`
- `Transcribing`
- `Transcribed`
- `QueuedForDelivery`
- `Delivering`
- `Buffered`
- `QueuedForCommand`
- `ApplyingCommand`
- `CommandApplied`
- `Delivered`
- `Failed`

`Failed` records include the failed stage, error text, audio path when
available, and retry eligibility. ASR failures persist a history record with the
audio path. Delivery failures persist transcript text in history so `stt paste`
or fix workflows can recover useful text.

## Consequences

The monitor no longer needs to collapse stopping, saving, transcribing, and
buffering into one ambiguous state. Startup can retry `AudioFinalized`,
`QueuedForASR`, `Transcribing`, `Transcribed`, `QueuedForDelivery`, and
`Delivering` work from durable metadata. Command captures recover through
`QueuedForCommand` and `ApplyingCommand`. `Buffered` captures are already staged
in the persisted stream buffer and do not need replay on daemon startup.
