extends Node3D

const LASER_SCENE := preload("res://scenes/Laser.tscn")

@export var fire_cooldown: float = 0.2
@export var laser_speed: float = 60.0
## Unused since ticket 39: the assist's angle is Config's aliens.aim_assist_degrees.
@export var aim_assist_angle: float = 35.0

## Ticket 24: the recoil. The gun barrel (`AimPivot/Gun`) kicks back along its
## own axis and eases home, inside one cooldown, so held fire reads as a beat.
## Only the barrel moves: `AimPivot` (the aim) and `Muzzle` (where the shot
## leaves, a sibling of Gun) never do, so the kick cannot change where a shot
## goes or what it hits.
const KICK_DISTANCE: float = 0.12
const KICK_OUT: float = 0.04
const KICK_BACK: float = 0.14
## The muzzle flash: a glare and a light at Muzzle, gone this quickly.
const FLASH_SECONDS: float = 0.05

@onready var _aim_pivot: Node3D = $AimPivot
@onready var _gun: Node3D = $AimPivot/Gun
@onready var _muzzle: Node3D = $AimPivot/Muzzle

var _fire_cooldown_remaining: float = 0.0
## Where the player is aiming, as seen from their eye (the camera): the ray
## through the finger. Set every frame by Game; the assist measures from it.
var _aim_origin: Vector3
var _aim_dir := Vector3.ZERO
var _gun_rest: Vector3
var _kick_tween: Tween
var _flash: Sprite3D
var _flash_light: OmniLight3D
var _flash_left: float = 0.0


func _ready() -> void:
	_gun_rest = _gun.position
	_build_flash()

func _process(delta: float) -> void:
	_fire_cooldown_remaining = maxf(_fire_cooldown_remaining - delta, 0.0)
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_flash.visible = false
			_flash_light.visible = false

func aim_at(world_pos: Vector3) -> void:
	var target := _clamp_to_horizon(world_pos)
	var to_aim := target - _aim_pivot.global_position
	if to_aim.length_squared() < 0.01:
		return
	if absf(to_aim.normalized().dot(Vector3.UP)) > 0.99:
		return
	_aim_pivot.look_at(target, Vector3.UP)

func _clamp_to_horizon(world_pos: Vector3) -> Vector3:
	# The gun is bolted to a platform: it swings freely but never depresses below
	# the horizontal. Anything under the trunnion is aimed at flat instead of
	# down into the pedestal. The camera looks down at the turret, so without
	# this the lower half of the screen — which is below the horizon — drags the
	# barrel into the ground, including with the reticle at rest in the centre.
	var target := world_pos
	target.y = maxf(target.y, _aim_pivot.global_position.y)
	return target

func try_fire() -> void:
	if _fire_cooldown_remaining > 0.0:
		return
	_fire_cooldown_remaining = fire_cooldown
	# Jittered, because at a 0.2 s cooldown this is five identical samples a
	# second and identical is what makes a repeated sound read as a glitch.
	Audio.play("laser", -4.0, 0.09)
	_apply_aim_assist()
	var laser: Area3D = LASER_SCENE.instantiate()
	get_parent().add_child(laser)
	laser.global_transform = _muzzle.global_transform
	laser.speed = laser_speed
	# The same frame as the sound and the shot, so all three land together.
	_kick()
	_show_flash()


## Where the barrel sits at rest, for tests.
func gun_rest() -> Vector3:
	return _gun_rest


## Whether the muzzle flash is showing, for tests.
func is_flashing() -> bool:
	return _flash.visible


func _kick() -> void:
	if _kick_tween != null and _kick_tween.is_valid():
		_kick_tween.kill()
	_kick_tween = create_tween()
	_kick_tween.tween_property(_gun, "position", _gun_rest + Vector3(0.0, 0.0, KICK_DISTANCE), KICK_OUT) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_kick_tween.tween_property(_gun, "position", _gun_rest, KICK_BACK) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _show_flash() -> void:
	# A little different each shot, so held fire flickers like a real muzzle.
	_flash.pixel_size = 0.0075 * randf_range(0.85, 1.2)
	_flash.rotation.z = randf() * TAU
	_flash.visible = true
	_flash_light.visible = true
	_flash_left = FLASH_SECONDS


func _build_flash() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 0.75, 0.6, 0.85), Color(1, 0.3, 0.25, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 128
	texture.height = 128
	_flash = Sprite3D.new()
	_flash.name = "Flash"
	_flash.texture = texture
	_flash.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_flash.shaded = false
	_flash.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_flash.modulate = Color(1, 1, 1, 0.95)
	_flash.visible = false
	_muzzle.add_child(_flash)
	_flash_light = OmniLight3D.new()
	_flash_light.name = "FlashLight"
	# The laser's red, so the deck lights up the colour of the shot.
	_flash_light.light_color = Color(1.0, 0.45, 0.35)
	_flash_light.light_energy = 3.0
	_flash_light.omni_range = 3.0
	_flash_light.visible = false
	_muzzle.add_child(_flash_light)

## The player's aim, as a ray from their eye through the finger.
func set_aim_ray(origin: Vector3, direction: Vector3) -> void:
	_aim_origin = origin
	_aim_dir = direction.normalized()


## A shot close to a ship goes to it (ticket 39). "Close" is measured the way the
## player sees it — the angle between the ray through their finger and the ray
## to the ship, from the camera — and kept small (Config aliens.aim_assist_degrees,
## 8 by default): a shot near a ship hits it, a shot clearly beside it flies
## where the finger was. Without a ray yet (a test), it measures from the muzzle.
func _apply_aim_assist() -> void:
	var muzzle: Node3D = $AimPivot/Muzzle
	var origin := _aim_origin if _aim_dir != Vector3.ZERO else muzzle.global_position
	var forward := _aim_dir if _aim_dir != Vector3.ZERO else -muzzle.global_basis.z
	var degrees := Config.get_float("aliens", "aim_assist_degrees")
	if degrees <= 0.0:
		return
	var cos_threshold := cos(deg_to_rad(degrees))
	var best: Node3D = null
	var best_cos: float = cos_threshold
	for node in get_tree().get_nodes_in_group("aliens"):
		var alien := node as Node3D
		if alien == null or alien.get("_destroyed"):
			continue
		var to_alien := (alien.global_position - origin).normalized()
		var dot := forward.dot(to_alien)
		if dot > best_cos:
			best_cos = dot
			best = alien
	if best:
		_aim_pivot.look_at(_clamp_to_horizon(best.global_position), Vector3.UP)
