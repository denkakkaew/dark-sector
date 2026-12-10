extends Node
## The kiosk's own behaviour (tickets 55, 58): no mouse pointer, the window kept
## full screen, and the one way staff close the game.
##
## What only Windows can stop (the Windows key, Alt+Tab, Ctrl+Alt+Del, Task
## Manager, edge swipes) is the kiosk account's job: KIOSK_SETUP.md. This is the
## part the game itself can do. Both switches live in Config's `kiosk` section,
## follow it live, and are honoured in release builds only, so a developer keeps
## a cursor and a window.
##
## Closing: the launcher (deploy/kiosk/DarkSectorKiosk.ps1) starts the game
## again whenever it exits, so a crash, Alt+F4 or Task Manager brings it back
## to the title. `staff_exit()` first leaves `FLAG_PATH` for the launcher, which
## then stops instead. If the flag can't be written the game stays open and
## says why: quitting anyway would only be relaunched at once.

const FLAG_PATH := "user://staff_exit.flag"

## Where the flag goes; a test points it elsewhere.
var flag_path: String = FLAG_PATH
## Hooks a test swaps, so it can run the release behaviour in a debug build
## and never touch the real window or quit the test run.
var is_release: Callable = func() -> bool: return not OS.is_debug_build()
var get_window_mode: Callable = func() -> int: return DisplayServer.window_get_mode()
var set_window_mode: Callable = func(mode: int) -> void: DisplayServer.window_set_mode(mode)
var set_mouse_mode: Callable = func(mode: int) -> void: Input.mouse_mode = mode
var quit_target: Callable = func() -> void: get_tree().quit()
## Why the last staff exit didn't happen, in Thai; "" when it did.
var last_problem := ""
## The full-screen mode to go back to: the one the game started in
## (project.godot's window/size/mode), or exclusive if it started windowed.
var fullscreen_mode: int = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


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


func _on_config_changed(section: String, key: String) -> void:
	if section != "kiosk":
		return
	if key == "hide_cursor":
		apply_cursor()
	elif key == "keep_fullscreen":
		keep_fullscreen()
