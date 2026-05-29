# ADR 0007: Best-Effort Notifications

Status: Accepted

Date: 2026-05-29

Context:

- Originating postmortem: [STT Daemon Stuck In Transcribing](../postmortem/2026-05-29-stuck-transcribing.md)
- Governing spec: [Fault-Tolerant Scriber Workflow](../specs/fault-tolerant-scriber-workflow.md)

## Decision

Desktop notifications are sent by a dedicated notification worker. The queue is
bounded. When full, the worker drops older queued notification work and keeps the
newest notification. Each `notify-send` invocation uses a short timeout.

Notifications are optional and best-effort. Gesture recognition and command
routing do not wait for notification subprocesses.

## Consequences

A stalled notification daemon or slow `notify-send` process cannot delay slot
selection, target query recognition, or capture gestures.
