# HeadPilot to-do

## Distribution (later)

HeadPilot can't go on the Mac App Store: sandboxed apps aren't allowed to control other apps' windows or post clicks. It ships as a direct download instead, like Rectangle or AltTab.

- [ ] **Join the Apple Developer Program** ($99/year) to get a *Developer ID Application* certificate. The current *Apple Development* certificate only works on our own Macs.
- [ ] **Notarize** each build (`xcrun notarytool submit … --wait`, then `xcrun stapler staple`), so other Macs don't show "can't be opened".
- [ ] **DMG installer**: a script that builds, signs, notarizes and packages `HeadPilot.dmg` with a drag-to-Applications layout.
- [ ] **GitHub Releases**: upload the DMG for each version.
- [ ] **Auto-updates** with [Sparkle](https://sparkle-project.org): appcast feed and EdDSA signing key.
- [ ] **Release cleanup**:
  - [ ] Make the diagnostic log opt-in (it currently always writes `~/Library/Logs/HeadPilot.log`).
  - [ ] About window: version, credits, links.
  - [ ] Privacy note: motion data never leaves the Mac, and nothing is collected.
- [ ] **App icon and menu bar icon** of our own. Don't use Apple's AirPods artwork or the word "AirPods" in the name or icon (trademark).
- [ ] **Name check**: search for existing apps or trademarks called "HeadPilot".
- [ ] **Landing page** with a short demo video.
- [ ] **Decide pricing**: free/open source vs paid (Gumroad, Paddle, Lemon Squeezy).

## Product ideas

- [ ] Hold-tilt to drag
- [ ] Head shake to cancel / Escape
- [ ] Per-person gesture calibration (record a few samples, fit thresholds)
- [ ] Full VoiceOver and keyboard navigation pass over Settings and onboarding
