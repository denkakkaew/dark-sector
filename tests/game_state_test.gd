# gdUnit4 test suite for the GameState autoload (Phase 4: score & energy math).
#
# Each test builds its own instance of the script rather than touching the
# `GameState` singleton, so the tests can't leak state into each other or into
# a running game.
extends GdUnitTestSuite

const GameStateScript := preload("res://autoload/GameState.gd")


func _make_state() -> Node:
	var state: Node = auto_free(GameStateScript.new())
	state.start_scene(1)
	return state


# Collects every `scene_cleared` as `[index, timed_out]`. Counting matters in
# these tests — "cleared once" and "not cleared at all" are the interesting
# cases — and an array of the actual payloads says that without a wait.
func _record_scene_cleared(state: Node) -> Array:
	var clears: Array = []
	state.scene_cleared.connect(
		func(index: int, timed_out: bool) -> void: clears.append([index, timed_out])
	)
	return clears


func test_score_accumulates_and_never_goes_negative() -> void:
	var state := _make_state()
	assert_int(state.score).is_equal(0)

	state.add_score(100)
	state.add_score(250)
	assert_int(state.score).is_equal(350)

	state.add_score(-1000)
	assert_int(state.score).is_equal(0)


func test_damage_drains_energy_and_bottoms_out_at_zero() -> void:
	var state := _make_state()
	assert_float(state.energy).is_equal(state.MAX_ENERGY)

	state.take_damage()
	assert_float(state.energy).is_equal(state.MAX_ENERGY - state.LEAK_DAMAGE)

	# Far more leaks than the bar can absorb: it clamps at 0, never negative.
	for i in 20:
		state.take_damage()
	assert_float(state.energy).is_equal(0.0)


func test_energy_reaching_zero_ends_the_run_once() -> void:
	var state := _make_state()
	var monitor := monitor_signals(state)

	var leaks_to_empty := int(ceil(state.MAX_ENERGY / state.LEAK_DAMAGE))
	for i in leaks_to_empty:
		state.take_damage()

	await assert_signal(monitor).is_emitted("game_over")
	assert_bool(state.scene_running).is_false()

	# Damage after the run has ended is ignored, so game_over can't fire twice.
	state.take_damage()
	assert_float(state.energy).is_equal(0.0)


func test_quiz_sets_starting_energy_as_a_fraction() -> void:
	var state := _make_state()

	state.set_energy(state.PARTIAL_ENERGY)
	assert_float(state.energy).is_equal_approx(state.MAX_ENERGY * state.PARTIAL_ENERGY, 0.001)
	assert_float(state.energy_fraction()).is_equal_approx(state.PARTIAL_ENERGY, 0.001)

	# Out-of-range fractions clamp rather than over/under-charging the bar.
	state.set_energy(2.5)
	assert_float(state.energy).is_equal(state.MAX_ENERGY)
	state.set_energy(-1.0)
	assert_float(state.energy).is_equal(0.0)


func test_reset_campaign_clears_score_energy_and_timer() -> void:
	var state := _make_state()
	state.add_score(700)
	state.take_damage()
	state.elapsed_time = 42.0

	state.reset_campaign()

	assert_int(state.score).is_equal(0)
	assert_float(state.energy).is_equal(state.MAX_ENERGY)
	assert_float(state.elapsed_time).is_equal(0.0)
	assert_int(state.scene_index).is_equal(1)


func test_scene_name_and_time_text_match_the_hud_format() -> void:
	var state := _make_state()
	assert_str(state.scene_name()).is_equal("ISS")

	state.start_scene(3)
	assert_str(state.scene_name()).is_equal("ดาวอังคาร")

	state.elapsed_time = 62.4
	assert_str(state.time_text()).is_equal("1:02")
	state.elapsed_time = 9.0
	assert_str(state.time_text()).is_equal("0:09")


func test_starting_a_scene_charges_its_countdown_from_the_campaign_table() -> void:
	var state := _make_state()
	assert_float(state.scene_time_left).is_equal(CampaignData.wave(1)["time_limit"])

	state.start_scene(4)
	assert_float(state.scene_time_left).is_equal(CampaignData.wave(4)["time_limit"])

	# The clock rounds up, so it only reads 0:00 when the time is actually gone.
	state.scene_time_left = 41.2
	assert_str(state.scene_time_text()).is_equal("0:42")
	state.scene_time_left = 0.0
	assert_str(state.scene_time_text()).is_equal("0:00")


func test_clearing_a_wave_ends_the_scene_once() -> void:
	var state := _make_state()
	var clears := _record_scene_cleared(state)

	state.complete_scene()
	assert_array(clears).is_equal([[1, false]])
	assert_bool(state.scene_running).is_false()

	# A second report — a straggler resolving after the wave — is ignored, so a
	# scene can't be cleared twice.
	state.complete_scene()
	assert_array(clears).is_equal([[1, false]])


