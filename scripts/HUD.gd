extends Control
## Gameplay HUD (tickets 25-34, after planning/4. Gameplay — the core screen):
##   top row    — the scene (top-left), the energy meter (top-centre), the score
##                and the pause button (top-right), the clock under the pause
##   right side — the combo and the enemies left in the wave
##   bottom-right — the SHIELD, BOOST and NUKE buttons
## plus the floating score numbers, the red loss warnings, the pause menu and
## the end-of-scene cards.
##
## It is driven by `GameState` signals and never reads the gameplay nodes. The
## exceptions are the calls that need the 3D world — `pop_score()`, `pop_loss()`,
## `show_enemies()`, `flash_screen()` — which `Game.gd` makes, being the only node
## that knows where a ship died or escaped. The other way, the HUD asks for an
## item (`item_requested`) and tells the battle it paused (`paused_changed`).
##
## The HUD runs while the tree is paused (its cards and the pause menu must
## answer), but its effects — the popups, the pulse, the meter, the combo, the
## item buttons — are pausable, so a pause freezes them with the battle.

## SHIELD, BOOST or NUKE was used: the battle does what it does.
signal item_requested(kind: String)
## The pause menu opened (true) or closed (false).
signal paused_changed(paused: bool)

const POPUP_RISE: float = 80.0
const POPUP_COLOR := Color(1.0, 0.87, 0.35)
## Losses are the danger colour, the same red as the edge pulse.
const LOSS_COLOR := Color(1.0, 0.3, 0.25)
const BLOCKED_COLOR := Color(0.45, 0.85, 1.0)
## Clock colours: normal, and the warning it turns at TIMER_WARNING_SECONDS.
const TIMER_COLOR := Color(0.8, 0.9, 1.0)
const TIMER_WARNING_COLOR := Color(1.0, 0.62, 0.28)
const TIMER_WARNING_SECONDS: float = 10.0
## Seconds the armed EXIT waits for its second tap (the briefing ✕'s rule).
const EXIT_CONFIRM_SECONDS: float = 3.0
const EXIT_TEXT := "กลับหน้าแรก"
const EXIT_ARMED_TEXT := "ยืนยัน · ออก"

## The three item buttons: kind, Thai name, colour, icon.
## Each item's key and pad action (ticket 62).
const ITEM_ACTIONS := {"shield": "item_shield", "boost": "item_boost", "nuke": "item_nuke"}

const ITEMS := [
	["shield", "โล่", Color(0.16, 0.5, 0.98), preload("res://assets/ui/icons/item_shield.svg")],
	["boost", "ยิงรัว", Color(0.2, 0.72, 0.28), preload("res://assets/ui/icons/item_boost.svg")],
	["nuke", "ระเบิดใหญ่", Color(0.86, 0.2, 0.24), preload("res://assets/ui/icons/item_nuke.svg")],
]

## Where EXIT goes once confirmed. A Callable so a test can confirm it without
## leaving the screen.
var exit_target: Callable = _exit_to_title

## The meter shared with the quiz (ticket 14). Its colours live in EnergyMeter.gd.
@onready var _energy_meter: EnergyMeter = $TopBar/EnergyMeter
@onready var _scene_number: Label = $TopBar/ScenePanel/Row/Disc/Number
@onready var _scene_mission: Label = $TopBar/ScenePanel/Row/Words/Mission
@onready var _scene_label: Label = $TopBar/ScenePanel/Row/Words/SceneLabel
@onready var _timer_label: Label = $TopBar/TimerPanel/Row/TimerLabel
@onready var _score_label: Label = $TopBar/ScorePanel/Row/Words/ScoreLabel
@onready var _pause_button: Button = $TopBar/PauseButton
@onready var _combo_panel: Control = $ComboPanel
@onready var _combo_value: Label = $ComboPanel/Value
@onready var _combo_milestone: Label = $ComboPanel/Milestone
@onready var _enemies_label: Label = $EnemiesPanel/Row/Words/Count
@onready var _items_box: HBoxContainer = $Items
@onready var _flash: ColorRect = $Flash
@onready var _wave_banner: Label = $WaveBanner
@onready var _pause_panel: Control = $PausePanel
@onready var _resume_button: Button = $PausePanel/Center/Card/Box/ResumeButton
@onready var _exit_button: Button = $PausePanel/Center/Card/Box/ExitButton
@onready var _exit_hint: Label = $PausePanel/Center/Card/Box/ExitHint
## The dark strip behind the top bar; its strength is a venue setting (ticket 13).
@onready var _backing: TextureRect = $Backing
@onready var _edge_pulse: Control = $EdgePulse
@onready var _popups: Control = $Popups
@onready var _game_over_panel: Control = $GameOverPanel
@onready var _final_score_label: Label = $GameOverPanel/Card/Layout/FinalScore
@onready var _retry_button: Button = $GameOverPanel/Card/Layout/RetryButton
@onready var _cleared_panel: Control = $SceneClearedPanel
@onready var _cleared_title: Label = $SceneClearedPanel/Card/Layout/Title
@onready var _cleared_summary: Label = $SceneClearedPanel/Card/Layout/Summary
@onready var _continue_button: Button = $SceneClearedPanel/Card/Layout/ContinueButton

