class_name SafeFile
## Writes a file so that a failure can never leave it half-written (ticket 49).
##
## The kiosk can lose power, be switched off mid-save or run out of disk. A
## plain `FileAccess.open(path, WRITE)` truncates the file first, so any of
## those turns a good leaderboard into an empty one. `write_text()` instead:
##
##   1. checks there is room on the disk,
##   2. writes the new text to `<path>.tmp` and reads it back,
##   3. moves the current file aside to `<path>.bak` (the previous copy),
##   4. renames the temp file into place, putting the `.bak` back if that fails.
##
## On any failure the file at `path` is exactly what it was, and the reason is
## in `last_error`. Every file the game itself writes goes through here:
## the leaderboard, the session log and `game.cfg`.

## Bytes kept free beyond the file itself, so a save never fills the disk.
const SPARE_BYTES: int = 1024 * 1024
const TEMP_SUFFIX := ".tmp"
const BACKUP_SUFFIX := ".bak"

## Why the last write failed, in English for the log; empty after a success.
static var last_error: String = ""
## The same as a key: "", "no_folder", "disk_full", "cant_write", "readback"
## or "rename". `reason_text()` turns it into Thai for the staff screen.
static var last_reason: String = ""
## Tests replace this to simulate a full disk: it gets the folder's absolute
## path and returns the free bytes. Empty means ask the disk.
static var space_left_override: Callable = Callable()


## Write `text` to `path` safely. Returns OK, or an error with `last_error` set.
static func write_text(path: String, text: String) -> Error:
	last_error = ""
	last_reason = ""
	var target := ProjectSettings.globalize_path(path)
	var folder := target.get_base_dir()
	if not DirAccess.dir_exists_absolute(folder):
		return _fail(ERR_FILE_BAD_PATH, "no_folder", "the folder %s does not exist" % folder)
	var needed := text.to_utf8_buffer().size() + SPARE_BYTES
	var free := space_left(folder)
	if free >= 0 and free < needed:
		return _fail(ERR_FILE_CANT_WRITE, "disk_full", "the disk is full (%d bytes free, %d needed)" % [free, needed])

	var temp := target + TEMP_SUFFIX
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return _fail(FileAccess.get_open_error(), "cant_write", "could not create %s" % temp)
	var stored := file.store_string(text)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if not stored or write_error != OK:
		DirAccess.remove_absolute(temp)
		return _fail(ERR_FILE_CANT_WRITE, "cant_write", "could not write %s" % temp)
	# Read it back: a disk that accepted the bytes but kept different ones is
	# caught here, before the good copy is touched.
	if FileAccess.get_file_as_string(temp) != text:
		DirAccess.remove_absolute(temp)
		return _fail(ERR_FILE_CORRUPT, "readback", "%s did not read back as written" % temp)

	var backup := target + BACKUP_SUFFIX
	var had_original := FileAccess.file_exists(target)
	if had_original:
		if FileAccess.file_exists(backup):
			DirAccess.remove_absolute(backup)
		var aside := DirAccess.rename_absolute(target, backup)
		if aside != OK:
			DirAccess.remove_absolute(temp)
			return _fail(aside, "rename", "could not move %s aside" % target)
	var swapped := DirAccess.rename_absolute(temp, target)
	if swapped != OK:
		if had_original:
			DirAccess.rename_absolute(backup, target)
		DirAccess.remove_absolute(temp)
		return _fail(swapped, "rename", "could not move the new file into place at %s" % target)
	return OK


## Copy one file to another safely (backups). Returns OK or an error.
static func copy(from: String, to: String) -> Error:
	if not FileAccess.file_exists(from):
		return _fail(ERR_FILE_NOT_FOUND, "cant_write", "%s does not exist" % from)
	return write_text(to, FileAccess.get_file_as_string(from))


## Free bytes in `folder` (absolute), or -1 when the disk won't say.
static func space_left(folder: String) -> int:
	if space_left_override.is_valid():
		return space_left_override.call(folder)
	var dir := DirAccess.open(folder)
	if dir == null:
		return -1
	return dir.get_space_left()


## The last failure in Thai, for staff, with what to do about it.
static func reason_text() -> String:
	match last_reason:
		"disk_full":
			return "ดิสก์เต็ม ลบไฟล์ที่ไม่ใช้ออกจากเครื่องแล้วลองใหม่"
		"no_folder":
			return "ไม่พบโฟลเดอร์ข้อมูลของเกม"
		"readback":
			return "เขียนแล้วอ่านกลับไม่ตรง ดิสก์อาจมีปัญหา"
		"rename":
			return "สลับไฟล์ไม่ได้ ไฟล์อาจถูกโปรแกรมอื่นเปิดค้างไว้"
		"":
			return ""
	return "เขียนไฟล์ไม่ได้ ไฟล์หรือโฟลเดอร์อาจเป็นแบบอ่านอย่างเดียว"


static func _fail(code: Error, reason_key: String, reason: String) -> Error:
	last_reason = reason_key
	last_error = reason
	push_warning("SafeFile: %s (error %d)" % [reason, code])
	return code if code != OK else FAILED
