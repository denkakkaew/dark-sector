extends Node
## The kiosk's own behaviour (tickets 55, 58): no mouse pointer, the window kept
## full screen, and the one way staff close the game.
##
## What only Windows can stop (the Windows key, Alt+Tab, Ctrl+Alt+Del, Task
## Manager, edge swipes) is the kiosk account's job: KIOSK_SETUP.md. This is the
## part the game itself can do. Both switches live in Config's `kiosk` section,
## follow it live, and are honoured in release builds only, so a developer keeps
## a cursor and a window. Never in a browser (the web build on GitHub Pages is
## a release build too): there the pointer is how a visitor clicks, and a page
## may not hold itself full screen. The heartbeat is the Windows launcher's, so
## it is off there as well.
##
## Freezing (ticket 61): in a release build this writes `HEARTBEAT_PATH` every
## `HEARTBEAT_SECONDS` from `_process`, which runs even while the battle is
## paused. A hung main loop stops writing it; the launcher sees it go stale
## for its -HangSeconds (30), kills the game and starts it again. After any
## restart staff didn't ask for, the launcher leaves `RECOVERED_PATH` (when,
## why, which screen); `last_recovery` holds it, the title's ⚠ shows while it
## is there and the staff screen's system tab says what happened until staff
## acknowledge it. `--simulate-freeze=<s>` and `--simulate-crash=<s>` after a
## `--` on the command line (the launcher's -GameArgs) fail on purpose, to
## test all of that on the kiosk without a special build.
##
## Closing: the launcher (deploy/kiosk/DarkSectorKiosk.ps1) starts the game
## again whenever it exits, so a crash, Alt+F4 or Task Manager brings it back
## to the title. `staff_exit()` first leaves `FLAG_PATH` for the launcher, which
## then stops instead. If the flag can't be written the game stays open and
## says why: quitting anyway would only be relaunched at once.

const FLAG_PATH := "user://staff_exit.flag"
const HEARTBEAT_PATH := "user://heartbeat"
const HEARTBEAT_SECONDS := 5.0
const RECOVERED_PATH := "user://recovered.txt"
const LAUNCHER_LOG := "user://launcher.log"
## The screens that belong to one mission, so the heartbeat names it.
const MISSION_SCREENS: PackedStringArray = ["Briefing", "Quiz", "Game"]

## The recovery notice changed (read at start, or acknowledged).
signal attention_changed

## Where the flag goes; a test points it elsewhere.
var flag_path: String = FLAG_PATH
## Hooks a test swaps, so it can run the release behaviour in a debug build
## and never touch the real window or quit the test run.
var is_release: Callable = func() -> bool: return locks_down(OS.is_debug_build(), OS.has_feature("web"))
var get_window_mode: Callable = func() -> int: return DisplayServer.window_get_mode()
var set_window_mode: Callable = func(mode: int) -> void: DisplayServer.window_set_mode(mode)
var set_mouse_mode: Callable = func(mode: int) -> void: Input.mouse_mode = mode
var quit_target: Callable = func() -> void: get_tree().quit()
var heartbeat_path: String = HEARTBEAT_PATH
var recovered_path: String = RECOVERED_PATH
var launcher_log_path: String = LAUNCHER_LOG
## The launcher's note about the last restart nobody asked for
## (time, cause, code, scene, mission); empty when there is none.
var last_recovery: Dictionary = {}
var _beat_in: float = 0.0
## What the command line asked to simulate: {"freeze": s} or {"crash": s}.
var simulate: Dictionary = {}
var _started_ms: int = 0
## Why the last staff exit didn't happen, in Thai; "" when it did.
var last_problem := ""
## The full-screen mode to go back to: the one the game started in
## (project.godot's window/size/mode), or exclusive if it started windowed.
var fullscreen_mode: int = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


## Whether a build gets the kiosk behaviour: a release build, not in a browser.
static func locks_down(debug_build: bool, web: bool) -> bool:
	return not debug_build and not web


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var start_mode: int = get_window_mode.call()
	if start_mode == DisplayServer.WINDOW_MODE_FULLSCREEN or start_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		fullscreen_mode = start_mode
	Config.changed.connect(_on_config_changed)
	var window := get_window()
	window.focus_entered.connect(keep_fullscreen)
	window.size_changed.connect(keep_fullscreen)
	apply_cursor()
	read_recovery()
	simulate = parse_simulation(OS.get_cmdline_user_args())
	_started_ms = Time.get_ticks_msec()
	if not simulate.is_empty():
		print("Kiosk: will simulate ", simulate)
	beat()


func _process(delta: float) -> void:
	_beat_in -= delta
	if _beat_in <= 0.0:
		beat()
	if not simulate.is_empty():
		_maybe_fail()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		keep_fullscreen()


## True when the mouse pointer should be hidden.
func hides_cursor() -> bool:
	return is_release.call() and Config.get_int("kiosk", "hide_cursor") == 1


## True when the window is held full screen.
func keeps_fullscreen() -> bool:
	return is_release.call() and Config.get_int("kiosk", "keep_fullscreen") == 1


func apply_cursor() -> void:
	set_mouse_mode.call(Input.MOUSE_MODE_HIDDEN if hides_cursor() else Input.MOUSE_MODE_VISIBLE)