func test_the_scene_clock_running_out_ends_the_scene_as_timed_out() -> void:
	var state := _make_state()
	var clears := _record_scene_cleared(state)

	state.scene_time_left = 0.5
	state.tick(0.6)

	assert_array(clears).is_equal([[1, true]])
	assert_float(state.scene_time_left).is_equal(0.0)
	assert_bool(state.scene_running).is_false()

	# Both clocks stop with the scene: neither ticks on once it is over.
	var elapsed: float = state.elapsed_time
	state.tick(1.0)
	assert_float(state.elapsed_time).is_equal(elapsed)


func test_a_leak_that_empties_the_bar_ends_the_run_not_the_scene() -> void:
	var state := _make_state()
	var monitor := monitor_signals(state)
	var clears := _record_scene_cleared(state)

	for i in int(ceil(state.MAX_ENERGY / state.LEAK_DAMAGE)):
		state.take_damage()

	# Game over wins the race: the spawner reports the wave resolved immediately
	# after the leak that emptied the bar, and that must not read as a clear.
	await assert_signal(monitor).is_emitted("game_over")
	state.complete_scene()
	assert_array(clears).is_empty()


func test_a_correct_quiz_answer_charges_the_bar_full_and_pays_a_bonus() -> void:
	var state := _make_state()
	state.set_energy(0.0)

	state.record_quiz_answer(true)

	assert_float(state.energy).is_equal(state.MAX_ENERGY)
	assert_int(state.score).is_equal(state.QUIZ_BONUS)
	assert_int(state.quiz_correct_count).is_equal(1)
	assert_int(state.quiz_total_count).is_equal(1)


func test_a_wrong_quiz_answer_is_a_handicap_not_a_punishment() -> void:
	var state := _make_state()
	state.add_score(1000)

	state.record_quiz_answer(false)

	# A partial bar is the whole cost: no score is taken away, and the run is
	# emphatically not over — the storyboard's "kids can't lose here" rule.
	assert_float(state.energy).is_equal_approx(state.MAX_ENERGY * state.PARTIAL_ENERGY, 0.001)
	assert_int(state.score).is_equal(1000)
	assert_bool(state.scene_running).is_true()
	assert_int(state.quiz_correct_count).is_equal(0)
	assert_int(state.quiz_total_count).is_equal(1)


func test_the_quiz_tally_counts_every_scene_across_the_campaign() -> void:
	var state := _make_state()

	state.record_quiz_answer(true)
	state.record_quiz_answer(false)
	state.record_quiz_answer(true)

	assert_int(state.quiz_correct_count).is_equal(2)
	assert_int(state.quiz_total_count).is_equal(3)
	# Only the two correct ones paid out.
	assert_int(state.score).is_equal(state.QUIZ_BONUS * 2)


func test_advancing_runs_out_at_the_end_of_the_campaign() -> void:
	var state := _make_state()

	for i in range(1, CampaignData.count()):
		assert_bool(state.advance_scene()).is_true()
		assert_int(state.scene_index).is_equal(i + 1)

	# On the last scene there is nowhere to advance to — that is the win.
	assert_bool(state.campaign_complete()).is_true()
	assert_bool(state.advance_scene()).is_false()
	assert_int(state.scene_index).is_equal(CampaignData.count())


func test_the_drawn_quiz_variant_is_what_both_screens_read() -> void:
	# The briefing shows the fact and the quiz asks about it, so they have to be
	# reading one pick — this is the pick.
	var state := _make_state()

	for scene_index in range(1, CampaignData.count() + 1):
		state.scene_index = scene_index
		var drawn: int = state.roll_quiz_variant()
		assert_int(state.quiz_variant).is_equal(drawn)
		assert_str(state.quiz_entry()["question"]).is_equal(
			CampaignData.quiz(scene_index, drawn)["question"]
		)


func test_a_scene_deals_all_its_facts_before_repeating_one() -> void:
	# Ticket 17: the kiosk case. The same child plays five runs in a row and every
	# scene teaches five different facts, even though each run resets.
	var state := _make_state()
	state.seed_quiz_draw(7)
	for scene_index in range(1, CampaignData.count() + 1):
		state.scene_index = scene_index
		var seen := {}
		for run in CampaignData.quiz_count(scene_index):
			state.reset_campaign()
			state.scene_index = scene_index
			seen[state.roll_quiz_variant()] = true
		assert_int(seen.size()).override_failure_message(
			"scene %d repeated a fact before dealing them all" % scene_index
		).is_equal(CampaignData.quiz_count(scene_index))


