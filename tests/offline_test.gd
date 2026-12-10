# gdUnit4 audit for ticket 45: the kiosk build runs with the network unplugged.
#
# The game itself never opened a connection, but nothing stopped one arriving
# with a new screen or an addon. This walks every file that ships in the
# Windows build and fails on anything that reaches the network or loads from
# outside the project, and checks the build leaves the development folders
# (gdUnit4, which does have an update check and a TCP runner, and the tests)
# out of the package.
extends GdUnitTestSuite

## Folders the Windows preset leaves out; nothing in them ships.
const NOT_SHIPPED := ["addons", "tests", "tools", "blender", "temp", "planning", "docs", "build", "reports", ".godot"]
const SCANNED := ["gd", "tscn", "tres", "godot", "cfg", "json", "gdshader"]
## Anything that talks to a network, opens a browser or reaches the page.
const NETWORK := [
	"HTTPRequest", "HTTPClient", "WebSocketPeer", "WebSocketMultiplayerPeer", "StreamPeerTCP",
	"TCPServer", "PacketPeerUDP", "UDPServer", "ENetMultiplayerPeer", "ENetConnection",
	"WebRTCPeerConnection", "JavaScriptBridge", "shell_open", "http://", "https://",
]
## The Windows fonts the UI font falls back to for symbols. They ship with
## every Windows 10 and 11 install, so they are on the kiosk offline too.
const WINDOWS_FONTS := ["Segoe UI Symbol", "Segoe UI Emoji", "Segoe UI", "Arial"]


func _shipped_files(folder: String = "res://") -> PackedStringArray:
	var out: PackedStringArray = []
	for name in DirAccess.get_directories_at(folder):
		# Hidden folders (.godot, .claude, .git) are never exported.
		if (folder == "res://" and name in NOT_SHIPPED) or name.begins_with("."):
			continue
		out.append_array(_shipped_files(folder.path_join(name)))
	for name in DirAccess.get_files_at(folder):
		if name.get_extension() in SCANNED and name != "export_presets.cfg":
			out.append(folder.path_join(name))
	return out


func test_nothing_that_ships_reaches_the_network() -> void:
	var files := _shipped_files()
	assert_int(files.size()).is_greater(50)
	var found: PackedStringArray = []
	for path in files:
		var text := FileAccess.get_file_as_string(path)
		for word in NETWORK:
			if text.contains(word):
				found.append("%s: %s" % [path, word])
	assert_array(found).override_failure_message("network use in shipped files:\n" + "\n".join(found)).is_empty()


func test_nothing_loads_from_outside_the_project() -> void:
	var found: PackedStringArray = []
	var outside := RegEx.create_from_string("(?i)(path=\"(?!res://|uid://)[^\"]*\"|\"[a-z]:[/\\\\]|file://)")
	for path in _shipped_files():
		if path.get_extension() in ["tscn", "tres"]:
			for hit in outside.search_all(FileAccess.get_file_as_string(path)):
				found.append("%s: %s" % [path, hit.get_string()])
	assert_array(found).override_failure_message("\n".join(found)).is_empty()


func test_every_font_is_bundled_or_a_windows_font() -> void:
	var names := RegEx.create_from_string("font_names = PackedStringArray\\(([^)]*)\\)")
	var checked := 0
	for path in _shipped_files():
		if path.get_extension() != "tres":
			continue
		for hit in names.search_all(FileAccess.get_file_as_string(path)):
			for one in hit.get_string(1).split(","):
				var family := one.strip_edges().trim_prefix("\"").trim_suffix("\"")
				assert_bool(family in WINDOWS_FONTS) \
					.override_failure_message("%s asks for the system font %s" % [path, family]).is_true()
				checked += 1
	assert_int(checked).is_greater(0)
	# The Thai text itself is a bundled file, never a system font.
	assert_str(FileAccess.get_file_as_string("res://assets/font/ui_font.tres")) \
		.contains("res://assets/font/NotoSansThai")


func test_the_windows_build_leaves_the_development_folders_out() -> void:
	var presets := ConfigFile.new()
	assert_int(presets.load("res://export_presets.cfg")).is_equal(OK)
	var windows := ""
	for section in presets.get_sections():
		if section.begins_with("preset.") and not section.ends_with(".options") \
				and presets.get_value(section, "name") == "Windows Desktop":
			windows = section
	assert_str(windows).is_not_empty()
	var excluded: String = presets.get_value(windows, "exclude_filter")
	for folder in ["addons", "tests", "tools", "blender", "temp", "planning", "docs", "build", "reports"]:
		assert_str(excluded).override_failure_message("%s/* ships in the Windows build" % folder) \
			.contains("%s/*" % folder)
	# A hidden file at the root is exported when its type is a resource (JSON
	# is): the editor's MCP config must be named here to stay out.
	assert_str(excluded).contains(".mcp.json")
	# One file to copy: the game data is inside the .exe.
	assert_bool(presets.get_value(windows + ".options", "binary_format/embed_pck")).is_true()
