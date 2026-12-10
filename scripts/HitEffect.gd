extends Node3D
class_name HitEffect
## An alien blowing up, or an armour hit sparking (ticket 23).
##
## Built from layers of CPUParticles3D (the GL Compatibility renderer's
## particles), each one shot, all drawn with a few textures made once in code
## and shared by every effect:
##   flash     — one big additive glare that pops and is gone in ~0.12 s
##   fireball  — soft puffs, white-hot to orange to red, fading into smoke
##   sparks    — thin streaks flung out along their own flight, falling
##   debris    — dark chips of hull, tumbling out
##   ring      — a shockwave that widens and fades
## plus the existing light, brighter, for the frame or two of the flash.
##
## `kind` SPARKS is the ore carrier's armour taking a hit it survives: only the
## sparks and a small flash, so it reads as "that landed, keep going", never as
## a kill. `size` scales the whole thing (the spawner's ships fly ~1.4-2.4x).
##
## Budget: at most `MAX_PARTICLES` per effect. Kills are limited by the turret's
## five shots a second, so even scene 4 has two or three of these alive at once.
## The node frees itself once its longest layer is over, on its own timer.

enum Kind { EXPLOSION, SPARKS }

const MAX_PARTICLES := 64
const FLASH_SECONDS := 0.12
const LIGHT_ENERGY := 7.0
const SPARK_SHADER := preload("res://assets/shaders/spark_streak.gdshader")

var kind: Kind = Kind.EXPLOSION
var size: float = 1.0

## Shared materials, made on first use.
static var _materials: Dictionary = {}

@onready var _light: OmniLight3D = $OmniLight3D


func _ready() -> void:
	var longest := 0.0
	if kind == Kind.EXPLOSION:
		longest = maxf(longest, _add_flash(1.0))
		longest = maxf(longest, _add_fireball())
		longest = maxf(longest, _add_sparks(24, 1.0))
		longest = maxf(longest, _add_debris())
		longest = maxf(longest, _add_ring())
	else:
		longest = maxf(longest, _add_flash(0.45))
		longest = maxf(longest, _add_sparks(12, 0.55))
	_light.light_energy = LIGHT_ENERGY * (1.0 if kind == Kind.EXPLOSION else 0.4)
	_light.omni_range = 5.0 * size
	# Pause-aware (`process_always` false): a paused battle keeps its explosions
	# frozen mid-burst instead of quietly tidying them away (ticket 30).
	get_tree().create_timer(longest + 0.15, false).timeout.connect(queue_free)
	# Deferred: the caller places this node right after adding it, and particles
	# emit in world space from wherever the node is when they start.
	_start.call_deferred()


func _start() -> void:
	for child in get_children():
		if child is CPUParticles3D:
			(child as CPUParticles3D).restart()
	var fade := create_tween()
	fade.tween_property(_light, "light_energy", 0.0, FLASH_SECONDS * 1.5)


## All the particle layers, for tests.
func layers() -> Array:
	return get_children().filter(func(c): return c is CPUParticles3D)


# ---- Layers --------------------------------------------------------------

func _layer(name_: String, amount: int, lifetime: float, material: Material, quad: Vector2) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = name_
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = false
	var mesh := QuadMesh.new()
	mesh.size = quad * size
	mesh.material = material
	p.mesh = mesh
	add_child(p)
	return p


func _add_flash(strength: float) -> float:
	var p := _layer("Flash", 1, FLASH_SECONDS, _additive("glow"), Vector2.ONE * 3.2 * strength)
	p.gravity = Vector3.ZERO
	p.scale_amount_curve = _curve([Vector2(0, 0.55), Vector2(0.25, 1.0), Vector2(1, 1.15)])
	p.color_ramp = _ramp([[0.0, Color(1, 1, 0.9, 1)], [0.4, Color(1, 0.85, 0.5, 0.8)], [1.0, Color(1, 0.6, 0.2, 0)]])
	return p.lifetime


func _add_fireball() -> float:
	var p := _layer("Fireball", 16, 0.65, _soft("puff"), Vector2.ONE * 1.1)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.gravity = Vector3(0, 0.8, 0)
	p.initial_velocity_min = 2.5 * size
	p.initial_velocity_max = 5.5 * size
	p.damping_min = 5.0
	p.damping_max = 8.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	p.hue_variation_min = -0.03
	p.hue_variation_max = 0.03
	p.scale_amount_curve = _curve([Vector2(0, 0.35), Vector2(0.3, 1.0), Vector2(1, 1.4)])
	p.color_ramp = _ramp([
		[0.0, Color(1, 0.97, 0.8, 1)],
		[0.15, Color(1, 0.75, 0.25, 1)],
		[0.45, Color(0.95, 0.35, 0.1, 0.85)],
		[0.75, Color(0.3, 0.18, 0.16, 0.45)],
		[1.0, Color(0.15, 0.12, 0.12, 0)],
	])
	return p.lifetime