var _item_buttons := {}
var _exit_armed_for: float = 0.0
var _milestone_tween: Tween
var _flash_tween: Tween
var _banner_tween: Tween


func _ready() -> void:
	# The cards and the pause menu have to answer while the tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Everything that animates the battle stops with it.
	for node in [_edge_pulse, _energy_meter, _popups, _combo_panel, _items_box, _flash, _wave_banner]:
		node.process_mode = Node.PROCESS_MODE_PAUSABLE
	_game_over_panel.hide()
	_cleared_panel.hide()
	_pause_panel.hide()
	_combo_panel.visible = false
	_combo_milestone.modulate.a = 0.0
	_build_items()

	GameState.score_changed.connect(_on_score_changed)
	GameState.energy_changed.connect(_on_energy_changed)
	GameState.damage_taken.connect(_on_damage_taken)
	GameState.game_over.connect(_on_game_over)
	GameState.scene_started.connect(_on_scene_started)
	GameState.scene_cleared.connect(_on_scene_cleared)
	GameState.items_changed.connect(_refresh_items)
	GameState.item_effect_changed.connect(func(_k: String, _a: bool) -> void: _refresh_items())
	GameState.combo_changed.connect(_on_combo_changed)
	GameState.combo_milestone.connect(_on_combo_milestone)
	GameState.wave_started.connect(show_wave)
	_retry_button.pressed.connect(_on_retry_pressed)
	_continue_button.pressed.connect(_on_continue_pressed)
	_pause_button.pressed.connect(press_pause)
	_resume_button.pressed.connect(press_resume)
	_exit_button.pressed.connect(press_exit)
	Config.changed.connect(_on_config_changed)
	_apply_backing()

	_on_score_changed(GameState.score)
	# Straight to the value the quiz left, without a slide: the bar should open
	# on the same percentage the quiz's meter ended on.
	_energy_meter.show_energy(GameState.energy, GameState.MAX_ENERGY, false)
	_on_scene_started(GameState.scene_index)
	_refresh_items()


## How strong the strip behind the top bar is, from Config's display.hud_backing.
func _apply_backing() -> void:
	var strength := Config.get_float("display", "hud_backing")
	_backing.modulate.a = strength
	_backing.visible = strength > 0.0


func _on_config_changed(section: String, key: String) -> void:
	if section == "display" and key == "hud_backing":
		_apply_backing()


func _process(delta: float) -> void:
	# The clock counts the scene down, not the campaign up — the campaign total
	# belongs to the end-of-run cards, where there is room to read it.
	_timer_label.text = GameState.scene_time_text()
	var warning := GameState.scene_time_left <= TIMER_WARNING_SECONDS
	_timer_label.add_theme_color_override(
		"font_color", TIMER_WARNING_COLOR if warning else TIMER_COLOR
	)
	# The active items' rings drain with their effects (game time: frozen when
	# paused, because GameState is).
	for kind in ["shield", "boost"]:
		var button: ItemButton = _item_buttons[kind]
		var left := GameState.item_fraction_left(kind)
		if not is_equal_approx(button.active_fraction, left):
			button.active_fraction = left
			button.refresh()
	if _exit_armed_for > 0.0:
		_exit_armed_for -= delta
		if _exit_armed_for <= 0.0:
			_disarm_exit()


