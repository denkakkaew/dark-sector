extends Node
## The ranking board, persisted locally in a `user://` file.
##
## The third of the three subsystems that outlive a level (sign-in, timer,
## ranking). It is an autoload for the same reason the other two are: a run is
## recorded at the very end, from a screen that knows nothing about the six
## screens the score was earned on.
##
## No backend, by design — this is a kiosk. The board is a JSON file on disk,
## rewritten whole on every insert, readable by a human with a text editor,
## which matters when the only debugging on a locked-down machine is opening it.
##
## Storage (tickets 47-49):
## - **Format 2:** `{format, saved_at, count, checksum, entries}`. The checksum is
##   the SHA-256 of the entries' JSON, so a damaged or hand-broken file is
##   noticed on load. A format-1 file (the plain array) still loads.
## - **Safe writes:** every save goes through `SafeFile`, so a crash or a full
##   disk leaves the previous file whole, and the copy before it is `.bak`.
## - **Recovery:** a file that fails its checks is kept as
##   `leaderboard.corrupt-<time>.json`, never overwritten, and the board comes
##   back from `.bak`, then from the newest dated backup. It starts empty only
##   when none of them reads.
## - **Backups:** the first save of each day copies the board into `backup_dir`
##   (the newest `MAX_BACKUPS` are kept); staff also have `backup_now()` and
##   `restore_latest_backup()` on the staff screen's data tab.
## - **Failures** never touch `entries`: the run stays on screen, the problem is
##   in `storage_problem` for the staff screen and the title's warning mark, and
##   the next save retries.

## Dated backups kept in `backup_dir`; older ones are deleted.
const MAX_BACKUPS: int = 30
## Staff changes to the board (ticket 52), one CSV line each, newest last.
const AUDIT_HEADER := "time,action,name,score,scene_reached,row_date,rows_after"
const MAX_AUDIT_LINES: int = 2000
const FORMAT: int = 2
## Longest name accepted. Kiosk names are call-signs, and the board has a fixed
## column for them — SignIn enforces the same number on the field itself.
const NAME_LIMIT: int = 12
## Shown for a run recorded with no name, which only happens when the game is
## launched straight into a gameplay scene during development.
const ANONYMOUS: String = "นิรนาม"

## Every row currently on the board, best first.
var entries: Array[Dictionary] = []
## Where the board is read from and written to. A variable rather than a
## constant so a test can point it at a throwaway file instead of stomping the
## player's real board.
var file_path: String = "user://leaderboard.json"
## Where dated backups go. A variable for the same reason as `file_path`.
var backup_dir: String = "user://backups"
## The staff audit log. A variable for the same reason.
var audit_path: String = "user://leaderboard_audit.csv"
## The backup the last staff change made first ("" = none).
var last_backup_path: String = ""
## Local time as "YYYY-MM-DDTHH:MM:SS". Tests swap it to step through days.
var clock: Callable = func() -> String: return Time.get_datetime_string_from_system(false, false)

## Emitted whenever `storage_problem`, `load_notice` or the last save changes.
signal storage_changed
## Why the last save failed, in Thai for staff; empty while saving works.
var storage_problem: String = ""
## What loading had to do (restored from a backup, kept a corrupt file), for
## staff; empty after a clean load or once staff acknowledge it.
var load_notice: String = ""
## When the board was last written successfully ("" = never this session).
var last_saved_at: String = ""

## The run recorded most recently, its position on the board, and whether it beat
## that player's previous best. Results reads these to highlight the row and to
## write its result line; they are the only reason `record()` returns anything.
var last_run: Dictionary = {}
var last_run_rank: int = -1
var last_run_personal_best: bool = false


func _ready() -> void:
	load_board()


## Take the current `GameState` as a finished run and put it on the board.
##
## `won` is passed in rather than derived here: reaching scene 4 and *clearing*
## scene 4 are the same `scene_index`, and only the screen that ended the run
## knows which of the two happened.
func record_run(won: bool) -> int:
	var name := GameState.player_name.strip_edges()
	return record({
		"name": ANONYMOUS if name.is_empty() else name,
		"score": GameState.score,
		"scene_reached": GameState.scene_index,
		"quiz_correct": GameState.quiz_correct_count,
		"quiz_total": GameState.quiz_total_count,
		"time": GameState.elapsed_time,
		"won": won,
		"date": clock.call(),
	})


