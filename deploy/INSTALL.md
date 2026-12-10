# Dark Sector: installing and running the kiosk

For whoever installs and looks after Dark Sector on the exhibition kiosk. Tracker tickets 45–49.

The game is a single Windows program, `DarkSector.exe`. All its pictures, sounds, fonts and 3D models are inside it. It never uses the internet: once copied onto the kiosk it runs with the network unplugged.

The GitHub Pages web version is a demo only. Do not use it at the exhibition: it needs a browser and a web connection, and some symbols show as boxes in it.

## What the kiosk needs
- **Windows:** Windows 10 or 11, 64-bit.
- **Graphics:** a driver that supports **OpenGL 3.3**. Most graphics chips from the last ten years do. The game has been run on the development PC (Intel Iris Xe). If it opens to a black screen or an error about OpenGL, update the graphics driver from the manufacturer's website.
- **Screen:** one 16:9 touchscreen, set up as in `KIOSK_SETUP.md` (in this package).
- **Disk:** about 400 MB for the game and the previous version kept for rollback, plus about 15 MB for scores and backups. Keep at least 1 GB free.
- **Nothing else:** no other software, runtime or internet connection.

## The release package
`DarkSector-<version>.zip` contains:

| File | What it is |
|---|---|
| `DarkSector.exe` | The game |
| `install.ps1` | Installs, updates and rolls back |
| `INSTALL.md` | This guide |
| `KIOSK_SETUP.md` | Windows touch settings for the kiosk |
| `VERSION.txt` | The version number |
| `SHA256SUMS.txt` | Checksums; `install.ps1` uses them to check the copy isn't damaged |

## Install (first time)
1. Copy the zip onto the kiosk (a USB stick is fine) and unzip it to any folder, for example `Downloads\DarkSector-1.0.0`.
2. Open PowerShell in that folder (File Explorer: hold Shift, right-click the folder, choose "Open PowerShell window here").
3. Run:
   ```
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```
4. It checks the files, copies the game to `C:\DarkSector` and puts a **Dark Sector** shortcut on the desktop. To install somewhere else, add `-InstallDir D:\Games\DarkSector`.
5. Double-click the shortcut. The game opens fullscreen on the title screen.

Starting the game when Windows starts, and locking the kiosk down, are separate steps (tickets 58 and 55).

## Update to a new version
1. Close the game (Alt+F4 on a keyboard).
2. Unzip the new release and run `install.ps1` from it, exactly as for a first install.
3. Before replacing anything, it does two things:
   - **Copies the saved data** (scores, backups, settings, session log) into `C:\DarkSector\data-backups\<date-time>\`.
   - **Keeps the running version** in `C:\DarkSector\previous\`.
4. Scores and staff settings carry over: they live outside the install folder (see "Where the data lives").

## Roll back
If a new version misbehaves:
```
powershell -ExecutionPolicy Bypass -File C:\DarkSector\install.ps1 -Rollback
```
This swaps the previous version back in. Running it again returns to the newer one. Rolling back leaves the saved data as it is. To also go back to the data as it was before the update, copy the files from the newest `C:\DarkSector\data-backups\` folder into the data folder, with the game closed.

## Where the data lives
`%APPDATA%\Godot\app_userdata\Dark Sector\`, usually `C:\Users\<kiosk user>\AppData\Roaming\Godot\app_userdata\Dark Sector\`. Uninstalling or updating the game never deletes it.

| File | What it is |
|---|---|
| `leaderboard.json` | The scores (format 2: every row plus a count and a checksum, so damage is noticed). Fields per row: name, score, scene reached, quiz correct and total, time, won, date. |
| `leaderboard.json.bak` | The board as it was one save earlier. |
| `backups\leaderboard-<date>-<time>.json` | Dated copies: one a day automatically at the first save of the day, plus any made with "back up now". The newest 30 are kept. |
| `leaderboard.corrupt-<date>-<time>.json` | Only if a damaged board was found at start-up. The game set it aside instead of overwriting it, and loaded the newest good copy. |
| `game.cfg` (and `.bak`) | Staff settings saved on the staff screen. |
| `sessions.csv` (and `.bak`) | One line per visitor run: time per screen, outcome, quiz score, difficulty. No names. The last 500 runs are kept. Opens in Excel. |
| `logs\` | The engine's log files, for troubleshooting. |

Every file is written safely: the new version goes to a temporary file, is read back and checked, and only then replaces the old one. A power cut or a full disk leaves the previous file whole.

## Scores: limits, backups and problems
- **How many scores are kept:** the best 1,000 by default. Staff can set 20–2,000 on the staff screen, data tab ("ข้อมูล"). A run below the lowest score on a full board is shown to the player but not stored. Lowering the limit drops the lowest scores at the next save; the board before that is still in `leaderboard.json.bak` and the dated backups.
- **Size:** about 208 bytes per score, so 1,000 scores make a 0.2 MB file. 2,000 make 0.4 MB. Thirty backups of a full 2,000-row board total about 13 MB. Measured on the development PC: saving a finished run takes about 50 ms at 1,000 scores and 80 ms at 2,000, which is why the limit stops at 2,000.
- **The staff screen:** hold the small version number at the bottom right of the title screen for 5 seconds. The data tab shows:
  - how many scores are stored, the file size, the last save and the free disk space;
  - the backups;
  - any problem, in red;
  - **สำรองตอนนี้** (back up now);
  - **กู้คืนสำรองล่าสุด** (restore the latest backup). It needs two taps, and the board being replaced is backed up first, so restoring again undoes it.
- **The warning mark:** a small ⚠ appears next to the version number on the title screen when scores or the session log can't be saved (for example, the disk is full), or when the board had to be recovered at start-up. Visitors can keep playing: scores stay in memory and are saved at the next successful save. Open the data tab to see what happened. After a recovery, press **รับทราบ** (acknowledged) to clear the mark.
- **Restoring by hand** (if the staff screen can't be reached): close the game, copy a file from `backups\` over `leaderboard.json`, and start the game again.

## Offline acceptance check (ticket 45)
Do this once on the kiosk itself, after installing:
1. Unplug the network cable and turn Wi-Fi off. Check Windows shows no internet connection.
2. Shut the kiosk down completely, then switch it on (a cold start).
3. Start Dark Sector. Check that:
   - the title shows the logo, the Thai text, the two waving characters and the moving backdrop;
   - music plays.
4. Play one complete run: sign in with a Thai name, then for all four scenes the briefing, the quiz and the battle, then the results. Check the score appears on the board.
5. Open the staff screen (hold the version number for 5 s) and check the data tab shows the score saved with no warning.
6. Close and restart the game. Check the score is still on the board (the trophy button on the title).
7. Record the date, the kiosk, the version and the result in the tracker.

The development PC can check everything except the kiosk itself: the build contains nothing that reaches the network (an automated test guards this), and it starts and runs from an empty data folder. Steps 1–7 on the real kiosk are still to do.

## For developers: building a release
```
powershell -ExecutionPolicy Bypass -File tools\make_release.ps1 -Godot "<path to Godot_v4.6.3-stable_win64_console.exe>"
```
This needs the Godot 4.6.3 export templates. Set the version in `project.godot` first (`application/config/version`); the title screen and the `.exe`'s file properties show it. The package is written to `build\release\` and the zip's SHA-256 is printed.
