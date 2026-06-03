# ADR 0006: Transcript History Fixes

Status: Accepted

Date: 2026-05-29

Context:

- Originating postmortem: [STT Daemon Stuck In Transcribing](../postmortem/2026-05-29-stuck-transcribing.md)
- Governing spec: [Fault-Tolerant Scriber Workflow](../specs/fault-tolerant-scriber-workflow.md)

## Decision

Transcript history remains append-only. A fix creates a separate history
record:

- `from_stream`
- `to_stream`
- `message_ids`
- fixed text
- fix timestamp and ID

History queries compute current ownership by replaying transcript records and
fix records in timestamp order. The CLI shape is:

```bash
stt fix --from notes --to codex-main --last 3
stt fix --to codex-main --last 1
```

When `--from` is omitted, the CLI resolves it to the daemon's active stream and
prints that default before sending the fix request.

## Consequences

Fixing moves history ownership and stages the selected text in the
destination stream's persisted buffer. It never attempts to edit text already
streamed or pasted into the source terminal.