## Insert one run, re-sort, trim and save. Returns the run's rank (0-based), or
## -1 when the board was already full of better scores and it didn't make it.
func record(fields: Dictionary) -> int:
	var entry := _sanitised(fields)
	# The sign-in screen refuses rude names; this catches one that got here
	# another way (a list that grew since, a launch straight into a battle).
	if not NameFilter.is_allowed(entry["name"]):
		entry["name"] = ANONYMOUS
	# Measured before the insert, or the run would always be its own best.
	last_run_personal_best = entry["score"] > best_score_for(entry["name"])

	entries.append(entry)
	sort_board()
	_trim()

	last_run = entry
	# `is_same` and not `==`: two players can post identical rows, and Dictionary
	# equality compares contents, so `find()` would happily return the other one.
	last_run_rank = -1
	for i in entries.size():
		if is_same(entries[i], entry):
			last_run_rank = i
			break

	save_board()
	return last_run_rank


## The most rows kept: staff's `[leaderboard] max_entries` (default 1,000).
## The screen shows fewer (see `VISIBLE_ROWS` in Results.gd).
func max_entries() -> int:
	return Config.get_int("leaderboard", "max_entries")


## Forget the last recorded run — the board itself is untouched. Called when a
## new run starts, so a board opened from the title has nothing highlighted on it.
func forget_last_run() -> void:
	last_run = {}
	last_run_rank = -1
	last_run_personal_best = false


## The best score this player has already posted, or -1 if they are new. -1 and
## not 0 so that a genuine zero-score first run still counts as a personal best.
func best_score_for(name: String) -> int:
	var best: int = -1
	var wanted := name.strip_edges().to_lower()
	for entry in entries:
		if String(entry["name"]).to_lower() == wanted:
			best = maxi(best, int(entry["score"]))
	return best


func top(count: int) -> Array[Dictionary]:
	var slice: Array[Dictionary] = []
	for i in mini(count, entries.size()):
		slice.append(entries[i])
	return slice


## Best first. Score decides it; the tie-breaks are there so that two players on
## the same score are separated by how far they got, then by how much of the
## science they got right, then by how fast — in that order, because that is the
## order the game asks for those things.
func sort_board() -> void:
	entries.sort_custom(_ranks_above)


static func _ranks_above(a: Dictionary, b: Dictionary) -> bool:
	if a["score"] != b["score"]:
		return a["score"] > b["score"]
	if a["scene_reached"] != b["scene_reached"]:
		return a["scene_reached"] > b["scene_reached"]
	if a["quiz_correct"] != b["quiz_correct"]:
		return a["quiz_correct"] > b["quiz_correct"]
	return a["time"] < b["time"]


func load_board() -> void:
	entries = []
	load_notice = ""
	last_saved_at = ""
	var target := ProjectSettings.globalize_path(file_path)
	var reason := ""
	if FileAccess.file_exists(target):
		var board: Variant = _read_board(target)
		if board != null:
			entries = board
			_trim()
			last_saved_at = Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(target))
			storage_changed.emit()
			return
		# Kept, never overwritten: whatever is in it may still be recoverable by hand.
		var kept := "%s.corrupt-%s.json" % [target.get_basename(), _stamp()]
		DirAccess.rename_absolute(target, kept)
		reason = "ไฟล์คะแนนเสีย เก็บไว้เป็น %s" % kept.get_file()
		push_warning("Leaderboard: %s failed its checks; kept as %s" % [target, kept])
	# The previous copy, then the dated backups, newest first. A missing main file
	# with a `.bak` beside it is a save cut off between its two renames.
	for candidate in [target + SafeFile.BACKUP_SUFFIX] + Array(backups()):
		if not FileAccess.file_exists(candidate):
			continue
		var board: Variant = _read_board(candidate)
		if board != null:
			entries = board
			_trim()
			load_notice = "%sกู้คะแนนคืนจาก %s" % ["" if reason.is_empty() else reason + " · ", candidate.get_file()]
			push_warning("Leaderboard: restored from %s" % candidate)
			save_board()
			storage_changed.emit()
			return
	if not reason.is_empty():
		load_notice = reason + " · ไม่มีสำรองที่อ่านได้ เริ่มกระดานใหม่"
	storage_changed.emit()


