# Kiosk setup checklist: touch, lockdown and starting on boot

For whoever installs Dark Sector on the exhibition kiosk: a Windows PC with one 16:9 multi-touch (capacitive) screen. It covers the Windows settings that stop the operating system answering a child's fingers instead of the game (ticket 38), locking the kiosk to the game (ticket 55) and starting it on boot (ticket 58). Installing, updating, rolling back, where the scores live and the offline check are in `deploy/INSTALL.md` (in the release zip as `INSTALL.md`). Day-to-day operation for exhibition staff is in the operator manual, `OPERATOR_MANUAL.pdf` (Thai).

**Status: to confirm on the actual kiosk.** Menu names differ between Windows 10 and 11, and between editions (Home/Pro/Enterprise), so check each item on the real machine. Then fill in a test row (see the end).

## What the game already does
- It runs fullscreen, so there is no page to zoom or scroll. If anything makes it a window or minimises it (Win+D, a resolution change), it goes straight back to full screen.
- The mouse pointer is hidden. Touch and a mouse still work. Both of these can be switched off on the staff screen's system tab ("ระบบ"), and neither applies to a development build.
- There is no exit on any visitor screen. Staff close it with "ปิดเกม" on the staff screen's system tab (two taps).
- One finger aims and fires. With several fingers down, the newest one aims, and lifting it hands the aim back to one still down. Any finger can press the HUD buttons, and nothing stays firing after the fingers lift.
- The touches Windows makes up as mouse clicks are ignored where they would double a tap.
- A frozen game is restarted by the launcher (ticket 61): the game writes a heartbeat file every 5 s, and after 30 s without one the launcher ends it and starts it again on the title. The title then shows a ⚠ and the staff screen's system tab says when, why and on which screen, until staff tap "รับทราบ".
- A keyboard or an XInput (Xbox-style) gamepad plugged in works at once as a fallback to touch (ticket 62): aiming, firing, items, pause, mute and every menu. See "Keyboard and gamepad" below.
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
8. **Kiosk account and auto-start** (tickets 55 and 58): see the next section.

## Locking the kiosk to the game and starting it on boot (tickets 55, 58)
The release puts two scripts in `C:\DarkSector` next to the game:
- **`DarkSectorKiosk.ps1`, the launcher:**
  - It waits until Windows has a screen, then starts the game.
  - Whenever the game closes for any reason other than the staff button (a crash, Alt+F4, Task Manager), it starts it again within a few seconds, back on the title screen.
  - A crash loop (more than 5 restarts in 2 minutes) waits a minute between tries.
  - It writes every start and exit to `launcher.log` in the game's data folder.
- **`setup-kiosk.ps1`:** registers the launcher to run at sign-in, plus the power and edge-swipe settings.

**Which Windows edition?** Check *Settings → System → About → Windows specifications → Edition*.
- **Every edition (Home, Pro, Enterprise, Education):** follow steps A to E.
- **Enterprise, Education or IoT Enterprise:** step F (Shell Launcher) locks the account down harder and can replace steps C and D. Shell Launcher is not available on Home or Pro, per Microsoft's documentation.

**A. A kiosk account.** *Settings → Accounts → Other users → Add account*: create a local **standard** (not administrator) account, for example `kiosk`. Keep your own administrator account for maintenance.

**B. Install the game** as described in `INSTALL.md` (`install.ps1`, from an administrator account).

**C. Start the game at sign-in.** In an administrator PowerShell:
```
powershell -ExecutionPolicy Bypass -File C:\DarkSector\setup-kiosk.ps1 -KioskUser kiosk
```
It does three things:
- registers a scheduled task, "Dark Sector Kiosk", that runs the launcher hidden when `kiosk` signs in;
- sets sleep, hibernate and screen-off to never on mains power, and a short press of the PC's power button to shut down (how the operator manual tells staff to turn the kiosk off);
- turns edge swipes off (after a restart).

Add `-WhatIf` to see what it would do first, and `-Remove` to undo the task and the edge-swipe setting. `-HangSeconds 30` (the default) is how long the game may go without a heartbeat before the launcher restarts it; 0 turns the freeze watchdog off. The longest pause measured in a full run on the development PC (a scene change) was 0.6 s, so 30 s leaves a wide margin on slower hardware. Run the script again to change it. A PowerShell window may flash for a moment at sign-in before the game covers it.

**D. Sign the kiosk account in automatically.** Either of these:
- **Autologon:** Microsoft's Sysinternals *Autologon* (download it on another PC; it needs no internet on the kiosk). Enter the `kiosk` account and its password. It stores the password encrypted.
- **netplwiz:** run `netplwiz`, untick *Users must enter a user name and password*, choose `kiosk`. If the tick box is missing on Windows 11, first turn off *Settings → Accounts → Sign-in options → "For improved security, only allow Windows Hello sign-in…"*.