func _unhandled_input(event: InputEvent) -> void:
	# Keys and a pad (ticket 62): `pause` (Esc, P, Start) pauses and resumes;
	# in the pause menu `ui_cancel` (Esc, B) resumes too.
	if event.is_action_pressed("pause") or (is_paused() and event.is_action_pressed("ui_cancel")):
		if is_paused():
			press_resume()
		else:
			press_pause()
		get_viewport().set_input_as_handled()
		return
	if not _items_live():
		return
	for kind in ITEM_ACTIONS:
		var action: String = ITEM_ACTIONS[kind]
		if event.is_action_pressed(action, false, true):
			_item_buttons[kind].hold_with_action(true)
			get_viewport().set_input_as_handled()
		elif event.is_action_released(action, true):
			_item_buttons[kind].hold_with_action(false)
			get_viewport().set_input_as_handled()


## Items only take keys while the battle is running and not paused or ended.
func _items_live() -> bool:
	return GameState.scene_running and not is_paused() \
		and not _game_over_panel.visible and not _cleared_panel.visible


# ---- Items (tickets 25-27, 44) ---------------------------------------------------

func _build_items() -> void:
	for spec in ITEMS:
		var button := ItemButton.new()
		button.name = spec[0].capitalize()
		button.kind = spec[0]
		button.title = spec[1]
		button.colour = spec[2]
		button.icon = spec[3]
		if spec[0] == "nuke":
			button.hold_seconds = Config.get_float("items", "nuke_hold_seconds")
		button.activated.connect(func(kind: String) -> void: item_requested.emit(kind))
		_items_box.add_child(button)
		_item_buttons[spec[0]] = button


## The buttons' badges and states, from GameState's charges and effects.
func _refresh_items() -> void:
	for kind in _item_buttons:
		var button: ItemButton = _item_buttons[kind]
		button.charges = GameState.items.get(kind, 0)
		button.active_fraction = GameState.item_fraction_left(kind)
		if kind == "nuke":
			button.hold_seconds = Config.get_float("items", "nuke_hold_seconds")
		button.refresh()


## An item button, for tests.
func item_button(kind: String) -> ItemButton:
	return _item_buttons[kind]


# ---- Counters (tickets 28-29) ----------------------------------------------------

## Enemies left in the wave, out of its size (Game.gd reports it).
func show_enemies(left: int, total: int) -> void:
	_enemies_label.text = "%d / %d" % [left, total]


func enemies_text() -> String:
	return _enemies_label.text