## Write the board. Returns false when it couldn't (see `storage_problem`);
## `entries` are untouched either way, and the next save tries again.
func save_board() -> bool:
	var error := SafeFile.write_text(file_path, board_text())
	if error != OK:
		storage_problem = "บันทึกคะแนนไม่ได้: %s" % SafeFile.reason_text()
		push_warning("Leaderboard: could not save %s: %s" % [file_path, SafeFile.last_error])
		storage_changed.emit()
		return false
	storage_problem = ""
	last_saved_at = clock.call()
	_daily_backup()
	storage_changed.emit()
	return true


## The board as it is written to disk (format 2).
func board_text() -> String:
	return JSON.stringify({
		"format": FORMAT,
		"saved_at": clock.call(),
		"count": entries.size(),
		"checksum": _checksum(JSON.parse_string(JSON.stringify(entries))),
		"entries": entries,
	}, "\t")


## Empties the board, after keeping a backup of it.
func clear() -> void:
	last_backup_path = backup_now()
	var rows := entries.size()
	entries = []
	forget_last_run()
	save_board()
	audit("clear", {"name": "%d rows" % rows}, 0)


## Staff delete one row (ticket 52). `expected` must be the very row at
## `index` (`is_same`), so a board that changed under the staff screen never
## loses the wrong score. The board is backed up first and the delete is
## written to the audit log. Returns false when the row didn't match.
func remove_entry(index: int, expected: Dictionary) -> bool:
	if index < 0 or index >= entries.size() or not is_same(entries[index], expected):
		return false
	last_backup_path = backup_now()
	var row: Dictionary = entries[index]
	entries.remove_at(index)
	if is_same(last_run, row):
		forget_last_run()
	save_board()
	audit("delete", row, entries.size())
	return true


## Append one staff change to the audit log (through SafeFile, capped).
func audit(action: String, row: Dictionary, rows_after: int) -> void:
	var fields := [clock.call(), action, String(row.get("name", "")), str(row.get("score", "")),
			str(row.get("scene_reached", "")), String(row.get("date", "")), str(rows_after)]
	var line := ",".join(fields.map(_csv_field))
	var lines: PackedStringArray = []
	if FileAccess.file_exists(audit_path):
		for one in FileAccess.get_file_as_string(audit_path).split("\n", false):
			if one != AUDIT_HEADER and not one.strip_edges().is_empty():
				lines.append(one)
	lines.append(line)
	if lines.size() > MAX_AUDIT_LINES:
		lines = lines.slice(lines.size() - MAX_AUDIT_LINES)
	if SafeFile.write_text(audit_path, AUDIT_HEADER + "\n" + "\n".join(lines) + "\n") != OK:
		storage_problem = "บันทึกประวัติการแก้ไขไม่ได้: %s" % SafeFile.reason_text()
		storage_changed.emit()


static func _csv_field(value: Variant) -> String:
	var text := str(value)
	if text.contains(",") or text.contains("\"") or text.contains("\n"):
		return "\"" + text.replace("\"", "\"\"") + "\""
	return text


## Copy the board as it is on disk into a new dated backup. Returns the file
## written, or "" when there was nothing to copy or the copy failed.
func backup_now() -> String:
	if not FileAccess.file_exists(file_path) or not _ensure_backup_dir():
		return ""
	var path := backup_dir.path_join("leaderboard-%s.json" % _stamp())
	if SafeFile.copy(file_path, path) != OK:
		storage_problem = "สำรองคะแนนไม่ได้: %s" % SafeFile.reason_text()
		storage_changed.emit()
		return ""
	prune_backups()
	storage_changed.emit()
	return path


## Replace the board with the newest backup that reads. The board as it was is
## backed up first, so a second restore undoes the first. Returns the backup
## restored from, or "" when no backup reads.
func restore_latest_backup() -> String:
	for candidate in backups():
		var board: Variant = _read_board(candidate)
		if board == null:
			continue
		last_backup_path = backup_now()
		entries = board
		_trim()
		forget_last_run()
		save_board()
		audit("restore", {"name": candidate.get_file()}, entries.size())
		return candidate
	return ""


