# ADR 0002: Shortcut Gesture Grammar

Status: Accepted

Date: 2026-05-29

Context:

- Originating postmortem: [STT Daemon Stuck In Transcribing](../postmortem/2026-05-29-stuck-transcribing.md)
- Governing spec: [Fault-Tolerant Scriber Workflow](../specs/fault-tolerant-scriber-workflow.md)

## Decision

The default talk key is `KEY_RIGHTCTRL`, cancel is `KEY_ESC`, query is
`KEY_SLASH`, and slot selection is `KEY_RIGHTCTRL + KEY_F1..KEY_F9`.

The gesture recognizer emits semantic commands:

- `StartMomentaryCapture`
- `FinalizeCapture`
- `ToggleLockedCapture`
- `DiscardCapture`
- `SelectSlot(slot)`
- `ReportActiveStream`
- `CycleStream`

Holding the talk key beyond the hold threshold starts momentary capture. A
quick double stroke toggles locked capture. Pressing the talk key again toggles
locked capture off. Slot and query chords win while the talk key is still a
pending gesture, cancel the pending capture gesture, and suppress the matching
talk-key release.

## Consequences

Shortcut parsing is testable without audio or registry side effects. Chord
handling no longer consumes unrelated keyboard use after a semantic chord has
been emitted, and the release from that chord cannot accidentally finalize a
capture.
