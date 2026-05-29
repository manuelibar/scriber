# ADR 0006: Transcript History Redemption

Status: Accepted

Date: 2026-05-29

Context:

- Originating postmortem: [STT Daemon Stuck In Transcribing](../postmortem/2026-05-29-stuck-transcribing.md)
- Governing spec: [Fault-Tolerant Scriber Workflow](../specs/fault-tolerant-scriber-workflow.md)

## Decision

Transcript history remains append-only. A redemption creates a separate history
record:

- `from_stream`
- `to_stream`
- `message_ids`
- redeemed text
- redemption timestamp and ID

History queries compute current ownership by replaying transcript records and
redemption records in timestamp order. The CLI shape is:

```bash
stt redeem --from notes --to codex-main --last 3
stt redeem --to codex-main --last 1
```

When `--from` is omitted, the CLI resolves it to the daemon's active stream and
prints that default before sending the redemption request.

## Consequences

Redemption moves history ownership and pastes the selected text into the
destination stream's current PTY target. It never attempts to edit text already
pasted into the source terminal.
