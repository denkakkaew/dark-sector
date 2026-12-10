extends Control
## Staff only: review the ranking board and delete a row (ticket 52).
##
## Reached from the staff screen's data tab ("จัดการกระดาน"), never from a
## visitor screen; the public board on Results is unchanged. Ten rows a page,
## tap one to select it (gold), then "ลบแถวนี้" twice: the first tap arms it
## red with the row's name and score, a second within DELETE_CONFIRM_SECONDS
## deletes. `Leaderboard.remove_entry()` backs the board up first, deletes
## only that exact row and writes the audit log; the result line says what
## was deleted and where the backup is.

const ROWS_PER_PAGE := 10
const DELETE_CONFIRM_SECONDS := 4.0
const ROW_FONT := 18
const DARK_TEXT := Color(0.29, 0.13, 0.02)
const LIGHT_TEXT := Color(0.95, 0.97, 1.0)
const DELETE_TEXT := "ลบแถวนี้"
## Columns: key, Thai heading, width, alignment.
const COLUMNS := [
	["rank", "อันดับ", 80.0, HORIZONTAL_ALIGNMENT_CENTER],
	["name", "ชื่อ", 250.0, HORIZONTAL_ALIGNMENT_LEFT],
	["score", "คะแนน", 140.0, HORIZONTAL_ALIGNMENT_RIGHT],
	["scene", "ไปถึง", 150.0, HORIZONTAL_ALIGNMENT_CENTER],
	["date", "วันที่เล่น", 330.0, HORIZONTAL_ALIGNMENT_LEFT],
]

## Where BACK goes: the staff screen, on its data tab. A test swaps it.
var exit_target: Callable = SceneRouter.show_display_calibration.bind("leaderboard")

var page: int = 0
## The selected row itself (not its index: indexes move when rows go).
var _selected: Dictionary = {}
var _delete_armed: float = 0.0
var _leaving := false
var _rows: Array[Button] = []

@onready var _count: Label = $Count
@onready var _list: VBoxContainer = $Card/List
@onready var _empty: Label = $Card/List/Empty
@onready var _page_label: Label = $Pager/PageLabel
@onready var _prev: Button = $Pager/PrevButton
@onready var _next: Button = $Pager/NextButton
@onready var _result: Label = $Result
@onready var _delete: Button = $Buttons/DeleteButton
@onready var _back: Button = $Buttons/BackButton


func _ready() -> void:
	_build_header()
	for i in ROWS_PER_PAGE:
		_rows.append(_build_row(i))
	_prev.pressed.connect(func() -> void: show_page(page - 1))
	_next.pressed.connect(func() -> void: show_page(page + 1))
	_delete.pressed.connect(press_delete)
	_back.pressed.connect(go_back)
	_list.move_child(_empty, -1)
	show_page(0)


func _process(delta: float) -> void:
	if _delete_armed > 0.0:
		_delete_armed -= delta
		if _delete_armed <= 0.0:
			_disarm()


func page_count() -> int:
	return maxi(1, ceili(Leaderboard.entries.size() / float(ROWS_PER_PAGE)))


func show_page(number: int) -> void:
	page = clampi(number, 0, page_count() - 1)
	_disarm()
	_refresh()


## Select the row shown in slot `slot` of this page (tests and taps).
func select_slot(slot: int) -> void:
	var index := page * ROWS_PER_PAGE + slot
	if index >= Leaderboard.entries.size():
		return
	_selected = Leaderboard.entries[index]
	_disarm()
	_refresh()


func selected_index() -> int:
	for i in Leaderboard.entries.size():
		if is_same(Leaderboard.entries[i], _selected):
			return i
	return -1


