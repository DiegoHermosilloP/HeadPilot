# HeadPilot

Control your Mac with head movements from your AirPods: flick your head to jump between windows or displays, and (optionally) nod to click for hands-free use.

| Gesture | Action |
|---|---|
| Quick head turn left / right | Focus the display (or window) on that side |
| Nod (down and back up) | Left click, two nods = double click |
| Tilt ear toward shoulder and back | Right click |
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

> Ad-hoc signed builds get a new signature every build, so macOS may ask for Accessibility again after rebuilding. To avoid that, sign with your own certificate: `SIGN_IDENTITY="Apple Development: …" scripts/build-app.sh`.

## Tuning

- **Sensitivity** (Low / Medium / High) scales how fast and how far you need to move.
- **Clicks need a still head first**: nods and tilts only count if your head was still just before. This filters out the nodding people do while talking. Turn it off if it makes clicking too hard.
- **Reverse Turn / Nod / Tilt**: if a gesture goes the wrong way on your AirPods model, flip that axis.
- **Switch Between**: *Auto* switches displays when you have more than one, otherwise windows.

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

- Head-pointer mode: steer the cursor with head angle
- Hold-tilt to drag
- Head shake to cancel / Escape
- Per-person gesture calibration (record a few samples, fit thresholds)
- Look mode: calibrate where each monitor is and focus follows your head
