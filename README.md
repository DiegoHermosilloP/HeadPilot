# HeadPilot

Control your Mac with head movements from your AirPods: flick your head to jump between windows or displays, and (optionally) nod to click for hands-free use.

| Gesture | Action |
|---|---|
| Quick head turn left / right | Focus the next window on that side, then the next display / Space |
| Big head turn (≥ 30°, adjustable) | Skip the remaining windows: go straight to the next display / Space |
| Nod (down-and-up or up-and-down) | Left click, two nods = double click |
| Tilt ear toward shoulder and back | Right click |
| **Head Pointer mode** (⌃⌥M): turn / look up-down | Move the mouse cursor (⌃⌥C to recalibrate) |
| ⌃⌥P | Pause / resume |

Clicking is **off by default**. Turn it on from the menu bar icon.

## Requirements

- macOS 14 (Sonoma) or later
- AirPods with head tracking: AirPods Pro, AirPods (3rd gen or later), AirPods Max, or Beats Fit Pro. They must be connected to the Mac as its audio device.
- Xcode or the Swift command line tools, to build

## Build and run

```bash
scripts/build-app.sh --open
```

The app appears in the menu bar (no Dock icon). On first launch:

1. Allow **Motion & Fitness** access when asked.
2. Turn on HeadPilot in **System Settings → Privacy & Security → Accessibility**. This lets it switch windows and click.
3. The **Live Monitor** window opens and shows your head angles in real time, so you can check gestures register.

> The build script signs with your first "Apple Development" certificate if you have one, so macOS keeps the Accessibility permission across rebuilds. Without one it signs ad-hoc, and macOS may ask again after each rebuild. You can choose a certificate with `SIGN_IDENTITY=… scripts/build-app.sh`.

## Tuning

- **Sensitivity**: a 0–100 slider (Less ↔ More) with Low (30), Medium (60) and High (80) presets. From 80 to 100 it eases down to the gentlest movements in a real recording: at 100, flicks of about 0.5 rad/s and 3° count. The monitor shows the current thresholds.
- **Record Motion for Tuning** (⌃⌥R) saves every motion reading to `~/Library/Logs/HeadPilot-recording.csv`. While recording, gestures are shown but not acted on. To replay a recording through the detector at several sensitivity levels:

  ```bash
  HEADPILOT_RECORDING=~/Library/Logs/HeadPilot-recording.csv swift test --filter RecordingReplay
  ```
- **Clicks need a still head first**: nods and tilts only count if your head was still just before. This filters out the nodding people do while talking. Turn it off if it makes clicking too hard.
- **Reverse Turn / Nod / Tilt**: if a gesture goes the wrong way on your AirPods model, flip that axis.
- **Switch Between**: *Auto* treats everything as one left-to-right row. A flick moves to the next window on this display (ordered by position; stacked, same-size windows get a fixed order). From the right-most window, another right flick goes to the display on the right (focusing its left-most window). If there is none, it goes to the next Space or full-screen app (like ⌃→). Left works the same way in reverse. A **big turn** (30° by default, adjustable in the Live Monitor, which also shows each flick's angle) skips the remaining windows and goes straight to the next display or Space. Only real windows count, so helper windows such as Chrome's full-screen tab strip are ignored.
- **Head Pointer** comes in two styles:
  - *Look to point* (default): turning the pointer on shows a target in the middle of the screen. Look at it and nod (or press Space) to set your neutral position. After that, the cursor goes where your head points. *Turn to edge* and *Tilt to edge* set how far you need to move to reach the side or top/bottom of the screen. The AirPods' sense of "straight ahead" drifts slowly, so recalibrate with ⌃⌥C when the center feels off.
  - *Move like a mouse*: the cursor moves while your head moves and stops when you stop. *Speed* and *Ignore below* (a dead zone) tune it. No calibration is needed and drift doesn't matter.
  - The pointer turns itself off as soon as you use a real mouse or trackpad (more than a small bump, a click or a scroll). HeadPilot tags its own synthetic events so they don't count. You can turn this off in the Live Monitor.
  - Flick switching pauses while the pointer is on. Nods click where the cursor was when the nod began.

A diagnostic log is written to `~/Library/Logs/HeadPilot.log` (cleared on each launch).

## How it works

```
AirPods ──CMHeadphoneMotionManager──▶ MotionService ──samples──▶ GestureDetector (HeadPilotCore)
                                                                        │ gestures
                                                     ┌──────────────────┴──────────────────┐
                                               WindowSwitcher                         Clicker
                                       (Accessibility API + cursor)                 (CGEvent)
```

- `Sources/HeadPilotCore/Gestures.swift`: pure gesture logic. Each axis looks for short, fast *strokes* (rotation speed integrated into an angle). A **flick** is a quick yaw stroke followed by a cooldown, so turning back to centre doesn't trigger the other direction. A **nod** or **tilt** is a quick stroke that has to come back near its start, and by default it must begin from stillness.
- `Sources/HeadPilot/`: the menu bar app: motion input, window and display switching, click synthesis, feedback bubble, settings and live monitor.

## Tests

```bash
swift test
```

Gesture detection is tested against synthetic motion streams, covering flicks, slow turns, long turns, nods, double nods, conversational nodding and tilts.

## Ideas / next steps

- Hold-tilt to drag
- Head shake to cancel / Escape
- Per-person gesture calibration (record a few samples, fit thresholds)
- Look mode: calibrate where each monitor is and focus follows your head
