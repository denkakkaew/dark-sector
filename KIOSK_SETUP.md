# Kiosk setup checklist: touch and gestures

For whoever installs Dark Sector on the exhibition kiosk: a Windows PC with one 16:9 multi-touch (capacitive) screen. It covers the Windows settings that stop the operating system answering a child's fingers instead of the game (tracker ticket 38). Installing, updating, rolling back, where the scores live and the offline check are in `deploy/INSTALL.md` (in the release zip as `INSTALL.md`). Locking the kiosk down and starting the game on boot are tickets 55 and 58.

**Status: to confirm on the actual kiosk.** Menu names differ between Windows 10 and 11, and between editions (Home/Pro/Enterprise), so check each item on the real machine. Then fill in a test row (see the end).

## What the game already does
- It runs fullscreen, so there is no page to zoom or scroll.
- One finger aims and fires. With several fingers down, the newest one aims, and lifting it hands the aim back to one still down. Any finger can press the HUD buttons, and nothing stays firing after the fingers lift.
- The touches Windows makes up as mouse clicks are ignored where they would double a tap.
- The web build (`docs/`, the GitHub Pages demo) blocks pinch and double-tap zoom, scrolling, overscroll and the long-press menu in the browser. That build is a demo; the kiosk runs the Windows build.

## Windows settings for the kiosk account

1. **Edge swipes off.** A swipe in from the screen edge opens the notification centre, widgets or task view over the game.
   - Group Policy: *Computer Configuration → Administrative Templates → Windows Components → Edge UI → Allow edge swipe* = **Disabled**.
   - Or the registry: `HKLM\SOFTWARE\Policies\Microsoft\Windows\EdgeUI`, DWORD `AllowEdgeSwipe` = `0`, then restart.
2. **Three- and four-finger touch gestures off.** With these on, a small hand can switch apps or show the desktop.
   - Windows 11: *Settings → Bluetooth & devices → Touch → Three- and four-finger touch gestures* = **Off**.
3. **Press-and-hold right-click off.** Holding a finger still (the game's NUKE hold, or the staff stamp) must not turn into a right-click ring.
   - *Control Panel → Pen and Touch → Touch → Press and hold → Settings*: untick **Enable press and hold for right-clicking**.
4. **Touch indicator off.** The circle drawn under every touch.
   - Windows 11: *Settings → Accessibility → Mouse pointer and touch → Touch indicator* = **Off**.
   - Windows 10: *Ease of Access → Cursor & pointer → Show visual feedback around the touch points* = **Off**.
5. **Touch keyboard never pops up.** The game has its own Thai keyboard.
   - Windows 11: *Settings → Time & language → Typing → Touch keyboard → Show the touch keyboard* = **Never**.
   - Windows 10: *Settings → Devices → Typing → Show the touch keyboard when not in tablet mode and there's no keyboard attached* = **Off**.
6. **No interruptions.**
   - Notifications off, or Do Not Disturb / Focus assist always on.
   - Sleep and screen-off set to **Never** while the exhibition is open.
   - Windows Update active hours set to cover opening times.
7. **Calibrate the touch panel** if the touch point and the crosshair don't line up: *Control Panel → Tablet PC Settings → Calibrate*.
8. **Kiosk account and auto-start** (tickets 55 and 58): run the game alone in a dedicated account (Assigned Access, or Shell Launcher on Enterprise/Education), starting on boot.

## Test on the kiosk before opening
- [ ] Two, three and four fingers on the battle at once: the crosshair follows the newest finger, no app switch, no desktop, nothing stuck firing after all fingers lift.
- [ ] Swipe in from each edge: nothing opens over the game.
- [ ] Hold a finger still for 3 s on the battle and on NUKE: no right-click ring.
- [ ] Rapid taps on SHIELD: one charge used, not two.
- [ ] Tap at the four corners: the crosshair lands under the finger (calibration).
- [ ] The sign-in screen: no Windows touch keyboard appears.

Record what was tested (screen model, Windows version, results) in the tracker workbook, next to the Display Test Log.