## Every dated backup, newest first (absolute paths).
func backups() -> PackedStringArray:
	var out: PackedStringArray = []
	var folder := ProjectSettings.globalize_path(backup_dir)
	if not DirAccess.dir_exists_absolute(folder):
		return out
	for name in DirAccess.get_files_at(folder):
		if name.begins_with("leaderboard-") and name.ends_with(".json"):
			out.append(folder.path_join(name))
	out.sort()
	out.reverse()
	return out


## Delete all but the newest `MAX_BACKUPS` backups.
func prune_backups() -> void:
	var all := backups()
	for i in range(MAX_BACKUPS, all.size()):
		DirAccess.remove_absolute(all[i])


## Staff have seen what loading had to do.
func acknowledge_notice() -> void:
	load_notice = ""
	storage_changed.emit()


## True while staff should look at the data tab.
func needs_attention() -> bool:
	return not storage_problem.is_empty() or not load_notice.is_empty()


## The board file's size in bytes (0 when there is none).
func file_bytes() -> int:
	var file := FileAccess.open(file_path, FileAccess.READ)
	return 0 if file == null else file.get_length()


func _trim() -> void:
	var cap := max_entries()
	if entries.size() > cap:
		entries.resize(cap)


## The first save of each day keeps a dated copy.
func _daily_backup() -> void:
	var today := "leaderboard-%s-" % String(clock.call()).substr(0, 10)
	for path in backups():
		if path.get_file().begins_with(today):
			return
	backup_now()


func _ensure_backup_dir() -> bool:
	var folder := ProjectSettings.globalize_path(backup_dir)
	if DirAccess.dir_exists_absolute(folder):
		return true
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		storage_problem = "สร้างโฟลเดอร์สำรอง %s ไม่ได้" % folder
		storage_changed.emit()
		return false
	return true


## The rows in a board file, sanitised and sorted, or null when it isn't a
## board: unreadable, not JSON, the wrong shape, or failing its count/checksum.
func _read_board(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text := file.get_as_text()
	file.close()
	# A parser instance rather than `JSON.parse_string()`: the static helper logs
	# an engine ERROR of its own on bad input, and a corrupt board is a condition
	# this handles, not a fault to shout about on a kiosk screen.
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	var rows: Variant = null
	if json.data is Array:
		rows = json.data  # format 1, before checksums
	elif json.data is Dictionary:
		var board: Dictionary = json.data
		if int(board.get("format", 0)) != FORMAT or not (board.get("entries") is Array):
			return null
		var listed: Array = board["entries"]
		if int(board.get("count", -1)) != listed.size() or String(board.get("checksum", "")) != _checksum(listed):
			return null
		rows = listed
	else:
		return null
	var out: Array[Dictionary] = []
	for row in rows:
		if row is Dictionary:
			out.append(_sanitised(row))
	out.sort_custom(_ranks_above)
	return out


static func _checksum(rows: Variant) -> String:
	return JSON.stringify(rows).sha256_text()


func _stamp() -> String:
	return String(clock.call()).replace("T", "-").replace(":", "")


## Coerce one row into the shape the rest of this file assumes.
##
## Everything JSON gives back is a float, and anything hand-edited into the file
## may be missing or the wrong type entirely. Doing this once on the way in means
## no caller — sorter, board, screen — has to defend itself.
func _sanitised(row: Dictionary) -> Dictionary:
	var quiz_total := maxi(0, int(row.get("quiz_total", 0)))
	return {
		"name": String(row.get("name", ANONYMOUS)).strip_edges().substr(0, NAME_LIMIT),
		"score": maxi(0, int(row.get("score", 0))),
		"scene_reached": clampi(int(row.get("scene_reached", 1)), 1, CampaignData.count()),
		"quiz_correct": clampi(int(row.get("quiz_correct", 0)), 0, quiz_total),
		"quiz_total": quiz_total,
		"time": maxf(0.0, float(row.get("time", 0.0))),
		"won": bool(row.get("won", false)),
		# When the run was recorded; "" for rows from before dates were kept.
		"date": String(row.get("date", "")),
	}