func test_a_fact_is_never_shown_twice_in_a_row() -> void:
	# Including across the join between one deck and the next.
	for seed_value in range(1, 41):
		var state := _make_state()
		state.seed_quiz_draw(seed_value)
		var previous := -1
		for draw in 30:
			var drawn: int = state.roll_quiz_variant()
			assert_int(drawn).is_not_equal(previous)
			previous = drawn


func test_each_scene_keeps_its_own_deck() -> void:
	var state := _make_state()
	state.seed_quiz_draw(3)
	state.scene_index = 1
	var first: int = state.roll_quiz_variant()
	state.scene_index = 2
	for draw in 7:
		state.roll_quiz_variant()
	# Scene 2's draws did not use up scene 1's deck.
	state.scene_index = 1
	var rest := {first: true}
	for draw in CampaignData.quiz_count(1) - 1:
		rest[state.roll_quiz_variant()] = true
	assert_int(rest.size()).is_equal(CampaignData.quiz_count(1))


func test_the_same_seed_replays_the_same_session() -> void:
	var sessions := []
	for attempt in 2:
		var state := _make_state()
		state.seed_quiz_draw(1234)
		sessions.append(_session(state, 3))
	assert_array(sessions[0]).is_equal(sessions[1])
	var other := _make_state()
	other.seed_quiz_draw(4321)
	assert_array(_session(other, 3)).is_not_equal(sessions[0])


func test_repeated_sessions_vary_and_every_draw_is_valid() -> void:
	# Ticket 17's acceptance: repeated test sessions show varied question
	# sequences while every selected question stays valid.
	var state := _make_state()
	state.seed_quiz_draw(20261210)
	var sequences := {}
	for session in 20:
		state.reset_campaign()
		var sequence := []
		for scene_index in range(1, CampaignData.count() + 1):
			state.scene_index = scene_index
			var drawn: int = state.roll_quiz_variant()
			assert_int(drawn).is_between(0, CampaignData.quiz_count(scene_index) - 1)
			_assert_valid_entry(state, scene_index, drawn)
			sequence.append(drawn)
		sequences[str(sequence)] = true
	assert_int(sequences.size()).override_failure_message(
		"20 sessions drew only %d different sequences" % sequences.size()
	).is_greater(10)


func test_the_answers_are_shuffled_but_the_right_one_stays_right() -> void:
	var state := _make_state()
	state.seed_quiz_draw(99)
	var right_slots := {}
	for draw in 60:
		state.scene_index = 1 + draw % CampaignData.count()
		var drawn: int = state.roll_quiz_variant()
		_assert_valid_entry(state, state.scene_index, drawn)
		right_slots[state.quiz_entry()["correct"]] = true
	# Over many draws the right answer turns up in every slot.
	assert_int(right_slots.size()).is_equal(3)


func test_an_undealt_entry_is_shown_as_authored() -> void:
	# A screen or test that sets the variant by hand gets the authored order
	# rather than another entry's shuffle.
	var state := _make_state()
	state.scene_index = 2
	state.quiz_variant = 3
	state.quiz_answer_order = PackedInt32Array([2, 0])
	assert_dict(state.quiz_entry()).is_equal(CampaignData.quiz(2, 3))
	state.quiz_answer_order = PackedInt32Array()
	assert_dict(state.quiz_entry()).is_equal(CampaignData.quiz(2, 3))


func test_the_dev_seed_is_for_debug_builds_only() -> void:
	assert_int(GameStateScript.dev_quiz_seed(0, true)).is_equal(0)
	assert_int(GameStateScript.dev_quiz_seed(42, true)).is_equal(42)
	assert_int(GameStateScript.dev_quiz_seed(42, false)).override_failure_message(
		"a release kiosk must draw at random whatever the config says").is_equal(0)


## Three runs through every scene: each draw's variant and answer order.
func _session(state: Node, runs: int) -> Array:
	var out := []
	for run in runs:
		state.reset_campaign()
		for scene_index in range(1, CampaignData.count() + 1):
			state.scene_index = scene_index
			out.append([state.roll_quiz_variant(), Array(state.quiz_answer_order)])
	return out


## The shown entry is the authored one with its answers reordered: same fact and
## question, the same three answers, and `correct` on the authored right answer.
func _assert_valid_entry(state: Node, scene_index: int, variant: int) -> void:
	var authored := CampaignData.quiz(scene_index, variant)
	var shown: Dictionary = state.quiz_entry()
	assert_str(shown["fact"]).is_equal(authored["fact"])
	assert_str(shown["question"]).is_equal(authored["question"])
	var sorted_shown: Array = shown["answers"].duplicate()
	var sorted_authored: Array = authored["answers"].duplicate()
	sorted_shown.sort()
	sorted_authored.sort()
	assert_array(sorted_shown).is_equal(sorted_authored)
	assert_str(shown["answers"][shown["correct"]]) \
		.is_equal(authored["answers"][authored["correct"]])


