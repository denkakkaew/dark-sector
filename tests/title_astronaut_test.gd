# gdUnit4 test suite for the title screen's waving astronaut.
#
# A 3D model rigged and animated by blender/export_astronaut.py, drawn through
# its own SubViewport (scenes/TitleAstronaut.tscn). Each of these failures is
# silent on screen:
# - an animation imported without looping waves once and then stands frozen
#   for the rest of the attract loop;
# - a lit material shades the painted texture twice and stops matching the 2D
#   astronaut on the sign-in screen;
# - a decoration that takes touches makes a button behind it stop answering;
# - a model a few pixels too big lies over the menu.
extends GdUnitTestSuite

const TITLE := "res://scenes/Title.tscn"
const MODEL := "res://assets/object/astronaut/astronaut.glb"
## Generous for one character, and far below the 1.8M faces of the source.
const MAX_TRIANGLES := 60000

var _title: Control


func before_test() -> void:
	_title = auto_free(load(TITLE).instantiate())
	add_child(_title)
	_title.size = Vector2(1152, 648)


func _astronaut() -> Control:
	return _title.get_node("Astronaut")


func test_the_astronaut_waves_on_a_loop() -> void:
	var player: AnimationPlayer = _astronaut().player
	assert_object(player).override_failure_message("the model has no AnimationPlayer").is_not_null()
	assert_bool(player.has_animation("wave")).is_true()
	var wave := player.get_animation("wave")
	assert_int(wave.loop_mode).override_failure_message(
		"the wave plays once and freezes").is_equal(Animation.LOOP_LINEAR)
	assert_float(wave.length).is_between(2.0, 8.0)
	assert_bool(player.is_playing()).is_true()
	assert_str(String(player.current_animation)).is_equal("wave")


func test_the_wave_moves_the_arm_and_returns_to_its_start() -> void:
	# A loop that does not end where it starts jumps once per cycle.
	var wave: Animation = _astronaut().player.get_animation("wave")
	var moving := 0
	for track in wave.get_track_count():
		if wave.track_get_type(track) != Animation.TYPE_ROTATION_3D or wave.track_get_key_count(track) < 2:
			continue
		var first: Quaternion = wave.track_get_key_value(track, 0)
		var last: Quaternion = wave.track_get_key_value(track, wave.track_get_key_count(track) - 1)
		assert_float(first.angle_to(last)).override_failure_message(
			"%s ends the loop away from where it starts" % wave.track_get_path(track)).is_less(0.01)
		var widest := 0.0
		for k in wave.track_get_key_count(track):
			widest = maxf(widest, first.angle_to(wave.track_get_key_value(track, k)))
		if widest > deg_to_rad(10.0):
			moving += 1
	assert_int(moving).override_failure_message("nothing in the wave moves by more than 10°").is_greater_equal(1)


func test_the_astronaut_is_drawn_unlit() -> void:
	for mesh: MeshInstance3D in _astronaut().find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as BaseMaterial3D
			assert_int(material.shading_mode).is_equal(BaseMaterial3D.SHADING_MODE_UNSHADED)


func test_the_model_stays_within_its_triangle_budget() -> void:
	var triangles := 0
	for mesh: MeshInstance3D in _astronaut().find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			triangles += indices.size() / 3 if indices.size() else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	assert_int(triangles).is_greater(0)
	assert_int(triangles).is_less_equal(MAX_TRIANGLES)


func test_the_astronaut_never_takes_a_touch() -> void:
	var controls: Array[Node] = [_astronaut()]
	controls.append_array(_astronaut().find_children("*", "Control", true, false))
	for control: Control in controls:
		assert_int(control.mouse_filter).override_failure_message(
			"%s catches touches meant for the menu" % control.name).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_the_astronaut_covers_no_button_or_text() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var area := _astronaut().get_global_rect()
	assert_bool(Rect2(Vector2.ZERO, Vector2(1152, 648)).encloses(area)).is_true()
	for path in ["Layout/Column/Lockup/Logo", "Layout/Column/Lockup/Ribbon",
			"Layout/Column/Menu/StartButton", "Layout/Column/Menu/SignInButton",
			"Layout/Column/Menu/SettingsButton", "Tiles/LearnButton", "Tiles/RankButton",
			"Attract/Caption", "Attract/Caption/Destination", "Version"]:
		var other: Control = _title.get_node(path)
		var other_area := _drawn_rect(other)
		assert_bool(area.intersects(other_area)).override_failure_message(
			"the astronaut lies over %s" % path).is_false()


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


func test_the_viewport_renders_in_screen_pixels() -> void:
	# Sized in the panel's pixels, not the 1152×648 canvas's: a canvas-sized
	# render would be stretched ~1.7× on a 1080p kiosk and look soft.
	await get_tree().process_frame
	var viewport: SubViewport = _astronaut().get_node("Viewport")
	assert_bool(viewport.transparent_bg).is_true()
	var scale := _astronaut().get_viewport().get_final_transform().get_scale()
	var expected := Vector2i((_astronaut().size * scale).ceil()).max(Vector2i.ONE)
	assert_vector(Vector2(viewport.size)).is_equal(Vector2(expected))


func test_the_astronaut_floats_rather_than_stands() -> void:
	# Leaning, and never at the same angle and height from one moment to the next.
	var pivot: Node3D = _astronaut().pivot
	await get_tree().process_frame
	assert_float(absf(pivot.rotation_degrees.z)).override_failure_message(
		"he stands upright instead of floating at a lean").is_greater(3.0)
	var before := pivot.transform
	for i in 20:
		await get_tree().process_frame
	_astronaut()._float(1.5)
	assert_bool(pivot.transform.is_equal_approx(before)).override_failure_message(
		"he does not drift").is_false()
