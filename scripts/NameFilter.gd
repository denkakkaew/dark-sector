class_name NameFilter
## Refuses rude names on the sign-in screen (ticket 51).
##
## The words live in `res://assets/data/blocked_names.txt` (shipped; its header
## explains the format) plus, at the kiosk, `user://blocked_names.txt` for
## staff additions without a rebuild. Two tiers keep false positives down:
## `[anywhere]` words are caught inside any name, `[whole]` words only as the
## whole name or one word of it (so "ass" never blocks "Cassie"), and `[allow]`
## words are taken out of a name before the `[anywhere]` check.
##
## Names and words are both put through `normalise()`, so spacing, case,
## punctuation, look-alike digits, Thai tone marks and stretched letters don't
## get a word past the list. A refused name is never stored or logged.

const LIST_PATH := "res://assets/data/blocked_names.txt"
const STAFF_LIST_PATH := "user://blocked_names.txt"

## Digits and symbols read as the letter they stand in for.
const LOOK_ALIKES := {"0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s", "!": "i"}
## Thai tone marks, maitaikhu and thanthakhat: dropped, so "เหี่ย" is "เหี้ย".
const THAI_MARKS := ["็", "่", "้", "๊", "๋", "์"]

## The lists, normalised; loaded on first use. Tests point the paths elsewhere.
static var list_path: String = LIST_PATH
static var staff_list_path: String = STAFF_LIST_PATH
static var _anywhere: PackedStringArray = []
static var _whole: PackedStringArray = []
static var _allow: PackedStringArray = []
static var _loaded: bool = false


## True when `name` may go on the board.
static func is_allowed(name: String) -> bool:
	return reason(name).is_empty()


## The list word a name was refused for, or "" when it is fine. For tests:
## the screen never shows it and nothing stores it.
static func reason(name: String) -> String:
	_load()
	# The whole-word tier: every word of the name on its own, and the name.
	var words: Array = [name]
	for word in name.replace("\t", " ").split(" ", false):
		words.append(word)
	for one in ["-", "_", ".", ","]:
		var more: Array = []
		for word in words:
			more.append_array(Array(String(word).split(one, false)))
		words.append_array(more)
	for word in words:
		var simple := normalise(word)
		if not simple.is_empty() and simple in _whole and not simple in _allow:
			return simple
	# The anywhere tier, after taking out the allowed words.
	var whole := normalise(name)
	for allowed in _allow:
		whole = whole.replace(allowed, "")
	for blocked in _anywhere:
		if whole.contains(blocked):
			return blocked
	return ""


## Lower case, look-alikes read as letters, only Latin and Thai letters kept,
## Thai tone marks dropped, runs of one letter collapsed.
static func normalise(text: String) -> String:
	var out := ""
	var last := ""
	for character in text.to_lower():
		var code := character.unicode_at(0)
		if code >= 0x0E50 and code <= 0x0E59:  # Thai digits
			character = str(code - 0x0E50)
		character = LOOK_ALIKES.get(character, character)
		code = character.unicode_at(0)
		var latin := code >= 0x61 and code <= 0x7A
		var thai := code >= 0x0E01 and code <= 0x0E4E and not character in THAI_MARKS
		if not (latin or thai) or character == last:
			continue
		out += character
		last = character
	return out


## Read the lists again (after staff edit the file, or in tests). Not named
## `reload`: `NameFilter.reload()` would call Script.reload() on this class.
static func reload_lists() -> void:
	_loaded = false
	_load()


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_anywhere = []
	_whole = []
	_allow = []
	for path in [list_path, staff_list_path]:
		if not FileAccess.file_exists(path):
			if path == list_path:
				push_warning("NameFilter: %s is missing; no names are refused" % path)
			continue
		var section := "anywhere"
		for line in FileAccess.get_file_as_string(path).split("\n"):
			var entry := line.strip_edges()
			if entry.is_empty() or entry.begins_with("#"):
				continue
			if entry.begins_with("[") and entry.ends_with("]"):
				section = entry.substr(1, entry.length() - 2).to_lower()
				continue
			var simple := normalise(entry)
			if simple.is_empty():
				continue
			match section:
				"anywhere":
					_anywhere.append(simple)
				"whole":
					_whole.append(simple)
				"allow":
					_allow.append(simple)
