# gdUnit4 test suite for the energy meter (tracker ticket 14).
#
# The quiz charges a resource and the battle drains it. A child can only see
# that they are the same thing if both screens draw it the same way and call it
# the same name, so the quiz and the HUD show one `EnergyMeter`, and every line
# that talks about the resource uses its word.
extends GdUnitTestSuite

const METER := "res://scenes/EnergyMeter.tscn"


func _meter() -> EnergyMeter:
	var meter: EnergyMeter = auto_free(load(METER).instantiate())
	add_child(meter)
	return meter


func _meters_in(scene_path: String) -> Array:
	var root: Node = auto_free(load(scene_path).instantiate())
	return root.find_children("*", "", true, false) \
		.filter(func(node: Node) -> bool: return node is EnergyMeter)


func test_the_quiz_and_the_battle_show_the_same_meter() -> void:
	for scene_path in ["res://scenes/Quiz.tscn", "res://scenes/HUD.tscn"]:
		var meters := _meters_in(scene_path)
		assert_int(meters.size()).override_failure_message(
			"%s should show exactly one EnergyMeter" % scene_path).is_equal(1)
		assert_str(meters[0].scene_file_path).is_equal(METER)
	# And neither draws a bar of its own beside it.
	for scene_path in ["res://scenes/Quiz.tscn", "res://scenes/HUD.tscn"]:
		var root: Node = auto_free(load(scene_path).instantiate())
		for bar in root.find_children("*", "ProgressBar", true, false):
			assert_bool(root.get_node("Energy" if scene_path.ends_with("Quiz.tscn") \
				else "TopBar/EnergyMeter").is_ancestor_of(bar)).override_failure_message(
				"%s has a second energy bar at %s" % [scene_path, root.get_path_to(bar)]
			).is_true()


func test_the_meter_names_and_draws_the_resource_one_way() -> void:
	var meter := _meter()
	assert_str(meter.get_node("Row/Words/Label").text).is_equal(EnergyMeter.LABEL)
	assert_str(EnergyMeter.LABEL).is_equal("พลังงาน")
	assert_object(meter.get_node("Row/Icon").texture).is_equal(EnergyMeter.ICON)
	assert_str(EnergyMeter.ICON.resource_path).ends_with("battery.svg")


func test_it_shows_the_percentage() -> void:
	var meter := _meter()
	meter.show_energy(70.0, 100.0, false)
	assert_str(meter.shown_text()).is_equal("70%")
	meter.show_energy(0.0, 100.0, false)
	assert_str(meter.shown_text()).is_equal("0%")
	meter.show_energy(100.0, 100.0, false)
	assert_str(meter.shown_text()).is_equal("100%")


func test_it_slides_to_a_new_value() -> void:
	var meter := _meter()
	meter.show_energy(100.0, 100.0, false)
	meter.show_energy(40.0, 100.0)
	assert_float(meter.fraction()).is_greater(0.4)
	await await_millis(450)
	assert_float(meter.fraction()).is_equal_approx(0.4, 0.001)
	assert_str(meter.shown_text()).is_equal("40%")


func test_it_goes_from_green_to_red() -> void:
	assert_object(EnergyMeter.color_for(1.0)).is_equal(EnergyMeter.FULL_COLOR)
	assert_object(EnergyMeter.color_for(0.0)).is_equal(EnergyMeter.LOW_COLOR)
	var meter := _meter()
	meter.show_energy(20.0, 100.0, false)
	var fill: StyleBoxFlat = meter.get_node("Row/Words/Bar").get_theme_stylebox("fill")
	assert_object(fill.bg_color).is_equal(EnergyMeter.color_for(0.2))


func test_two_meters_never_share_a_colour() -> void:
	var low := _meter()
	var full := _meter()
	low.show_energy(10.0, 100.0, false)
	full.show_energy(100.0, 100.0, false)
	var low_fill: StyleBoxFlat = low.get_node("Row/Words/Bar").get_theme_stylebox("fill")
	var full_fill: StyleBoxFlat = full.get_node("Row/Words/Bar").get_theme_stylebox("fill")
	assert_object(low_fill.bg_color).is_not_equal(full_fill.bg_color)


func test_it_takes_no_touch() -> void:
	var meter := _meter()
	var controls: Array = meter.find_children("*", "Control", true, false)
	controls.append(meter)
	for control in controls:
		assert_int(control.mouse_filter).override_failure_message(
			"%s takes a touch" % control.name).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_every_line_about_the_resource_uses_its_name() -> void:
	# The reward lines and the briefing's objectives talk about the same thing
	# the meter shows, in the same word.
	var quiz := load("res://scripts/Quiz.gd")
	assert_str(quiz.energy_text(1.0)).is_equal("พลังงาน 100%")
	assert_str(quiz.energy_text(GameState.PARTIAL_ENERGY)).is_equal("พลังงาน 70%")
	assert_str(quiz.bonus_text()).is_equal("+%d คะแนน" % GameState.QUIZ_BONUS)
	for scene in range(1, CampaignData.count() + 1):
		var mentions: Array = CampaignData.scene(scene)["objectives"] \
			.filter(func(line: String) -> bool: return line.contains(EnergyMeter.LABEL))
		assert_int(mentions.size()).override_failure_message(
			"scene %d's objectives never name the meter" % scene).is_greater_equal(1)


func test_the_hud_opens_on_the_energy_the_quiz_left() -> void:
	var saved := GameState.energy
	GameState.set_energy(GameState.PARTIAL_ENERGY)
	var hud: Control = auto_free(load("res://scenes/HUD.tscn").instantiate())
	add_child(hud)
	await get_tree().process_frame
	assert_str(hud.get_node("TopBar/EnergyMeter").shown_text()).is_equal("70%")
	GameState.energy = saved
