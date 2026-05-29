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
- `Delivered`
- `Failed`

`Failed` records include the failed stage, error text, audio path when
available, and retry eligibility. ASR failures persist a history record with the
audio path. Delivery failures persist transcript text in history so `stt paste`
or redemption workflows can recover useful text.

## Consequences

The monitor no longer needs to collapse stopping, saving, transcribing, and
delivering into one ambiguous state. Startup can retry `AudioFinalized`,
`QueuedForASR`, `Transcribing`, `Transcribed`, `QueuedForDelivery`, and
`Delivering` work from durable metadata.
