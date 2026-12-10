extends Node3D

const ALIEN_SHIP_SCENE := preload("res://scenes/AlienShip.tscn")
const ORE_CARRIER_SCENE := preload("res://scenes/OreCarrier.tscn")
const AlienShip = preload("res://scripts/AlienShip.gd")
const SHIELD_SHADER := preload("res://assets/shaders/shield_bubble.gdshader")
const AIM_DISTANCE: float = 20.0

# Screen shake. Small numbers on purpose: the camera is the frame the whole
# scene is composed in — the turret's silhouette, the station plate across the
# bottom corners — and anything big enough to be *noticed* as a shake is big
# enough to break that composition. It should be felt and not seen.
const SHAKE_DECAY: float = 2.6
## Metres of camera travel at full strength.
const SHAKE_OFFSET: float = 0.16
## Degrees of roll at full strength.
const SHAKE_ROLL: float = 0.9
## Per-event strengths, 0–1. A leak shakes hardest: it is the only one of the
## three that costs the player something.
const SHAKE_KILL: float = 0.16
const SHAKE_CARRIER: float = 0.45
const SHAKE_LEAK: float = 0.6
## A NUKE is the biggest moment in a scene, and lands like it (still scaled by
## Config's feedback.shake, so 0 means none).
const SHAKE_NUKE: float = 1.0
## Ticket 21: room between ships. A new ship's entry point is re-drawn (up to
## SPAWN_TRIES times) while it is closer than this times the fleet's scale to a
## ship already flying: 3.2 m is the fleet's longest model side.
const SPAWN_GAP_PER_SCALE: float = 3.2
const SPAWN_TRIES: int = 6
## And the approach is fanned: each head-on ship aims at its own point within
## this much of the base, instead of all of them converging on one spot.
const FAN_X: float = 3.5
const FAN_Y: float = 1.0

## How far out the aliens are staged. Framing, not difficulty — the per-scene
## difficulty knobs (count, cadence, speed, flight modes) come from CampaignData.
@export var spawn_radius: float = 35.0

@onready var _camera: Camera3D = $Camera3D
@onready var _turret = $Turret
@onready var _reticle = $UI/Reticle
@onready var _hud = $UI/HUD
@onready var _scene_look = $SceneLook

var _reticle_screen_pos: Vector2
var _spawn_timer: float = 0.0
## The real (left) mouse button is down: fire for as long as it is. Desktop
## testing only; touches are `_fingers`.
var _pointer_held: bool = false
## Every finger on the play area (tickets 35-37), touch index -> position, in the
## order they went down. The newest one aims; any of them down fires. A finger
## that went down on a HUD button never gets here: the button takes it.
var _fingers: Dictionary = {}
## The mouse has been used, so the crosshair shows on its hover too.
var _mouse_seen: bool = false
## Current shake strength, 0–1, decaying to nothing.
var _shake: float = 0.0
## The camera's authored transform — where it goes back to between shakes.
var _camera_rest: Transform3D

# The wave, read from CampaignData for whichever scene GameState is on.
var _spawn_interval: float = 1.5
var _alien_speed: float = 8.0
var _mode_weights: Array = []
## Aliens still to spawn. The scene is cleared when this and `_alive` are both 0.
var _to_spawn: int = 0
## Aliens in the air: spawned, not yet shot down and not yet through.
var _alive: int = 0
## One entry per spawn, true where an ore carrier flies instead of a scout.
## Read back-to-front, because `_to_spawn` counts down.
var _spawn_plan: Array = []
## This scene's size, for the HUD's "enemies left" (ticket 29).
var _wave_total: int = 0
## The scene's waves (ticket 41): how many ships each sends, which one is
## flying, how many of it are still to spawn, and the break before the next.
var _wave_sizes: Array[int] = [1]
var _wave_index: int = 0
var _wave_to_spawn: int = 0
var _break_left: float = 0.0
## True while a NUKE is going off, so its kills don't count toward the combo.
var _nuking: bool = false
## The SHIELD's bubble over the base (ticket 25), shown while it is up.
var _shield_bubble: MeshInstance3D
var _base_fire_cooldown: float = 0.2

