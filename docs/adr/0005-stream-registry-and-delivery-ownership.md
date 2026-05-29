# ADR 0005: Stream Registry And Delivery Ownership

Status: Accepted

Date: 2026-05-29

Context:

- Originating postmortem: [STT Daemon Stuck In Transcribing](../postmortem/2026-05-29-stuck-transcribing.md)
- Governing spec: [Fault-Tolerant Scriber Workflow](../specs/fault-tolerant-scriber-workflow.md)

## Decision

The stream registry owns active stream selection, slot assignment, and target
metadata. PTY writes are performed by delivery operations after taking a stream
snapshot. Liveness pruning snapshots targets under the registry mutex, releases
the mutex for process/socket I/O, then reacquires it only to apply status
changes.

Delivery persists the intended stream and target before attempting PTY output.
Named-stream delivery is available for redemption so the destination stream, not
the active stream, receives redeemed text.

## Consequences

Slow target liveness checks cannot hold the registry lock and delay unrelated
selection, monitor, or delivery operations. A delivery failure leaves enough
durable state to inspect the intended target and recover the transcript text.
