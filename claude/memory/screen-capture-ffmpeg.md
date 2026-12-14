---
name: screen-capture-ffmpeg
description: How to capture a macOS app window (image or video) with ffmpeg. Window-ID screencapture fails for Brave.
metadata:
  node_type: memory
  type: reference
  originSessionId: 641aec87-8a57-408c-b9a9-391321a2abe4
  modified: 2026-12-09T16:39:05.928Z
---

Use the instructions in `/Users/taylorknapp/code/screencapture/AGENTS.md` for any app window capture on this Mac.

**Why:** `screencapture -l <window id>` fails for Brave Browser even with the right window number. The AGENTS.md file has the exact error text. ffmpeg `avfoundation` capture of `Capture screen 0` plus a crop to the app bounds works.

**How to apply:** Run `/Users/taylorknapp/code/screencapture/capture-app.sh "APP NAME" SECONDS OUT.mp4` for video. The app must be on the main display.