func _ready() -> void:
	_reticle_screen_pos = get_viewport().get_visible_rect().size / 2.0
	_camera_rest = _camera.transform
	# A leak is felt here as well as shown on the HUD's bar and edge pulse. The
	# HUD owns the two on-screen tells; the camera is this node's to move.
	GameState.damage_taken.connect(func(_amount: float) -> void: shake(SHAKE_LEAK))
	GameState.item_effect_changed.connect(_on_item_effect_changed)
	GameState.leak_blocked.connect(_on_leak_blocked)
	_hud.item_requested.connect(use_item)
	_hud.paused_changed.connect(_on_paused_changed)
	# Picking up the keyboard or a pad mid-battle (ticket 62) lets go of any
	# finger still recorded, so nothing is left firing.
	Controls.mode_changed.connect(_on_controls_mode)
	_base_fire_cooldown = _turret.fire_cooldown
	_build_shield_bubble()
	# Both ways a scene ends pause the tree behind a card, which would strand the
	# camera wherever the last shake left it.
	GameState.game_over.connect(func() -> void:
		_settle_camera()
		release_all())
	GameState.scene_cleared.connect(func(_i: int, _t: bool) -> void:
		_settle_camera()
		release_all())
	# The scene index is carried by GameState, so a reload after "continue" comes
	# up as the next scene. Phase 7 has SceneRouter load this scene; until then
	# starting it here is what sets the HUD, the wave and the timer going.
	_scene_look.apply(GameState.scene_index)
	_load_wave(GameState.scene_index)
	GameState.start_scene(GameState.scene_index)

func _load_wave(scene_index: int) -> void:
	# The battle as configured (tickets 40-42): the scene's table with the staff
	# settings and the visitor's difficulty applied, read once here so nothing
	# changes under a player mid-battle.
	var plan := CampaignData.battle_plan(scene_index, GameState.difficulty_scale())
	_spawn_interval = plan["interval"]
	_alien_speed = plan["speed"]
	_mode_weights = plan["mode_weights"]
	_to_spawn = plan["count"]
	_spawn_plan = CampaignData.spawn_plan_for(plan["count"], plan["ore_carriers"])
	_wave_total = _to_spawn
	_wave_sizes = plan["waves"]
	_wave_index = 0
	_wave_to_spawn = _wave_sizes[0]
	_break_left = 0.0
	_alive = 0
	_report_wave()
	# First alien flies in on the beat, not the instant the scene opens.
	_spawn_timer = _spawn_interval
	if _wave_sizes.size() > 1:
		GameState.wave_started.emit(1, _wave_sizes.size())

