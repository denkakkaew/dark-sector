# gdUnit4 test suite for the title screen's two waving characters: the
# astronaut left of the menu (blender/export_astronaut.py) and the green alien
# right of it (blender/export_alien_mascot.py). Both are 3D models drawn
# through their own SubViewport by scripts/TitleCharacter.gd. Each of these
# failures is silent on screen:
# - an animation imported without looping waves once and then stands frozen
#   for the rest of the attract loop;
# - a lit astronaut shades its painted texture twice and stops matching the 2D
#   astronaut on the sign-in screen, and an alien with no light is a flat
#   green cut-out;
# - a decoration that takes touches makes a button behind it stop answering;
# - a model a few pixels too big lies over the menu.
extends GdUnitTestSuite

const TITLE := "res://scenes/Title.tscn"
const CHARACTERS := ["Astronaut", "Alien"]
## Generous for one character, and far below the 1.8M faces of the astronaut's source.
const MAX_TRIANGLES := 60000

var _title: Control


func before_test() -> void:
	_title = auto_free(load(TITLE).instantiate())
	add_child(_title)
	_title.size = Vector2(1152, 648)


func _character(name: String) -> Control:
	return _title.get_node(name)


func test_each_character_waves_on_a_loop() -> void:
	for name: String in CHARACTERS:
		var player: AnimationPlayer = _character(name).player
		assert_object(player).override_failure_message("%s has no AnimationPlayer" % name).is_not_null()
		assert_bool(player.has_animation("wave")).is_true()
		var wave := player.get_animation("wave")
		assert_int(wave.loop_mode).override_failure_message(
			"%s waves once and freezes" % name).is_equal(Animation.LOOP_LINEAR)
		assert_float(wave.length).is_between(2.0, 8.0)
		assert_bool(player.is_playing()).is_true()
		assert_str(String(player.current_animation)).is_equal("wave")


func test_each_wave_moves_the_arm_and_returns_to_its_start() -> void:
	# A loop that does not end where it starts jumps once per cycle.
	for name: String in CHARACTERS:
		var wave: Animation = _character(name).player.get_animation("wave")
		var moving := 0
		for track in wave.get_track_count():
			if wave.track_get_type(track) != Animation.TYPE_ROTATION_3D or wave.track_get_key_count(track) < 2:
				continue
			var first: Quaternion = wave.track_get_key_value(track, 0)
			var last: Quaternion = wave.track_get_key_value(track, wave.track_get_key_count(track) - 1)
			assert_float(first.angle_to(last)).override_failure_message(
				"%s: %s ends the loop away from where it starts" % [name, wave.track_get_path(track)]).is_less(0.01)
			var widest := 0.0
			for k in wave.track_get_key_count(track):
				widest = maxf(widest, first.angle_to(wave.track_get_key_value(track, k)))
			if widest > deg_to_rad(10.0):
				moving += 1
		assert_int(moving).override_failure_message(
			"nothing in the %s's wave moves by more than 10°" % name).is_greater_equal(1)


func test_the_two_characters_wave_out_of_step() -> void:
	# Waves of the same length would line up and read as one machine.
	var a: float = _character("Astronaut").player.get_animation("wave").length
	var b: float = _character("Alien").player.get_animation("wave").length
	assert_float(absf(a - b)).is_greater(0.2)


func test_the_astronaut_is_drawn_unlit() -> void:
	for mesh: MeshInstance3D in _character("Astronaut").find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as BaseMaterial3D
			assert_int(material.shading_mode).is_equal(BaseMaterial3D.SHADING_MODE_UNSHADED)


func test_the_alien_is_lit() -> void:
	# Flat colours with no light are a cut-out: no roundness, spots lost.
	var alien := _character("Alien")
	for mesh: MeshInstance3D in alien.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as BaseMaterial3D
			assert_int(material.shading_mode).is_not_equal(BaseMaterial3D.SHADING_MODE_UNSHADED)
	var lights := alien.get_node("Viewport").find_children("*", "DirectionalLight3D", true, false)
	assert_int(lights.size()).override_failure_message("the alien's viewport has no light").is_greater_equal(1)