func test_resetting_a_campaign_starts_from_a_defined_variant() -> void:
	var state := _make_state()
	state.scene_index = 3
	state.roll_quiz_variant()

	state.reset_campaign()
	assert_int(state.quiz_variant).is_equal(0)
	assert_int(state.quiz_answer_order.size()).is_equal(0)


# ---- Items (tickets 25-27, 43) -----------------------------------------------------

func after_test() -> void:
	Config.reset_to_defaults()


func test_every_scene_starts_with_the_set_charges_and_nothing_carries_over() -> void:
	var state := _make_state()
	assert_int(state.items["shield"]).is_equal(Config.get_int("items", "shield_charges"))
	assert_int(state.items["boost"]).is_equal(Config.get_int("items", "boost_charges"))
	assert_int(state.items["nuke"]).is_equal(Config.get_int("items", "nuke_charges"))
	state.use_item("nuke")
	state.use_item("shield")
	state.start_scene(2)
	assert_int(state.items["nuke"]).is_equal(Config.get_int("items", "nuke_charges"))
	assert_int(state.items["shield"]).is_equal(Config.get_int("items", "shield_charges"))


func test_using_an_item_spends_a_charge_and_stops_at_none() -> void:
	var state := _make_state()
	var changes := [0]
	state.items_changed.connect(func() -> void: changes[0] += 1)
	assert_bool(state.use_item("nuke")).is_true()
	assert_int(state.items["nuke"]).is_equal(0)
	assert_bool(state.use_item("nuke")).is_false()
	assert_int(changes[0]).is_equal(1)


func test_one_shield_at_a_time_and_it_runs_for_its_seconds_of_game_time() -> void:
	var state := _make_state()
	assert_bool(state.use_item("shield")).is_true()
	assert_bool(state.is_shielded()).is_true()
	# A second tap while it is up does nothing and costs nothing.
	assert_bool(state.use_item("shield")).is_false()
	assert_int(state.items["shield"]).is_equal(Config.get_int("items", "shield_charges") - 1)
	state.tick(Config.get_float("items", "shield_seconds") - 0.5)
	assert_bool(state.is_shielded()).is_true()
	state.tick(1.0)
	assert_bool(state.is_shielded()).is_false()


func test_a_leak_under_the_shield_costs_no_energy() -> void:
	var state := _make_state()
	var blocked := [0]
	state.leak_blocked.connect(func() -> void: blocked[0] += 1)
	state.use_item("shield")
	assert_float(state.take_damage()).is_equal(0.0)
	assert_float(state.energy).is_equal(state.MAX_ENERGY)
	assert_int(blocked[0]).is_equal(1)
	state.tick(Config.get_float("items", "shield_seconds") + 0.1)
	assert_float(state.take_damage()).is_equal(state.LEAK_DAMAGE)
	assert_float(state.energy).is_equal(state.MAX_ENERGY - state.LEAK_DAMAGE)


func test_boost_runs_and_ends_with_a_signal() -> void:
	var state := _make_state()
	var events: Array = []
	state.item_effect_changed.connect(func(kind: String, active: bool) -> void: events.append([kind, active]))
	state.use_item("boost")
	state.tick(Config.get_float("items", "boost_seconds") + 0.1)
	assert_array(events).is_equal([["boost", true], ["boost", false]])


# ---- Combo (ticket 28) -------------------------------------------------------------

func test_kills_close_together_build_a_combo() -> void:
	var state := _make_state()
	for n in 4:
		state.register_kill()
		state.tick(0.5)
	assert_int(state.combo).is_equal(4)


func test_a_gap_longer_than_the_window_resets_the_combo() -> void:
	var state := _make_state()
	state.register_kill()
	state.register_kill()
	state.tick(Config.get_float("combo", "window_seconds") + 0.1)
	assert_int(state.combo).is_equal(0)
	state.register_kill()
	assert_int(state.combo).is_equal(1)


func test_a_leak_breaks_the_combo() -> void:
	var state := _make_state()
	state.register_kill()
	state.register_kill()
	state.take_damage()
	assert_int(state.combo).is_equal(0)


func test_a_milestone_pays_its_bonus_exactly_once() -> void:
	var state := _make_state()
	var milestones: Array = []
	state.combo_milestone.connect(func(combo: int, bonus: int) -> void: milestones.append([combo, bonus]))
	var every := Config.get_int("combo", "milestone_every")
	for n in every:
		state.register_kill()
	var bonus := Config.get_int("combo", "bonus_per_step") * every
	assert_array(milestones).is_equal([[every, bonus]])
	assert_int(state.score).is_equal(bonus)


func test_the_combo_is_capped() -> void:
	var state := _make_state()
	Config.set_value("combo", "bonus_per_step", 0)
	for n in state.COMBO_CAP + 20:
		state.register_kill()
	assert_int(state.combo).is_equal(state.COMBO_CAP)