func _unhandled_input(event: InputEvent) -> void:
	# Aiming and firing are the same gesture on a touchscreen (ticket 35): you
	# put your finger where you want to shoot, and holding keeps firing. Each
	# finger is followed by its own index (ticket 37): the newest one aims, and
	# lifting it hands the aim back to a finger still down rather than jumping.
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			_fingers.erase(event.index)
			_fingers[event.index] = _on_canvas(event.position)
		else:
			# A lift, or the OS cancelling the touch: either way it is gone.
			_fingers.erase(event.index)
	elif event is InputEventScreenDrag:
		if _fingers.has(event.index):
			_fingers[event.index] = _on_canvas(event.position)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_F3 and OS.is_debug_build():
		# Debug builds: show or hide every ship's hit box (ticket 39).
		AlienShip.debug_hitboxes = not AlienShip.debug_hitboxes
		get_tree().call_group("aliens", "_refresh_hitbox_view")
	elif event.device == InputEvent.DEVICE_ID_EMULATION:
		# The mouse events Godot makes up from finger 0 (emulate_mouse_from_touch,
		# which the menus' Buttons need): the touch itself was handled above.
		return
	elif event is InputEventMouseMotion:
		_mouse_seen = true
		_reticle_screen_pos = _on_canvas(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse_seen = true
		_reticle_screen_pos = _on_canvas(event.position)
		_pointer_held = event.pressed
	if not _fingers.is_empty():
		_reticle_screen_pos = _fingers[_fingers.keys()[-1]]


## Keys or a stick (ticket 62) move the crosshair at `Controls.aim_speed()`
## canvas pixels a second; a stick part-way moves it part-speed. A finger down
## always wins, so a touch never fights a resting thumb.
func steer_aim(delta: float) -> void:
	if not _fingers.is_empty():
		return
	var push := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	if push != Vector2.ZERO:
		_reticle_screen_pos = _on_canvas(_reticle_screen_pos + push * Controls.aim_speed() * delta)


func _on_controls_mode(_mode: int) -> void:
	release_all()


## Where the crosshair is, in canvas pixels.
func aim_point() -> Vector2:
	return _reticle_screen_pos


## Inside the game's 1152x648 canvas: a touch on the letterbox bars aims at the
## nearest edge, never off into nothing.
func _on_canvas(at: Vector2) -> Vector2:
	return at.clamp(Vector2.ZERO, get_viewport().get_visible_rect().size)


## The finger aiming now (its touch index), or -1 when none is down.
func aim_finger() -> int:
	return -1 if _fingers.is_empty() else _fingers.keys()[-1]


## Whether the turret should be firing: any finger on the play area, the mouse
## button, or the `fire` action (Space, a pad's A or right trigger).
func is_firing() -> bool:
	return not _fingers.is_empty() or _pointer_held or Input.is_action_pressed("fire")


## Every finger and the mouse button let go: the pause, the end of a scene and
## the window losing focus, so nothing is ever left firing on its own.
func release_all() -> void:
	_fingers.clear()
	_pointer_held = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release_all()

func _process(delta: float) -> void:
	steer_aim(delta)
	_update_aim()
	_reticle.reticle_pos = _reticle_screen_pos
	# The crosshair only while something is aiming (ticket 36): a finger down,
	# the mouse in use at a desk, or keys or a pad (which have nothing else to
	# show where they point). Between touches the field is clear.
	_reticle.visible = not _fingers.is_empty() or _mouse_seen or Controls.uses_focus()
	_reticle.firing = is_firing()
	# Held rather than tapped: a wave is twenty-odd ships and asking an 8-year-old
	# to tap once per shot turns the game into a tapping contest. `try_fire()`
	# enforces the cooldown, so holding down is a rate limit, not a cheat.
	if is_firing():
		_turret.try_fire()
	_apply_shake(delta)
	# Once the scene is over the field stops filling up; the aliens already in
	# flight are frozen with the rest of the tree by the outcome card.
	if not GameState.scene_running or _to_spawn <= 0:
		return
	# Between waves: a breather, then the next one (ticket 41).
	if _break_left > 0.0:
		_break_left -= delta
		if _break_left <= 0.0:
			_start_next_wave()
		return
	if _wave_to_spawn <= 0:
		return
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_timer = _spawn_interval
		# Which spawn of the scene this is, read off the front of the plan while
		# `_to_spawn` counts down from the back.
		var slot := _spawn_plan.size() - _to_spawn
		_to_spawn -= 1
		_wave_to_spawn -= 1
		_spawn_alien(slot < _spawn_plan.size() and _spawn_plan[slot])


## The wave flying now (1-based) and how many the scene has.
func current_wave() -> int:
	return _wave_index + 1


func wave_count() -> int:
	return _wave_sizes.size()


func is_between_waves() -> bool:
	return _break_left > 0.0


func _start_next_wave() -> void:
	_break_left = 0.0
	_wave_index += 1
	_wave_to_spawn = _wave_sizes[_wave_index]
	_spawn_timer = _spawn_interval

## Knock the camera, 0–1. Repeated knocks add rather than restart, so three
## kills in a second build instead of each one cutting the last one short.
## Scaled by Config's feedback.shake (ticket 34): 0 is reduced motion, no shake.
func shake(amount: float) -> void:
	_shake = minf(1.0, _shake + amount * Config.get_float("feedback", "shake"))


func _apply_shake(delta: float) -> void:
	if _shake <= 0.0:
		return
	_shake = maxf(0.0, _shake - SHAKE_DECAY * delta)
	# Squared, so the knock is sharp at the front and the tail is short. A linear
	# decay reads as the camera being loose on its mount.
	var strength := _shake * _shake
	var offset := Vector3(
		randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0
	) * SHAKE_OFFSET * strength
	var transform := _camera_rest
	transform.origin += _camera_rest.basis * offset
	transform.basis = _camera_rest.basis * Basis(
		Vector3.BACK, deg_to_rad(randf_range(-1.0, 1.0) * SHAKE_ROLL * strength)
	)
	_camera.transform = transform
	if _shake <= 0.0:
		_settle_camera()


## Back to the authored framing exactly, rather than to whatever the last random
## offset happened to be — the aim ray is cast through this camera, so a camera
## left a few centimetres off would leave a permanent aiming bias behind it.
func _settle_camera() -> void:
	_shake = 0.0
	_camera.transform = _camera_rest


func _update_aim() -> void:
	var ray_origin := _camera.project_ray_origin(_reticle_screen_pos)
	var ray_dir := _camera.project_ray_normal(_reticle_screen_pos)
	var aim_point := ray_origin + ray_dir * AIM_DISTANCE
	_turret.aim_at(aim_point)
	# The assist measures from the player's eye along this ray (ticket 39).
	_turret.set_aim_ray(ray_origin, ray_dir)

func _pick_flight_mode() -> AlienShip.FlightMode:
	"""Roll a flight mode against the scene's weights.

	The weights are relative rather than normalised, so a scene's table can be
	retuned by nudging one number without rebalancing the others.
	"""
	var total := 0.0
	for weight in _mode_weights:
		total += maxf(0.0, weight)
	if total <= 0.0:
		return AlienShip.FlightMode.DIRECT
	var roll := randf() * total
	for i in _mode_weights.size():
		roll -= maxf(0.0, _mode_weights[i])
		if roll <= 0.0:
			return i as AlienShip.FlightMode
	return AlienShip.FlightMode.DIRECT

func _spawn_alien(ore_carrier: bool = false) -> void:
	var alien: Area3D = ORE_CARRIER_SCENE.instantiate() if ore_carrier else ALIEN_SHIP_SCENE.instantiate()
	# A carrier is a loaded freighter, not a fighter: it lumbers straight in
	# whatever the scene's flight-mode weights say, which is what gives the
	# player the time a three-hit target needs.
	var mode := AlienShip.FlightMode.DIRECT if ore_carrier else _pick_flight_mode()
	var speed := _alien_speed * (CampaignData.ORE_CARRIER["speed_scale"] if ore_carrier else 1.0)
	if ore_carrier:
		alien.scale = Vector3.ONE * CampaignData.ORE_CARRIER["size"]
		alien.score_value = CampaignData.ORE_CARRIER["score"]
		alien.hit_points = CampaignData.ORE_CARRIER["hit_points"]
	alien.flight_mode = mode
	# The rock this scene's set puts under the flight zone, to climb over.
	alien.flight_floor = _scene_look.flight_floor

	# Ticket 21: bigger ships need room. Draw the entry point again (up to a few
	# times) while it lands on top of a ship already in the air, and fan the
	# approach out so the ships don't all converge on one point at the base.
	var spawn := Vector3.ZERO
	var target := Vector3.ZERO
	for attempt in SPAWN_TRIES:
		var path := _flight_path(mode, alien)
		spawn = path[0]
		target = path[1]
		if _clear_of_others(spawn):
			break
	if mode != AlienShip.FlightMode.STRAFE:
		target += Vector3(randf_range(-FAN_X, FAN_X), randf_range(-FAN_Y, FAN_Y), 0.0)

	# Into the tree first: global_position on a node that isn't in the tree has
	# no parent transform to resolve against, so the assignment is dropped and
	# every spawn logs an error. It only looked like it worked because this node
	# sits at the origin untransformed, which made the lost global equal the
	# local it fell back to — moving Game or reparenting aliens would break it.
	add_child(alien)
	alien.global_position = spawn
	alien.velocity = (target - spawn).normalized() * speed
	# Bound to the ship, so each one can be resolved exactly once (ticket 32).
	alien.destroyed.connect(_on_alien_destroyed.bind(alien))
	alien.got_through.connect(_on_alien_got_through.bind(alien))
	_alive += 1


## Where a ship of `mode` enters and what it heads for: [spawn, target]. Also
## sets the mode's own wave numbers on `alien`.
func _flight_path(mode: AlienShip.FlightMode, alien: Area3D) -> Array[Vector3]:
	var spawn := Vector3.ZERO
	var target := Vector3.ZERO
	match mode:
		AlienShip.FlightMode.DIRECT:
			var angle_h := randf_range(-PI * 0.55, PI * 0.55)
			var angle_v := randf_range(-0.3, 0.15)
			spawn = Vector3(
				sin(angle_h) * spawn_radius,
				3.0 + sin(angle_v) * 8.0,
				-cos(absf(angle_h)) * spawn_radius
			)
			target = Vector3(0.0, 1.5, 7.0)

		AlienShip.FlightMode.STRAFE:
			var side := signf(randf() - 0.5)
			spawn = Vector3(
				side * spawn_radius * 0.9,
				randf_range(1.5, 5.0),
				randf_range(-28.0, -20.0)
			)
			# Across the view to the far side of the base, so a strafer that gets
			# through does it where the player can still see it go.
			target = Vector3(-side * 5.0, 1.5, 7.0)

		AlienShip.FlightMode.WEAVE:
			var angle_h := randf_range(-PI * 0.45, PI * 0.45)
			var angle_v := randf_range(-0.2, 0.1)
			spawn = Vector3(
				sin(angle_h) * spawn_radius,
				3.0 + sin(angle_v) * 8.0,
				-cos(absf(angle_h)) * spawn_radius
			)
			target = Vector3(0.0, 1.5, 7.0)
			alien._weave_amp = randf_range(3.5, 6.0)
			alien._weave_freq = randf_range(1.0, 2.0)

		AlienShip.FlightMode.SWOOP:
			var angle_h := randf_range(-PI * 0.45, PI * 0.45)
			var angle_v := randf_range(-0.2, 0.1)
			spawn = Vector3(
				sin(angle_h) * spawn_radius,
				4.0 + sin(angle_v) * 6.0,
				-cos(absf(angle_h)) * spawn_radius
			)
			target = Vector3(0.0, 2.5, 7.0)
			alien._swoop_amp = randf_range(2.5, 4.5)
			alien._swoop_freq = randf_range(0.8, 1.6)
	return [spawn, target]


## The gap a new ship must keep from every ship already flying: the fleet's
## longest model side, at the fleet's scale.
func spawn_gap() -> float:
	return SPAWN_GAP_PER_SCALE * Config.get_float("aliens", "scale")


func _clear_of_others(point: Vector3) -> bool:
	var gap := spawn_gap()
	for node in get_tree().get_nodes_in_group("aliens"):
		var other := node as Node3D
		if other != null and other.is_inside_tree() and other.global_position.distance_to(point) < gap:
			return false
	return true

# The score itself is GameState's business; the popup needs the kill position,
# which only this node ever sees — so the two are split here.
func _on_alien_destroyed(world_position: Vector3, points: int, alien: Node = null) -> void:
	if not _claim(alien):
		return
	GameState.add_score(points)
	_hud.pop_score(world_position, points)
	if not _nuking:
		GameState.register_kill()
		# The carrier is the biggest thing on the field and the hardest kill in
		# the campaign; it is worth more points and it should land heavier. Read
		# off the payout so the two stay tied to the same table entry.
		shake(SHAKE_CARRIER if points >= CampaignData.ORE_CARRIER["score"] else SHAKE_KILL)
	_resolve_alien()

func _on_alien_got_through(alien: Node = null) -> void:
	if not _claim(alien):
		return
	var at: Vector3 = (alien as Node3D).global_position if alien != null else _turret.global_position
	# Damage first: a leak that empties the bar ends the run, and a run that has
	# ended must not then be reported as a scene cleared.
	var lost := GameState.take_damage()
	if lost > 0.0:
		_hud.pop_loss(at, lost)
	_resolve_alien()


## Mark a ship as dealt with, once: true the first time, false ever after, so a
## ship can never be both shot down and through, or count twice (ticket 32).
func _claim(alien: Node) -> bool:
	if alien == null:
		return true
	if alien.has_meta("resolved"):
		return false
	alien.set_meta("resolved", true)
	return true


func _resolve_alien() -> void:
	_alive = maxi(0, _alive - 1)
	_report_wave()
	if _to_spawn <= 0 and _alive <= 0:
		GameState.complete_scene()
	elif _wave_to_spawn <= 0 and _alive <= 0 and _break_left <= 0.0 and _wave_index + 1 < _wave_sizes.size():
		# The wave is spent and cleared: a breather and the next one's banner.
		_break_left = Config.get_float("waves", "wave_break_seconds")
		GameState.wave_started.emit(_wave_index + 2, _wave_sizes.size())


## Aliens of this wave not yet shot down or through: still to come plus in the air.
func enemies_left() -> int:
	return _to_spawn + _alive


func _report_wave() -> void:
	_hud.show_enemies(enemies_left(), _wave_total)


# ---- Items (tickets 25-27) ------------------------------------------------------

## A tap on SHIELD or BOOST, or a completed hold on NUKE, from the HUD.
func use_item(kind: String) -> bool:
	if kind == "nuke":
		return nuke()
	if not GameState.use_item(kind):
		return false
	Audio.play("shield_up" if kind == "shield" else "boost_up")
	return true


## Every alien in the air goes up at once, scored as ordinary kills (but not
## toward the combo: it was one button, not a streak).
func nuke() -> bool:
	if not GameState.use_item("nuke"):
		return false
	Audio.play("nuke")
	_hud.flash_screen()
	_nuking = true
	for node in get_tree().get_nodes_in_group("aliens"):
		var alien := node as AlienShip
		if alien != null and not alien._destroyed:
			alien._explode()
	_nuking = false
	shake(SHAKE_NUKE)
	return true


func _on_item_effect_changed(kind: String, active: bool) -> void:
	if kind == "boost":
		var rate := Config.get_float("items", "boost_fire_rate") if active else 1.0
		_turret.fire_cooldown = _base_fire_cooldown / rate
	elif kind == "shield":
		_shield_bubble.visible = active


func _on_leak_blocked() -> void:
	_hud.pop_blocked()
	var flare := create_tween()
	_shield_bubble.scale = Vector3.ONE * 1.12
	flare.tween_property(_shield_bubble, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A soft blue dome over the base, its edge brighter than its middle.
func _build_shield_bubble() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 3.2
	sphere.height = 3.6
	sphere.is_hemisphere = true
	var material := ShaderMaterial.new()
	material.shader = SHIELD_SHADER
	sphere.material = material
	_shield_bubble = MeshInstance3D.new()
	_shield_bubble.name = "ShieldBubble"
	_shield_bubble.mesh = sphere
	_shield_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield_bubble.visible = false
	add_child(_shield_bubble)
	_shield_bubble.global_position = _turret.global_position + Vector3(0, 0.2, 0)


## The HUD paused or resumed the battle (ticket 30). The camera goes back to rest
## (a shake mid-pause would hang there), and any finger that was down is
## forgotten: lifting it while paused was never seen, so firing would stick.
func _on_paused_changed(_paused: bool) -> void:
	_settle_camera()
	release_all()
