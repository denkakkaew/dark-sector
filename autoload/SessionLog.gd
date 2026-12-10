extends Node
## How long visitors really play (tracker ticket 40), so staff can check the
## 2-3 minute target against real children rather than a guess.
##
## `SceneRouter` tells it about every screen change; it times each phase of a
## run — sign-in, then each scene's briefing, quiz and battle (the battle with
## its scene-cleared card), then the results — on the wall clock, pauses
## included, because that is what the queue waits through. When a run ends it
## appends one line to `PATH`, a CSV a spreadsheet opens:
##
##   finished_at, outcome, scenes, total_s, signin_s,
##   s1_briefing_s, s1_quiz_s, s1_battle_s, ... s4_battle_s, results_s,
##   quiz_correct, quiz_total, difficulty
##
## `outcome` is won, lost, exited (EXIT or the briefing's ✕) or idle (the idle
## reset). A run that never reached a briefing (a visitor who backed out of
## sign-in) is not written. **No names**: this is about time, not who.
##
## A write that fails is a warning, never a stop, like every other kiosk file.
## The file keeps the last `MAX_RUNS` runs. `summary()` is what the staff
## screen's timing tab shows.

const PATH := "user://sessions.csv"
const MAX_RUNS := 500
const HEADER := "finished_at,outcome,scenes,total_s,signin_s,s1_briefing_s,s1_quiz_s,s1_battle_s,s2_briefing_s,s2_quiz_s,s2_battle_s,s3_briefing_s,s3_quiz_s,s3_battle_s,s4_briefing_s,s4_quiz_s,s4_battle_s,results_s,quiz_correct,quiz_total,difficulty"
const DIFFICULTY_NAMES := ["easy", "medium", "hard"]

## Where the log is written; a test points it at a temporary file.
var path: String = PATH
## Why the last write failed, in Thai for the staff screen; "" while it works.
var storage_problem: String = ""

var _active: bool = false
var _started_ms: int = 0
var _phase: String = ""
var _phase_started_ms: int = 0
var _times: Dictionary = {}
var _scenes_reached: int = 0
var _outcome: String = ""
## A clock a test can drive; real runs read the system's.
var now_ms: Callable = Time.get_ticks_msec


func is_active() -> bool:
	return _active


## A visitor starts (sign-in, or START straight into a run).
func begin_run() -> void:
	if _active:
		return
	_active = true
	_started_ms = now_ms.call()
	_times = {}
	_phase = ""
	_scenes_reached = 0
	_outcome = ""


## A screen change: close the phase that was running, open the next.
func enter(scene_path: String) -> void:
	if not _active:
		return
	_close_phase()
	var name := _phase_name(scene_path)
	if name.is_empty():
		return
	_phase = name
	_phase_started_ms = now_ms.call()
	if scene_path == SceneRouter.BRIEFING:
		_scenes_reached = maxi(_scenes_reached, GameState.scene_index)


## The run is over: write its line (if it got as far as a briefing). A won or
## lost run set its outcome when it reached the board, so leaving the board
## then logs that, not "exited".
func end_run(outcome: String) -> void:
	if not _active:
		return
	if not _outcome.is_empty():
		outcome = _outcome
	_close_phase()
	_active = false
	_outcome = ""
	if _scenes_reached == 0:
		return
	_append(_line(outcome))


## The run reached its end (the board): how it ended, logged when the visitor
## leaves the board.
func set_outcome(outcome: String) -> void:
	if _active:
		_outcome = outcome


func _phase_name(scene_path: String) -> String:
	var scene := GameState.scene_index
	match scene_path:
		SceneRouter.SIGN_IN:
			return "signin"
		SceneRouter.BRIEFING:
			return "s%d_briefing" % scene
		SceneRouter.QUIZ:
			return "s%d_quiz" % scene
		SceneRouter.GAME:
			return "s%d_battle" % scene
		SceneRouter.RESULTS:
			return "results"
	return ""


func _close_phase() -> void:
	if _phase.is_empty():
		return
	_times[_phase] = _times.get(_phase, 0.0) + (now_ms.call() - _phase_started_ms) / 1000.0
	_phase = ""


func _line(outcome: String) -> String:
	var fields: PackedStringArray = [
		Time.get_datetime_string_from_system(false, true),
		outcome,
		str(_scenes_reached),
		"%.1f" % ((now_ms.call() - _started_ms) / 1000.0),
	]
	for column in HEADER.split(",").slice(4, 18):
		var key := column.trim_suffix("_s")
		fields.append("%.1f" % _times[key] if _times.has(key) else "")
	fields.append(str(GameState.quiz_correct_count))
	fields.append(str(GameState.quiz_total_count))
	fields.append(DIFFICULTY_NAMES[GameState.difficulty])
	return ",".join(fields)


func _append(line: String) -> void:
	var lines := _read_lines()
	lines.append(line)
	if lines.size() > MAX_RUNS:
		lines = lines.slice(lines.size() - MAX_RUNS)
	# Through SafeFile: a crash mid-rewrite must not lose the 499 runs before it.
	var text := HEADER + "\n" + "\n".join(lines) + "\n"
	if SafeFile.write_text(path, text) != OK:
		storage_problem = "บันทึกเวลารอบเล่นไม่ได้: %s" % SafeFile.reason_text()
		push_warning("SessionLog: could not write %s: %s" % [path, SafeFile.last_error])
		return
	storage_problem = ""


## Every logged run's line, oldest first (without the header).
func _read_lines() -> PackedStringArray:
	var out: PackedStringArray = []
	if not FileAccess.file_exists(path):
		return out
	var text := FileAccess.get_file_as_string(path)
	for one in text.split("\n", false):
		if one != HEADER and not one.strip_edges().is_empty():
			out.append(one.strip_edges())
	return out


## For the staff screen: the number of runs logged, the last run's length and
## the median of the last ten (in seconds; -1 when there are none).
func summary() -> Dictionary:
	var totals: Array[float] = []
	for one in _read_lines():
		var parts := one.split(",")
		if parts.size() > 3:
			totals.append(float(parts[3]))
	if totals.is_empty():
		return {"runs": 0, "last": -1.0, "median": -1.0}
	var recent: Array[float] = totals.slice(maxi(0, totals.size() - 10))
	recent.sort()
	var mid := recent.size() / 2
	var median: float = recent[mid] if recent.size() % 2 == 1 else (recent[mid - 1] + recent[mid]) / 2.0
	return {"runs": totals.size(), "last": totals[-1], "median": median}
