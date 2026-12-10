extends GdUnitTestSuite
## A scene placed inside another scene must carry its anchors on the placed
## node, the way the editor writes them.
##
## Running from source, a placed scene takes its root's anchors from its own
## file. An exported build does not: the title's SETTINGS pop-up and space
## backdrop came out with every anchor at 0 in the Windows and web builds, so
## the pop-up sat in the top-left corner with no dim behind it, while every
## test and screenshot (all run from source) looked right. This reads the
## scene files themselves, because no test running from source can see it.

const SCENE_DIRS: PackedStringArray = ["res://scenes", "res://scenes/sets"]


func _scene_paths() -> PackedStringArray:
	var out := PackedStringArray()
	for dir in SCENE_DIRS:
		for file in DirAccess.get_files_at(dir):
			if file.ends_with(".tscn"):
				out.append(dir.path_join(file))
	return out


## Each `[node ...]` block of a .tscn: its header line and its property lines.
func _blocks(text: String) -> Array:
	var out := []
	for chunk in ("\n" + text).split("\n[node ", false):
		if not chunk.begins_with("name="):
			continue
		var lines := chunk.split("\n")
		out.append({"header": "[node " + lines[0], "props": lines.slice(1)})
	return out


func _anchors_set(props: PackedStringArray) -> bool:
	for line in props:
		for key in ["anchor_left", "anchor_top", "anchor_right", "anchor_bottom"]:
			if line.begins_with(key + " =") and not line.ends_with("= 0.0"):
				return true
	return false


func _ext_paths(text: String) -> Dictionary:
	var out := {}
	var regex := RegEx.create_from_string('\\[ext_resource [^\\]]*path="([^"]+)"[^\\]]*id="([^"]+)"')
	for m in regex.search_all(text):
		out[m.get_string(2)] = m.get_string(1)
	return out


func test_every_placed_scene_with_a_stretched_root_carries_its_anchors() -> void:
	var instance := RegEx.create_from_string('name="([^"]+)"[^\\]]*instance=ExtResource\\("([^"]+)"\\)')
	var missing := []
	var checked := 0
	for path in _scene_paths():
		var text := FileAccess.get_file_as_string(path)
		var ext := _ext_paths(text)
		for block in _blocks(text):
			var m := instance.search(block["header"])
			if m == null or not ext.has(m.get_string(2)):
				continue
			var sub: String = ext[m.get_string(2)]
			if not sub.ends_with(".tscn"):
				continue
			var sub_blocks := _blocks(FileAccess.get_file_as_string(sub))
			if sub_blocks.is_empty() or not _anchors_set(sub_blocks[0]["props"]):
				continue
			checked += 1
			if not _anchors_set(block["props"]):
				missing.append("%s: %s (%s)" % [path, m.get_string(1), sub])
	assert_int(checked).is_greater(0)
	assert_array(missing).is_empty()