The trade-off: anyone who restarts the PC lands in the kiosk account. That account has no administrator rights, and steps E and F limit it further.

**E. Lock the kiosk account down.** Sign in as `kiosk` once and set these:
- **Notifications:** off (*Settings → System → Notifications*). Turn on *Do not disturb*.
- **Touch keyboard, touch indicator, gestures:** the touch settings 2–5 above.
- **Task Manager and the Windows key**, on Pro and above, in the Local Group Policy editor (`gpedit.msc`, from the administrator account). Per-user policies need the policy applied to the kiosk account: *mmc → Add snap-in → Group Policy Object → Browse → Users → kiosk*. Set:
  - *User Configuration → Administrative Templates → System → Ctrl+Alt+Del Options → Remove Task Manager* = **Enabled**;
  - *User Configuration → Administrative Templates → Windows Components → File Explorer → Turn off Windows Key hotkeys* = **Enabled**.
- **On Home**, which has no Group Policy editor: a kiosk with **no keyboard attached** gives a visitor no keys to press; touch alone can't reach Task Manager once edge swipes and the gestures are off.

**F. Optional, Enterprise, Education or IoT Enterprise only: Shell Launcher.** The game launcher replaces the whole Windows desktop for the kiosk account, so there is no taskbar, Start menu or desktop behind the game. **To confirm on the machine:** these steps follow Microsoft's documentation ("Shell Launcher", learn.microsoft.com) and have not been run on this kiosk.
1. Enable the feature, in an administrator PowerShell, then restart:
   ```
   Enable-WindowsOptionalFeature -Online -FeatureName Client-DeviceLockdown,Client-EmbeddedShellLauncher
   ```
2. Set the launcher as the kiosk account's shell, in an administrator PowerShell:
   ```
   $sid = (New-Object System.Security.Principal.NTAccount("kiosk")).Translate([System.Security.Principal.SecurityIdentifier]).Value
   $shell = [wmiclass]"\\.\root\standardcimv2\embedded:WESL_UserSetting"
   $shell.SetEnabled($true)
   $shell.SetCustomShell($sid, 'powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "C:\DarkSector\DarkSectorKiosk.ps1" -HangSeconds 30', @(0), @(3), 0)
   ```
   - **When the launcher stops:** it stops with code 0 only after a staff close, and then Shell Launcher does nothing (action 3). Any other end restarts it (action 0).
   - **Other accounts** keep the normal desktop.
   - **When it takes effect:** at the kiosk account's next sign-in.
3. With Shell Launcher in place, the scheduled task from step C isn't needed. Remove it with `setup-kiosk.ps1 -KioskUser kiosk -Remove`, then run `setup-kiosk.ps1` again only for power and edge swipes, or set those by hand. To undo Shell Launcher: `$shell.RemoveCustomShell($sid)`.

**Closing the game for maintenance.**
1. Hold the version number on the title screen for 5 seconds, open the "ระบบ" tab and tap "ปิดเกม" twice. The launcher sees it was staff and does not start the game again.
2. Press Ctrl+Alt+Del and choose *Switch user* or *Sign out* to reach the administrator account (a keyboard is needed for this; plug one in).
3. To bring the game back without restarting, sign the kiosk account out and in again, or restart the PC.

## Keyboard and gamepad (ticket 62)
Touch is how the kiosk is played. A USB keyboard or an XInput gamepad (Xbox-style; most arcade-stick encoders that present as one work too) is the fallback if the touch layer fails, and needs no setting: the game follows whichever was used last. Picking up keys or a pad puts a focus ring on the screen's main button; a touch takes the ring away again.

| Action | Keyboard | Gamepad |
|---|---|---|
| Aim | Arrows or WASD | Left stick, D-pad |
| Fire (hold) | Space | A or right trigger |
| SHIELD / BOOST | 1 / 2 | X / Y |
| NUKE (hold 1 s) | 3 | Right shoulder (RB) |
| Pause / resume | Esc or P | Start |
| Mute | M | Back |
| Menus: move / choose / back | Arrows, Tab / Enter, Space / Esc | D-pad, left stick / A / B |

