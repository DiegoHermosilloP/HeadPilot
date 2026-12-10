# HeadPilot

Control your Mac with head movements from your AirPods: flick your head to jump between windows or displays, and (optionally) nod to click for hands-free use.

| Gesture | Action |
|---|---|
| Quick head turn left / right | Focus the next window on that side, then the next display / Space |
| Big head turn (≥ 30°, adjustable) | Skip the remaining windows: go straight to the next display / Space |
| Nod (down-and-up or up-and-down) | Left click, two nods = double click |
| Tilt ear toward shoulder and back | Right click |
| **Head Pointer mode** (⌃⌥M): turn / look up-down | Move the mouse cursor (⌃⌥C to recalibrate) |
| **Eye click** (camera, optional): rest the cursor, then close your eyes ~0.5 s | Click the spot (optionally: wink left = click, wink right = right-click) |
| ⌃⌥P | Pause / resume |

Clicking is **off by default**. Turn it on from the menu bar icon or in Settings → Clicking.

Settings has six sections: General, Switching, Clicking, Head Pointer, Test & Tune and Advanced. Each shows the essentials first; the rest is under "Show advanced", and the confusing options have an ⓘ explanation.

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
3. A short **setup** walks you through permissions, a test gesture, and which features to turn on. You can run it again from Settings → General.

> The build script signs with your first "Apple Development" certificate if you have one, so macOS keeps the Accessibility permission across rebuilds. Without one it signs ad-hoc, and macOS may ask again after each rebuild. You can choose a certificate with `SIGN_IDENTITY=… scripts/build-app.sh`.

## Tuning

- **Sensitivity**: a 0–100 slider (Less ↔ More) with Low (30), Medium (60) and High (80) presets. From 80 to 100 it eases down to the gentlest movements in a real recording: at 100, flicks of about 0.5 rad/s and 3° count. The monitor shows the current thresholds.
- **Record Motion for Tuning** (⌃⌥R) saves every motion reading to `~/Library/Logs/HeadPilot-recording.csv`. While recording, gestures are shown but not acted on. To replay a recording through the detector at several sensitivity levels:

  ```bash
  HEADPILOT_RECORDING=~/Library/Logs/HeadPilot-recording.csv swift test --filter RecordingReplay
  ```
- **Clicks need a still head first**: nods and tilts only count if your head was still just before. This filters out the nodding people do while talking. Turn it off if it makes clicking too hard.
- **Reverse Turn / Nod / Tilt**: if a gesture goes the wrong way on your AirPods model, flip that axis.
- **Switch Between**: *Auto* treats everything as one left-to-right row. A flick moves to the next window on this display (ordered by position; stacked, same-size windows get a fixed order). From the right-most window, another right flick goes to the display on the right (focusing its left-most window). If there is none, it goes to the next Space or full-screen app (like ⌃→). Left works the same way in reverse. A **big turn** (30° by default, adjustable in Settings → Switching; Test & Tune shows each flick's angle) skips the remaining windows and goes straight to the next display or Space. Only real windows count, so helper windows such as Chrome's full-screen tab strip are ignored.
- **Head Pointer** comes in two styles:
  - *Look to point* (default): turning the pointer on shows a target in the middle of the screen. Look at it and nod (or press Space) to set your neutral position. After that, the cursor goes where your head points. *Turn to edge* and *Tilt to edge* set how far you need to move to reach the side or top/bottom of the screen. The AirPods' sense of "straight ahead" drifts slowly, so recalibrate with ⌃⌥C when the center feels off.
  - *Move like a mouse*: the cursor moves while your head moves and stops when you stop. *Speed* and *Ignore below* (a dead zone) tune it. No calibration is needed and drift doesn't matter.
  - The pointer turns itself off as soon as you use a real mouse or trackpad (more than a small bump, a click or a scroll). HeadPilot tags its own synthetic events so they don't count. You can turn this off in Settings → Head Pointer.
  - **Rest to lock, nod to click**: rest the cursor on something for 0.8 s and a ring appears around it. A nod (left click) or tilt (right click) then clicks the locked spot, even if your head drifted a little (up to the *wiggle room*, 60 px) or the nod itself moved the cursor. Nods made while steering, without resting first, are ignored. Rest time and wiggle room are adjustable. With the lock turned off, a nod clicks where the cursor was when the nod began.
  - Flick switching pauses while the pointer is on.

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

## Eye click

An optional click method in Settings → Clicking, off by default. It uses the Mac's camera and Apple's Vision face landmarks to measure how open each eye is, relative to your own open-eye level (learned automatically, so no calibration is needed).

- **Long blink** (eyes closed ~0.5 s, adjustable) = click. Natural blinks (0.1–0.4 s), natural double blinks, resting your eyes (over 2.5 s) and looking down are ignored.
- **Winks** (optional): left = click, right = right-click. A wink that turns into a blink counts as a blink.
- **Only while the cursor rests on something**: the ring appears, fills while your eyes are closed, and the click lands on that spot. Blinks while the cursor moves don't count. Works with the head pointer, a mouse or a trackpad.
- Frames are analyzed in memory and never saved or sent. The camera is only on while Eye click is enabled and HeadPilot isn't paused. Motion recordings (⌃⌥R) also save eye readings to `~/Library/Logs/HeadPilot-eyes.csv` for tuning.

## Developer tools

- **Design snapshots** (debug builds only): render every Settings page and setup step to PNG, plus a text dump of what VoiceOver sees:

  ```bash
  scripts/build-app.sh --debug
  open -n --env HEADPILOT_SNAPSHOT=/tmp/headpilot-shots build/HeadPilot.app
  ```
  Add `--env HEADPILOT_SNAPSHOT_AX=1` for the accessibility-tree text dumps, and `--args -appearance dark -AppleLanguages "(es)"` to check another appearance or language.
- **Energy use**: `scripts/measure-energy.sh 60` prints average CPU and Energy Impact (as in Activity Monitor).
- **App icon**: `swift scripts/make-icon.swift` redraws `Resources/AppIcon.icns`.

## Tests

```bash
swift test
```

Gesture detection is tested against synthetic motion streams, covering flicks, slow turns, long turns, nods, double nods, conversational nodding and tilts.

## Roadmap

See [TODO.md](TODO.md) for distribution steps and product ideas.