## Back to full screen (`fullscreen_mode`) if the window was made a window or
## minimised (Win+D, a resolution change). Minimising fires a size change, so
## that is undone at once. Returns whether it had to.
func keep_fullscreen() -> bool:
	if not keeps_fullscreen():
		return false
	var mode: int = get_window_mode.call()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		return false
	set_window_mode.call(fullscreen_mode)
	return true


## Close the game for staff: leave the flag that stops the launcher, then quit.
## False, with `last_problem` set, if the flag couldn't be written.
func staff_exit() -> bool:
	var error := SafeFile.write_text(flag_path, Time.get_datetime_string_from_system() + "\n")
	if error != OK:
		last_problem = "ปิดเกมไม่ได้: " + SafeFile.reason_text()
		push_warning("Kiosk: could not write %s (%s); not quitting" % [flag_path, SafeFile.last_reason])
		return false
	last_problem = ""
	quit_target.call()
	return true


# ---- Heartbeat and recovery (ticket 61) ---------------------------------------

## Write the heartbeat (release builds): the time, the screen and the mission.
## A failure is ignored; the launcher then judges by the file's age alone.
func beat() -> bool:
	_beat_in = HEARTBEAT_SECONDS
	if not is_release.call():
		return false
	var file := FileAccess.open(heartbeat_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(heartbeat_text())
	file.close()
	return true


func heartbeat_text() -> String:
	var scene := get_tree().current_scene
	var scene_name := "-" if scene == null else scene.scene_file_path.get_file().get_basename()
	# A mission only means something on its own screens; the title keeps 1.
	var mission := GameState.scene_index if scene_name in MISSION_SCREENS else 0
	return "time=%s\nscene=%s\nmission=%d\n" % [
		Time.get_datetime_string_from_system(), scene_name, mission]


## Read the launcher's note, if there is one.
func read_recovery() -> void:
	last_recovery = {}
	if FileAccess.file_exists(recovered_path):
		var text := FileAccess.get_file_as_string(recovered_path)
		for line in text.split("\n", false):
			var at := line.find("=")
			if at > 0:
				last_recovery[line.left(at).strip_edges()] = line.substr(at + 1).strip_edges()
		if last_recovery.is_empty():
			last_recovery = {"cause": "unknown"}
	attention_changed.emit()


func has_recovery() -> bool:
	return not last_recovery.is_empty()


## Staff saw it: the note goes, and the ⚠ with it.
func acknowledge_recovery() -> void:
	if FileAccess.file_exists(recovered_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(recovered_path))
	last_recovery = {}
	attention_changed.emit()


## The note in words for staff, in Thai.
func recovery_text() -> String:
	if last_recovery.is_empty():
		return ""
	var cause: String = last_recovery.get("cause", "unknown")
	var code: String = last_recovery.get("code", "")
	var why: String
	match cause:
		"frozen":
			why = "เกมค้าง (ไม่ตอบสนอง %s วินาที)" % last_recovery.get("seconds", "?")
		"exit":
			why = "เกมถูกปิดโดยไม่ได้กดปุ่มปิดเกม" if code == "0" else "เกมปิดตัวเอง (รหัส %s)" % code
		"start_failed":
			why = "เปิดเกมไม่สำเร็จ"
		_:
			why = "ไม่ทราบสาเหตุ"
	var where: String = last_recovery.get("scene", "-")
	var mission: String = last_recovery.get("mission", "0")
	if mission != "0" and mission != "":
		where += " ภารกิจที่ " + mission
	return "เกมเริ่มใหม่อัตโนมัติ %s\nสาเหตุ: %s · หน้าจอ: %s" % [
		last_recovery.get("time", "?"), why, where]


## Restarts nobody asked for in the last day, from the launcher's log.
func restarts_in_last_day() -> int:
	if not FileAccess.file_exists(launcher_log_path):
		return 0
	var now := Time.get_unix_time_from_datetime_string(Time.get_datetime_string_from_system())
	var count := 0
	for line in FileAccess.get_file_as_string(launcher_log_path).split("\n", false):
		if line.length() < 19 or not line.contains("starting it again"):
			continue
		var at := Time.get_unix_time_from_datetime_string(line.left(19).replace(" ", "T"))
		if at > 0 and now - at <= 86400:
			count += 1
	return count


## `--simulate-freeze=<s>` / `--simulate-crash=<s>`: seconds after start.
static func parse_simulation(args: PackedStringArray) -> Dictionary:
	for arg in args:
		for kind in ["freeze", "crash"]:
			var prefix := "--simulate-%s=" % kind
			if arg.begins_with(prefix) and arg.substr(prefix.length()).is_valid_float():
				return {kind: maxf(0.0, arg.substr(prefix.length()).to_float())}
	return {}


func _maybe_fail() -> void:
	var kind: String = simulate.keys()[0]
	if (Time.get_ticks_msec() - _started_ms) / 1000.0 < simulate[kind]:
		return
	simulate = {}
	if kind == "crash":
		print("Kiosk: simulating a crash now (--simulate-crash)")
		OS.crash("Simulated crash (--simulate-crash)")
	else:
		print("Kiosk: simulating a freeze now (--simulate-freeze)")
		# The main loop never comes back: no frame, no input, no heartbeat.
		while true:
			OS.delay_msec(1000)


func _on_config_changed(section: String, key: String) -> void:
	if section != "kiosk":
		return
	if key == "hide_cursor":
		apply_cursor()
	elif key == "keep_fullscreen":
		keep_fullscreen()