## Two taps: arm, then delete. Nothing happens with no row selected.
func press_delete() -> void:
	var index := selected_index()
	if index < 0:
		return
	if _delete_armed <= 0.0:
		_delete_armed = DELETE_CONFIRM_SECONDS
		_delete.theme_type_variation = &"KeyDanger"
		_delete.text = "ยืนยันลบ?"
		_result.text = "กดอีกครั้งเพื่อลบ %s (%s คะแนน) · กระดานจะถูกสำรองไว้ก่อน" % [
			_selected["name"], _score_text(int(_selected["score"]))]
		return
	var row := _selected
	_disarm()
	if Leaderboard.remove_entry(index, row):
		var backup := Leaderboard.last_backup_path.get_file()
		_result.text = "ลบ %s (%s คะแนน) แล้ว%s" % [row["name"], _score_text(int(row["score"])),
				"" if backup.is_empty() else " · สำรองไว้ก่อนใน " + backup]
		if not Leaderboard.storage_problem.is_empty():
			_result.text += "\n" + Leaderboard.storage_problem
	else:
		_result.text = "กระดานเปลี่ยนไปแล้ว ลองเลือกแถวใหม่"
	_selected = {}
	page = clampi(page, 0, page_count() - 1)
	_refresh()


func is_delete_armed() -> bool:
	return _delete_armed > 0.0


func go_back() -> void:
	if _leaving:
		return
	_leaving = true
	exit_target.call()


func _disarm() -> void:
	_delete_armed = 0.0
	if _delete != null:
		_delete.theme_type_variation = &"MenuPill"
		_delete.text = DELETE_TEXT


func _refresh() -> void:
	var total := Leaderboard.entries.size()
	_count.text = "%d แถว · เก็บได้สูงสุด %d" % [total, Leaderboard.max_entries()]
	_page_label.text = "หน้า %d/%d" % [page + 1, page_count()]
	_prev.disabled = page <= 0
	_next.disabled = page >= page_count() - 1
	_empty.visible = total == 0
	for slot in ROWS_PER_PAGE:
		var index := page * ROWS_PER_PAGE + slot
		var row := _rows[slot]
		row.visible = index < total
		if not row.visible:
			continue
		var entry: Dictionary = Leaderboard.entries[index]
		var chosen := is_same(entry, _selected)
		row.set_pressed_no_signal(chosen)
		var cells := row.get_node("Cells")
		var values := {
			"rank": str(index + 1),
			"name": entry["name"],
			"score": _score_text(int(entry["score"])),
			"scene": "ชนะ" if entry["won"] else "ด่าน %d" % int(entry["scene_reached"]),
			"date": String(entry.get("date", "")).replace("T", " ") if not String(entry.get("date", "")).is_empty() else "—",
		}
		for column in COLUMNS:
			var label: Label = cells.get_node(column[0])
			label.text = values[column[0]]
			label.add_theme_color_override("font_color", DARK_TEXT if chosen else LIGHT_TEXT)
	_delete.disabled = selected_index() < 0


func _build_header() -> void:
	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 8)
	for column in COLUMNS:
		var label := _cell(column)
		label.text = column[1]
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_color", Color(0.7, 0.8, 0.95))
		header.add_child(label)
	_list.add_child(header)


func _build_row(slot: int) -> Button:
	var row := Button.new()
	row.name = "Row%d" % slot
	row.toggle_mode = true
	row.focus_mode = Control.FOCUS_NONE
	row.theme_type_variation = &"ChoicePill"
	row.custom_minimum_size = Vector2(0, 34)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var style: StyleBox = _list.get_theme_stylebox(state, &"ChoicePill").duplicate()
		style.content_margin_top = 2.0
		style.content_margin_bottom = 2.0
		row.add_theme_stylebox_override(state, style)
	var cells := HBoxContainer.new()
	cells.name = "Cells"
	cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cells.set_anchors_preset(Control.PRESET_FULL_RECT)
	cells.offset_left = 18.0
	cells.offset_right = -18.0
	cells.add_theme_constant_override("separation", 8)
	for column in COLUMNS:
		var label := _cell(column)
		label.name = column[0]
		label.add_theme_font_size_override("font_size", ROW_FONT)
		cells.add_child(label)
	row.add_child(cells)
	row.pressed.connect(select_slot.bind(slot))
	_list.add_child(row)
	return row


func _cell(column: Array) -> Label:
	var label := Label.new()
	label.custom_minimum_size = Vector2(column[2], 0)
	label.horizontal_alignment = column[3]
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_FILL
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _score_text(score: int) -> String:
	var digits := str(score)
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return digits + out