func test_each_model_stays_within_its_triangle_budget() -> void:
	for name: String in CHARACTERS:
		var triangles := 0
		for mesh: MeshInstance3D in _character(name).find_children("*", "MeshInstance3D", true, false):
			for surface in mesh.mesh.get_surface_count():
				var arrays := mesh.mesh.surface_get_arrays(surface)
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				triangles += indices.size() / 3 if indices.size() else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		assert_int(triangles).is_greater(0)
		assert_int(triangles).override_failure_message(
			"the %s has %d triangles" % [name, triangles]).is_less_equal(MAX_TRIANGLES)


func test_no_character_ever_takes_a_touch() -> void:
	for name: String in CHARACTERS:
		var controls: Array[Node] = [_character(name)]
		controls.append_array(_character(name).find_children("*", "Control", true, false))
		for control: Control in controls:
			assert_int(control.mouse_filter).override_failure_message(
				"%s catches touches meant for the menu" % control.name).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_no_character_covers_a_button_or_text() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	for name: String in CHARACTERS:
		var area := _character(name).get_global_rect()
		assert_bool(Rect2(Vector2.ZERO, Vector2(1152, 648)).encloses(area)).override_failure_message(
			"the %s runs off the screen" % name).is_true()
		for path in ["Layout/Column/Lockup/Logo", "Layout/Column/Lockup/Ribbon",
				"Layout/Column/Menu/StartButton", "Layout/Column/Menu/SignInButton",
				"Layout/Column/Menu/SettingsButton", "Tiles/LearnButton", "Tiles/RankButton",
				"Attract/Caption", "Attract/Caption/Destination", "Version"]:
			var other: Control = _title.get_node(path)
			assert_bool(area.intersects(_drawn_rect(other))).override_failure_message(
				"the %s lies over %s" % [name, path]).is_false()


func test_the_characters_stand_either_side_of_the_menu() -> void:
	await get_tree().process_frame
	var menu := _title.get_node("Layout/Column/Menu/StartButton") as Control
	var middle := menu.get_global_rect().get_center().x
	assert_float(_character("Astronaut").get_global_rect().end.x).is_less(middle)
	assert_float(_character("Alien").get_global_rect().position.x).is_greater(middle)


## Where a control really draws: a keep-aspect TextureRect (the logo, the
## ribbon) is wider than its picture.
func _drawn_rect(control: Control) -> Rect2:
	var area := control.get_global_rect()
	var picture := control as TextureRect
	if picture == null or picture.texture == null or picture.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED:
		return area
	var texture_size := picture.texture.get_size()
	var fit := minf(area.size.x / texture_size.x, area.size.y / texture_size.y)
	var drawn := texture_size * fit
	return Rect2(area.position + (area.size - drawn) / 2.0, drawn)


func test_each_viewport_renders_in_screen_pixels() -> void:
	# Sized in the panel's pixels, not the 1152×648 canvas's: a canvas-sized
	# render would be stretched ~1.7× on a 1080p kiosk and look soft.
	await get_tree().process_frame
	for name: String in CHARACTERS:
		var character := _character(name)
		var viewport: SubViewport = character.get_node("Viewport")
		assert_bool(viewport.transparent_bg).is_true()
		var scale := character.get_viewport().get_final_transform().get_scale()
		var expected := Vector2i((character.size * scale).ceil()).max(Vector2i.ONE)
		assert_vector(Vector2(viewport.size)).is_equal(Vector2(expected))


func test_each_character_floats_rather_than_stands() -> void:
	# Leaning, and never at the same angle and height from one moment to the next.
	await get_tree().process_frame
	for name: String in CHARACTERS:
		var pivot: Node3D = _character(name).pivot
		assert_float(absf(pivot.rotation_degrees.z)).override_failure_message(
			"the %s stands upright instead of floating at a lean" % name).is_greater(3.0)
		var before := pivot.transform
		_character(name)._float(1.5)
		assert_bool(pivot.transform.is_equal_approx(before)).override_failure_message(
			"the %s does not drift" % name).is_false()


func test_the_characters_mirror_each_other() -> void:
	# Each leans away from the menu, and they drift on different periods so the
	# pair never rocks in step.
	var astronaut := _character("Astronaut")
	var alien := _character("Alien")
	assert_float(signf(astronaut.lean)).is_equal(-signf(alien.lean))
	for knob in ["rock", "nod", "turn", "bob", "sway"]:
		var a: Vector2 = astronaut.get(knob)
		var b: Vector2 = alien.get(knob)
		assert_float(a.y).override_failure_message("both %s on the same period" % knob).is_not_equal(b.y)
