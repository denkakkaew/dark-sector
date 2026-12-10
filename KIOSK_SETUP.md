# Kiosk setup checklist: touch, lockdown and starting on boot

For whoever installs Dark Sector on the exhibition kiosk: a Windows PC with one 16:9 multi-touch (capacitive) screen. It covers the Windows settings that stop the operating system answering a child's fingers instead of the game (ticket 38), locking the kiosk to the game (ticket 55) and starting it on boot (ticket 58). Installing, updating, rolling back, where the scores live and the offline check are in `deploy/INSTALL.md` (in the release zip as `INSTALL.md`). Day-to-day operation for exhibition staff is in the operator manual, `OPERATOR_MANUAL.pdf` (Thai).

**Status: to confirm on the actual kiosk.** Menu names differ between Windows 10 and 11, and between editions (Home/Pro/Enterprise), so check each item on the real machine. Then fill in a test row (see the end).

## What the game already does
- It runs fullscreen, so there is no page to zoom or scroll. If anything makes it a window or minimises it (Win+D, a resolution change), it goes straight back to full screen.
- The mouse pointer is hidden. Touch and a mouse still work. Both of these can be switched off on the staff screen's system tab ("ระบบ"), and neither applies to a development build.
- There is no exit on any visitor screen. Staff close it with "ปิดเกม" on the staff screen's system tab (two taps).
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

Add `-WhatIf` to see what it would do first, and `-Remove` to undo the task and the edge-swipe setting. A PowerShell window may flash for a moment at sign-in before the game covers it.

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
   $shell.SetCustomShell($sid, 'powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "C:\DarkSector\DarkSectorKiosk.ps1"', @(0), @(3), 0)
   ```
   - **When the launcher stops:** it stops with code 0 only after a staff close, and then Shell Launcher does nothing (action 3). Any other end restarts it (action 0).
   - **Other accounts** keep the normal desktop.
   - **When it takes effect:** at the kiosk account's next sign-in.
3. With Shell Launcher in place, the scheduled task from step C isn't needed. Remove it with `setup-kiosk.ps1 -KioskUser kiosk -Remove`, then run `setup-kiosk.ps1` again only for power and edge swipes, or set those by hand. To undo Shell Launcher: `$shell.RemoveCustomShell($sid)`.

**Closing the game for maintenance.**
1. Hold the version number on the title screen for 5 seconds, open the "ระบบ" tab and tap "ปิดเกม" twice. The launcher sees it was staff and does not start the game again.
2. Press Ctrl+Alt+Del and choose *Switch user* or *Sign out* to reach the administrator account (a keyboard is needed for this; plug one in).
3. To bring the game back without restarting, sign the kiosk account out and in again, or restart the PC.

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

### Touch
- [ ] Two, three and four fingers on the battle at once: the crosshair follows the newest finger, no app switch, no desktop, nothing stuck firing after all fingers lift.
- [ ] Swipe in from each edge: nothing opens over the game.
- [ ] Hold a finger still for 3 s on the battle and on NUKE: no right-click ring.
- [ ] Rapid taps on SHIELD: one charge used, not two.
- [ ] Tap at the four corners: the crosshair lands under the finger (calibration).
- [ ] The sign-in screen: no Windows touch keyboard appears.

Record what was tested (screen model, Windows version, results) in the tracker workbook, next to the Display Test Log.
