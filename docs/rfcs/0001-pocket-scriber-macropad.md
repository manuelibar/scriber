# RFC 0001: Pocket Scriber Macropad

Status: Draft

Date: 2026-05-29

## Context

Scriber is moving from a desk-bound hotkey workflow toward an ambient dictation
workflow: the user wears Bluetooth headphones, walks around, and controls
dictation into slotted terminal streams without looking at the screen.

The desired controller is a pocket-sized programmable macropad dedicated to
Scriber. It should handle capture, stream switching, submission, and status
feedback without depending on desktop notifications.

This RFC is not a final product spec. It records the experience, hardware
options, first-iteration scope, and questions that still need design work.

## Goals

- Support walking dictation while using Bluetooth headphones.
- Use a dedicated small keyboard/macropad instead of the main keyboard.
- Preserve both push-to-talk and locked recording.
- Make stream switching possible without returning to the computer.
- Provide an explicit submit action for the active stream.
- Add spoken feedback so the user can operate Scriber while away from the
  screen.
- Leave room for a future command mode where the same macropad controls Scriber
  commands instead of transcribing text.

## Non-Goals

- Building a phone app in the first iteration.
- Joining meetings or Discord voice channels in the first iteration.
- Solving remote audio routing from the headphones in this RFC.
- Replacing the existing terminal stream model.
- Requiring a large keyboard, display, or desk-only controller.

## Desired Experience

The user pairs a small Bluetooth macropad to the computer and keeps it in hand
or pocket while walking. The user speaks through their existing audio setup and
uses the pad to control Scriber.

Core actions:

- Talk: hold to record, release to finalize.
- Talk lock: double-stroke to start locked recording, stroke again to stop.
- Submit: send an Enter-like action to the active stream.
- Cycle slot: select the next stream.
- Query/status: speak the current stream and daemon state.
- Cancel: discard the current capture.
- Direct slot keys: optional keys for selecting named slots without cycling.
- Mode: reserved for a later Scriber mode versus command mode distinction.

The user should be able to operate the first iteration without looking at a
screen. Visual notifications may remain useful at the desk, but they should not
be the only feedback path.

## Recommended Hardware Direction

### Best First Bet: ZMK Bluetooth Macropad

A ZMK-based wireless macropad is the best fit for this use case.

Reasons:

- ZMK is designed around BLE keyboards and supports multiple Bluetooth host
  profiles.
- ZMK supports layers, hold-tap behavior, macros, and output selection.
- A nice!nano or similar BLE controller can make a small custom macropad
  battery powered.
- The pad can emit uncommon keycodes such as `F13` through `F24`, letting
  Scriber listen for dedicated semantic keys instead of overloading normal
  desktop shortcuts.

Good shapes:

- 5-key handheld pad: smallest viable controller.
- 3x3 pad: better balance of pocket size and direct actions.
- 3x4 pad: enough room for direct slots and future mode controls.

The 3x4 shape is the strongest default for Scriber because it can expose direct
slots without becoming a full keyboard.

### Option: Small Prebuilt ZMK Pad

Prebuilt wireless ZMK pads reduce build risk. A 5-key ZMK pad with OLED can be
enough for:

- Talk
- Submit
- Cycle slot
- Query/status
- Cancel or mode

Tradeoff: five keys are tight. Direct slot selection would need layers or
cycling, so spoken status becomes more important.

### Option: DeepDeck-Style Bluetooth Macropad

A DeepDeck-style 4x4 Bluetooth macropad has more keys, encoders, OLED, battery,
and a configuration UI.

This is attractive if direct slots are important and the device is still
portable enough. It is less ideal if firmware simplicity and ZMK compatibility
are higher priorities, because ESP32/custom firmware means Scriber-specific
key semantics may depend on that project rather than on standard ZMK patterns.

### Option: QMK/VIA Macropad

QMK/VIA is excellent for wired desk macropads, fast remapping, and macros.

It is not the preferred direction for walking dictation because QMK Bluetooth
support is limited compared with ZMK. A wired QMK/VIA pad is still useful as a
development controller before buying or building the final wireless pad.

### Option: Cheap Bluetooth Numpad Or Media Remote

This is the fastest experiment, but not the best product direction.

Advantages:

- Cheap.
- Available immediately.
- Pairs as a normal Bluetooth keyboard.

Problems:

- Firmware is usually not programmable.
- Keycodes collide with real keyboard input.
- Press/release semantics may be unreliable for push-to-talk.
- Device-specific remapping would likely move complexity into Linux config.

Use this only as a disposable prototype.

## Proposed First-Iteration Layouts

### 5-Key Minimal Layout

Use if pocket size matters more than direct slot access.

```text
[ Talk ] [ Submit ]
[Cycle ] [Status ]
[Cancel]
```

Future mode can be a hold behavior on `Status` or `Cancel`, not a dedicated
first-iteration key.