func _add_sparks(amount: int, strength: float) -> float:
	var p := _layer("Sparks", amount, 0.5, _streak(), Vector2(0.07, 0.75) * strength)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.gravity = Vector3(0, -9.0, 0)
	p.initial_velocity_min = 7.0 * size * strength
	p.initial_velocity_max = 15.0 * size * strength
	p.damping_min = 2.0
	p.damping_max = 4.0
	# The streak lies along its own flight, so it reads as a spark, not a dot.
	p.particle_flag_align_y = true
	p.scale_amount_curve = _curve([Vector2(0, 1.0), Vector2(1, 0.2)])
	p.color_ramp = _ramp([[0.0, Color(1, 1, 0.85, 1)], [0.5, Color(1, 0.75, 0.3, 1)], [1.0, Color(1, 0.4, 0.1, 0)]])
	return p.lifetime


func _add_debris() -> float:
	var p := _layer("Debris", 8, 0.8, _soft("chip"), Vector2.ONE * 0.28)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.gravity = Vector3(0, -8.0, 0)
	p.initial_velocity_min = 4.0 * size
	p.initial_velocity_max = 8.0 * size
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	p.color_ramp = _ramp([[0.0, Color(0.35, 0.25, 0.4, 1)], [0.8, Color(0.18, 0.14, 0.2, 1)], [1.0, Color(0.18, 0.14, 0.2, 0)]])
	return p.lifetime


func _add_ring() -> float:
	var p := _layer("Ring", 1, 0.32, _additive("ring"), Vector2.ONE * 4.2)
	p.gravity = Vector3.ZERO
	p.scale_amount_curve = _curve([Vector2(0, 0.15), Vector2(1, 1.0)])
	p.color_ramp = _ramp([[0.0, Color(1, 0.9, 0.7, 0.9)], [1.0, Color(1, 0.55, 0.25, 0)]])
	return p.lifetime


# ---- Shared looks ----------------------------------------------------------

static func _curve(points: Array) -> Curve:
	var curve := Curve.new()
	curve.max_value = 2.0
	for point in points:
		curve.add_point(point)
	return curve


static func _ramp(stops: Array) -> Gradient:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array(stops.map(func(s): return s[0]))
	gradient.colors = PackedColorArray(stops.map(func(s): return s[1]))
	return gradient


## A round texture, white in the middle: `glow` falls off softly, `puff` is a
## fuller cloud, `chip` a small hard-edged fleck, `ring` bright only at its edge.
static func _round(kind_: String) -> GradientTexture2D:
	var gradient := Gradient.new()
	match kind_:
		"glow":
			gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
			gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
		"puff":
			gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.75, 1.0])
			gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.2), Color(1, 1, 1, 0)])
		"chip":
			gradient.offsets = PackedFloat32Array([0.0, 0.7, 0.85])
			gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		"ring":
			gradient.offsets = PackedFloat32Array([0.0, 0.62, 0.8, 1.0])
			gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.05), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	return texture


static func _base(texture: Texture2D, blend: BaseMaterial3D.BlendMode, billboard: BaseMaterial3D.BillboardMode) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = blend
	material.billboard_mode = billboard
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = texture
	material.disable_fog = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func _additive(texture: String) -> StandardMaterial3D:
	var key := "add:" + texture
	if not _materials.has(key):
		_materials[key] = _base(_round(texture), BaseMaterial3D.BLEND_MODE_ADD, BaseMaterial3D.BILLBOARD_PARTICLES)
	return _materials[key]


static func _soft(texture: String) -> StandardMaterial3D:
	var key := "mix:" + texture
	if not _materials.has(key):
		_materials[key] = _base(_round(texture), BaseMaterial3D.BLEND_MODE_MIX, BaseMaterial3D.BILLBOARD_PARTICLES)
	return _materials[key]


## A thin streak along the spark's flight (align_y), turned to the camera round
## that line by `spark_streak.gdshader`.
static func _streak() -> ShaderMaterial:
	if not _materials.has("streak"):
		var material := ShaderMaterial.new()
		material.shader = SPARK_SHADER
		material.set_shader_parameter("streak", _round("glow"))
		_materials["streak"] = material
	return _materials["streak"]