func _on_combo_changed(combo: int) -> void:
	# A single kill is not a combo; it shows from two in a row.
	_combo_panel.visible = combo >= 2
	_combo_value.text = "×%d" % combo
	if combo >= 2:
		_combo_value.pivot_offset = _combo_value.size * 0.5
		_combo_value.scale = Vector2.ONE * 1.25
		var pop := _combo_value.create_tween()
		pop.tween_property(_combo_value, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func combo_text() -> String:
	return _combo_value.text if _combo_panel.visible else ""


func _on_combo_milestone(combo: int, bonus: int) -> void:
	Audio.play("combo")
	_combo_milestone.text = "สุดยอด! +%d" % bonus
	if _milestone_tween != null and _milestone_tween.is_valid():
		_milestone_tween.kill()
	_combo_milestone.modulate.a = 1.0
	_combo_milestone.pivot_offset = _combo_milestone.size * 0.5
	_combo_milestone.scale = Vector2.ONE * 1.6
	_milestone_tween = _combo_milestone.create_tween()
	_milestone_tween.tween_property(_combo_milestone, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_milestone_tween.tween_interval(0.7)
	_milestone_tween.tween_property(_combo_milestone, "modulate:a", 0.0, 0.4)


# ---- Waves (ticket 41) -------------------------------------------------------------

## "คลื่นที่ n/N": pops in, holds through the breather, fades.
func show_wave(wave: int, total: int) -> void:
	_wave_banner.text = "คลื่นที่ %d/%d" % [wave, total]
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_wave_banner.visible = true
	_wave_banner.modulate.a = 1.0
	_wave_banner.pivot_offset = _wave_banner.size * 0.5
	_wave_banner.scale = Vector2.ONE * 1.4
	_banner_tween = _wave_banner.create_tween()
	_banner_tween.tween_property(_wave_banner, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_interval(maxf(0.4, Config.get_float("waves", "wave_break_seconds") - 0.8))
	_banner_tween.tween_property(_wave_banner, "modulate:a", 0.0, 0.5)
	_banner_tween.tween_callback(func() -> void: _wave_banner.visible = false)


func wave_banner_text() -> String:
	return _wave_banner.text if _wave_banner.visible else ""


# ---- Popups and flashes (tickets 33-34) -------------------------------------------

## The points for a kill, big and gold, rising off the spot it died.
func pop_score(world_position: Vector3, points: int) -> void:
	var big := points >= CampaignData.ORE_CARRIER["score"]
	_pop("+%d" % points, POPUP_COLOR, 30.0 * (1.3 if big else 1.0), world_position)


## Energy lost to an escaped ship (ticket 33): red, where it got through, held
## inside the screen even when the ship left from its edge.
func pop_loss(world_position: Vector3, amount: float) -> void:
	_pop("-%d %s" % [roundi(amount), EnergyMeter.LABEL], LOSS_COLOR, 30.0, world_position, true)


## A leak the SHIELD took: blue, over the base, and nothing lost.
func pop_blocked() -> void:
	_edge_pulse.pulse(BLOCKED_COLOR)
	_pop("บล็อก!", BLOCKED_COLOR, 30.0, Vector3.ZERO, true, size * Vector2(0.5, 0.72))


## The NUKE's white flash over everything.
func flash_screen() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash.visible = true
	_flash.color = Color(1, 1, 1, 0.85)
	_flash_tween = _flash.create_tween()
	_flash_tween.tween_property(_flash, "color:a", 0.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_callback(func() -> void: _flash.visible = false)


func _pop(text: String, colour: Color, base_size: float, world_position: Vector3, keep_on_screen: bool = false, at: Vector2 = Vector2(-1, -1)) -> void:
	var screen_pos := at
	if at.x < 0.0:
		var camera := get_viewport().get_camera_3d()
		if camera == null or (camera.is_position_behind(world_position) and not keep_on_screen):
			return
		screen_pos = camera.unproject_position(world_position) if not camera.is_position_behind(world_position) else size * Vector2(0.5, 0.8)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", roundi(base_size * Config.get_float("feedback", "popup_scale")))
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.0, 0.9))
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	_popups.add_child(label)
	# The label only knows its size once it is in the tree with its font applied.
	label.reset_size()
	var place := screen_pos - Vector2(label.size.x * 0.5, label.size.y)
	if keep_on_screen:
		var margin := Vector2(16, 96)
		place = place.clamp(margin, size - label.size - Vector2(16, 140))
	label.position = place
	var seconds := Config.get_float("feedback", "popup_seconds")
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - POPUP_RISE, seconds) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, seconds).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)


func _on_score_changed(score: int) -> void:
	_score_label.text = "%d" % score


func _on_energy_changed(energy: float, max_energy: float) -> void:
	# Slide rather than snap, so a drain reads as a drain and not a redraw.
	_energy_meter.show_energy(energy, max_energy)


func _on_damage_taken(_amount: float) -> void:
	# Loud on purpose. This is the only thing in the game that costs the player
	# anything, and it happens off at the edge of the screen where an alien
	# crossed the line — often while they are looking somewhere else entirely.
	# Only a real loss gets here: a leak the SHIELD took is `pop_blocked()`.
	Audio.play("leak", 1.0)
	_edge_pulse.pulse()
	_energy_meter.flash()


func _on_scene_started(index: int) -> void:
	_scene_number.text = str(index)
	_scene_mission.text = "ด่าน %d จาก %d" % [index, CampaignData.count()]
	_scene_label.text = GameState.scene_name()


# ---- Pause (tickets 30-31) ------------------------------------------------------

func is_paused() -> bool:
	return _pause_panel.visible