### 3x3 Layout

Use if the first version needs a clearer command surface.

```text
[Slot 1] [Slot 2] [Slot 3]
[Cycle ] [Status] [Submit]
[Cancel] [Talk  ] [Mode  ]
```

`Mode` can be unassigned at first or mapped to a harmless spoken "mode is
dictation" response.

### 3x4 Layout

Recommended if buying or building a dedicated Scriber pad.

```text
[Slot 1] [Slot 2] [Slot 3] [Slot 4]
[Prev  ] [Cycle ] [Status] [Submit]
[Cancel] [Talk  ] [Lock  ] [Mode  ]
```

Open point: `Lock` may be redundant if `Talk` already supports double-stroke
locking. It could become "fix last", "repeat status", or "mute feedback".

## Scriber Input Model

The macropad should ideally emit rare, dedicated keycodes rather than normal
shortcuts:

- `F13`: talk
- `F14`: submit
- `F15`: cycle slot
- `F16`: status/query
- `F17`: cancel
- `F18` through `F24`: direct slots or future commands

Scriber should grow a macropad input profile:

```yaml
macropad:
  enabled: true
  device: auto
  talk_key: KEY_F13
  submit_key: KEY_F14
  cycle_key: KEY_F15
  status_key: KEY_F16
  cancel_key: KEY_F17
  slots:
    1: KEY_F18
    2: KEY_F19
    3: KEY_F20
    4: KEY_F21
```

This avoids relying on right-Ctrl chords for a dedicated controller. The
existing right-Ctrl grammar can remain useful on the laptop keyboard.

Device scoping should be considered. If the macropad can be identified by evdev
device name or path, Scriber can accept `F13` from the pad without treating
`F13` from every keyboard as a Scriber command.

## Feedback Model

The current desktop notification path does not work well when the user is away
from the screen. Scriber should introduce a feedback sink abstraction rather
than a hard-coded "AFK mode".

Possible config:

```yaml
feedback:
  sinks: [desktop, speech]
  speech:
    engine: piper
    voice: en_US-lessac-medium
    interrupt: replace
```

Useful events to speak:

- Active stream changed: "scriber selected".
- Current status requested: "active stream scriber, daemon idle".
- Capture started or locked: short tone or "recording".
- Capture finalized: "transcribing", then "checkpoint buffered for scriber".
- Error: "delivery failed", "no stream selected", "backend unavailable".

The term "AFK mode" can remain a user-facing preset later, but the first design
should be "feedback sinks". That scales better to desktop, speech, meeting bot,
phone companion, and other future surfaces.

## TTS Options

First choice: Piper.

- Local neural TTS.
- Good enough quality for frequent status messages.
- Offline and open-source ecosystem.
- More setup work than `espeak-ng` because voices must be installed.

Fallback choice: eSpeak NG.

- Very robust and easy to install on Linux.
- Low latency.
- Less natural voice, but status messages remain understandable.

Alternative: RHVoice.

- Accessibility-oriented free speech synthesizer.
- Worth testing if it integrates better with the desktop speech stack.

Not first choice for v1: heavier general speech stacks. Scriber needs short,
reliable status prompts more than expressive long-form narration.

## Implementation Sketch

1. Add dedicated macropad key parsing for uncommon keycodes such as `F13-F24`.
2. Add direct semantic actions: submit, status, direct slot select, and cancel.
3. Keep talk press/release semantics in Scriber, not in the macropad firmware.
4. Add a `FeedbackSink` interface.
5. Implement `DesktopFeedbackSink` using the existing notification worker.
6. Implement `SpeechFeedbackSink` using a local CLI backend.
7. Add config for feedback sink selection.
8. Test the full workflow with a cheap temporary Bluetooth keyboard or wired
   QMK pad before committing to a final wireless build.

## Open Questions

- How many direct slots are needed while walking: 3, 4, 6, or 9?
- Should submit mean "send Enter to active PTY" or "finalize current command
  buffer" at the Scriber command layer?
- Should the macropad have a separate lock key, or is double-stroke talk enough?
- Should feedback use spoken words, tones, or both?
- How should Scriber identify the dedicated macropad across reconnects?
- What happens when Bluetooth headphones and the macropad both reconnect after
  sleep?
- Should command mode be implemented as a Scriber daemon mode, a macropad
  firmware layer, or both?
- Is mobile dictation a future Scriber target or a separate companion project?

## Recommendation

For the first hardware purchase or build, target a ZMK BLE macropad with 9 to
12 keys, battery, and no dependency on a large display. Configure it to emit
rare keycodes and let Scriber own the behavior.

If buying prebuilt, prefer a small ZMK wireless pad over a QMK/VIA wireless
claim. If building, prefer a 3x4 nice!nano-compatible design. If experimenting
immediately, use any cheap Bluetooth keyboard or wired QMK pad to validate the
key map before buying the final pocket device.