- **Sign-in:** a keyboard types into the name field (Enter plays); a gamepad moves over the on-screen keys and A presses one.
- **Not by keyboard or pad:** opening the staff screen (the version stamp hold) stays touch only.
- Keys are matched by their position, so WASD stays WASD with the Thai layout selected.
- **Rebinding:** create `controls.cfg` in the data folder (`%APPDATA%\Godot\app_userdata\Dark Sector\`) and restart the game. Only what is listed changes:
  ```
  [bindings]
  fire="Space, Enter, pad:a, pad:rt"
  pause="Escape, pad:start"
  [aim]
  speed=700       ; crosshair speed, canvas pixels a second (100-3000)
  deadzone=0.25   ; how far a stick must move to count (0.05-0.9)
  ```
  - **Actions:** `aim_left`, `aim_right`, `aim_up`, `aim_down`, `fire`, `item_shield`, `item_boost`, `item_nuke`, `pause`, `mute`, and the menus' `ui_up`, `ui_down`, `ui_left`, `ui_right`, `ui_accept`, `ui_cancel`.
  - **Tokens:** a key name as Godot writes it (`Space`, `Enter`, `Escape`, `Left`, `A`, `1`, `F5`); `pad:a|b|x|y|lb|rb|back|start|ls|rs|up|down|left|right` for a button; `pad:lx-|lx+|ly-|ly+|rx-|rx+|ry-|ry+|lt|rt` for a stick direction or a trigger.
  - **Mistakes:** a line with a mistake is ignored (that action keeps its default) and noted in `logs\godot.log`.
- **Pads in the log:** a pad being plugged in or out is noted in `logs\godot.log` with its name.

## Test on the kiosk before opening
### Lockdown and starting on boot (tickets 55, 58)
- [ ] Power the PC off and on at the wall: it signs in to the kiosk account and the game's title screen comes up with no keyboard or mouse touched.
- [ ] Alt+F4 (with a keyboard plugged in): the game is back on the title within about 5 seconds.
- [ ] End `DarkSector.exe` in Task Manager from the administrator account: back within about 5 seconds.
- [ ] Win+D, Alt+Tab, the Windows key, Ctrl+Esc, Win+Tab: the game stays full screen, or comes straight back.
- [ ] Ctrl+Shift+Esc and Ctrl+Alt+Del → Task Manager: blocked by the policy (step E), or not reachable without a keyboard.
- [ ] Right-click and long-press anywhere: no menu.
- [ ] No mouse pointer on screen during play.
- [ ] Staff screen → "ระบบ" → "ปิดเกม" twice: the game closes and stays closed. `launcher.log` says "Staff closed the game".
- [ ] After that, a restart brings the game back.
- [ ] A short press of the PC's power button shuts Windows down; the next power-on brings the game back with the scores intact.

### Freeze and crash recovery (ticket 61)
Run these from the administrator account with the kiosk launcher stopped (or before setting up the task). Each starts the game through the launcher with a deliberate failure; nothing in the game is changed.
```
powershell -ExecutionPolicy Bypass -File C:\DarkSector\DarkSectorKiosk.ps1 -StartDelay 0 -MaxStarts 1 -GameArgs "-- --simulate-freeze=70"
powershell -ExecutionPolicy Bypass -File C:\DarkSector\DarkSectorKiosk.ps1 -StartDelay 0 -MaxStarts 1 -GameArgs "-- --simulate-crash=20"
```
- [ ] Freeze: the picture stops about 70 s after start; within about 30 s more the launcher ends the game. `launcher.log` says "Frozen: no heartbeat for 3x s".
- [ ] Crash: the game disappears about 20 s after start. `launcher.log` gives its exit code, and `logs\godot.log` ends with "Simulated crash".
- [ ] After each, start the game normally (or let the kiosk task run it): the title shows ⚠ beside the version.
- [ ] The staff screen's "ระบบ" tab shows the time, the cause (ค้าง / ปิดตัวเอง) and the screen. "รับทราบ" removes it and the ⚠.
- [ ] Scores recorded before the failure are still on the board.

### Keyboard and gamepad (ticket 62)
With the gamepad the kiosk will use, then with a USB keyboard:
- [ ] On the title, the first press shows a ring on START; every menu button and MUTE can be reached and pressed.
- [ ] A full run: enter a name, briefing (LET'S GO), quiz (move between the answers, choose, NEXT), the battle and the results.
- [ ] In the battle: the crosshair moves smoothly and reaches every edge. Fire, SHIELD, BOOST, NUKE (held 1 s; let go early cancels it), pause, resume and exit all work.
- [ ] Touch the screen in the middle of it: the ring goes, and touch works as before. Pick the pad up again: it works at once.
- [ ] Leave the pad alone on the title for over 90 s: the quiet idle reset still happens (a drifting stick must not hold it off).
- [ ] Unplug and replug the pad during a battle: nothing sticks firing, and it works again.
- [ ] Record the pad's model and any rebinding in `controls.cfg` in the tracker.

### Touch
- [ ] Two, three and four fingers on the battle at once: the crosshair follows the newest finger, no app switch, no desktop, nothing stuck firing after all fingers lift.
- [ ] Swipe in from each edge: nothing opens over the game.
- [ ] Hold a finger still for 3 s on the battle and on NUKE: no right-click ring.
- [ ] Rapid taps on SHIELD: one charge used, not two.
- [ ] Tap at the four corners: the crosshair lands under the finger (calibration).
- [ ] The sign-in screen: no Windows touch keyboard appears.

Record what was tested (screen model, Windows version, results) in the tracker workbook, next to the Display Test Log.