## The pause button: the battle freezes behind the menu.
func press_pause() -> void:
	if is_paused() or _game_over_panel.visible or _cleared_panel.visible or not GameState.scene_running:
		return
	_disarm_exit()
	# A key-held NUKE lets go too: its release would arrive while paused.
	for button in _item_buttons.values():
		button.hold_with_action(false)
	_pause_panel.show()
	Controls.offer_focus(_resume_button)
	get_tree().paused = true
	paused_changed.emit(true)


## RESUME: everything carries on from where it froze.
func press_resume() -> void:
	if not is_paused():
		return
	_disarm_exit()
	_pause_panel.hide()
	get_tree().paused = false
	paused_changed.emit(false)


## EXIT: the first tap arms it (and says the score will not be kept); a second
## within EXIT_CONFIRM_SECONDS leaves for the title, the run discarded.
func press_exit() -> void:
	if not is_paused():
		return
	if _exit_armed_for <= 0.0:
		_exit_armed_for = EXIT_CONFIRM_SECONDS
		_exit_button.text = EXIT_ARMED_TEXT
		_exit_button.theme_type_variation = &"GoldPill"
		_exit_button.self_modulate = Color(1.0, 0.55, 0.5)
		_exit_hint.visible = true
		return
	_disarm_exit()
	exit_target.call()


func is_exit_armed() -> bool:
	return _exit_armed_for > 0.0


func _disarm_exit() -> void:
	_exit_armed_for = 0.0
	_exit_button.text = EXIT_TEXT
	_exit_button.theme_type_variation = &"MenuPill"
	_exit_button.self_modulate = Color.WHITE
	_exit_hint.visible = false


## Leaving mid-run (ticket 31): nothing goes on the board, the run's state is
## wiped (the player's name is kept, as the briefing's ✕ does), and the router
## unpauses on the way to the title, freeing the battle and its effects.
func _exit_to_title() -> void:
	GameState.reset_campaign()
	SceneRouter.show_title()


func _on_game_over() -> void:
	# Storyboard screen 8 names the scene the run died on rather than numbering
	# it — "Mars" is what the player will tell the next person in the queue.
	_final_score_label.text = "ไปถึงด่าน %d · %s\nคะแนน %d   เวลา %s" % [
		GameState.scene_index, GameState.scene_name(),
		GameState.score, GameState.time_text(),
	]
	# Off the battle bed and back to the calm one: the shooting is over, and the
	# card is a screen to read rather than a moment of pressure.
	Audio.play_music("menu")
	Audio.play("game_over")
	_game_over_panel.show()
	Controls.offer_focus(_retry_button)
	# Freezes the battle behind the card; this node is PROCESS_MODE_ALWAYS.
	get_tree().paused = true


func _on_retry_pressed() -> void:
	# The lost run still goes on the board — the storyboard is explicit that it is
	# recorded and shown, and a kiosk board of nothing but wins would only ever
	# have the very best players on it.
	SceneRouter.finish_run(false)


func _on_scene_cleared(index: int, timed_out: bool) -> void:
	var last_scene := GameState.campaign_complete()
	Audio.play_music("menu")
	# Two different cues, because these are two different sizes of moment: one
	# mission down out of four, or the whole campaign held.
	Audio.play("victory" if last_scene else "scene_cleared")
	if last_scene:
		# Storyboard screen 7, and its win line verbatim. The card stays the place
		# the win is announced; CONTINUE hands off to the router, which records
		# the run and opens the board under it (screen 9).
		_cleared_title.text = "เย้!! เราปกป้องโลกไว้ได้แล้ว!"
		_continue_button.text = "ดูอันดับ  ▶"
	else:
		_cleared_title.text = "ผ่านด่าน %d แล้ว!" % index
		_continue_button.text = "ภารกิจต่อไป"
	# A scene that runs out of time still counts as held — the storyboard only
	# ever loses a run on energy — but say so, or the card looks like a bug.
	var lead := "หมดเวลา  " if timed_out else ""
	_cleared_summary.text = "%sคะแนน %d   เวลา %s   ตอบถูก %d/%d" % [
		lead, GameState.score, GameState.time_text(),
		GameState.quiz_correct_count, GameState.quiz_total_count,
	]
	_cleared_panel.show()
	Controls.offer_focus(_continue_button)
	get_tree().paused = true


func _on_continue_pressed() -> void:
	# The router decides what follows this scene, and unpauses on the way out.
	SceneRouter.finish_scene()
