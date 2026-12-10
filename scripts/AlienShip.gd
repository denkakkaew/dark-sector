extends Area3D
class_name AlienShip

# Shot down: carries where it died so the HUD can float the points there.
signal destroyed(world_position: Vector3, points: int)
# Crossed the line the player is defending. Named for what it costs rather than
# where it happens: in scenes 1–3 "getting through" is reaching the station, the
# base site, or escaping with ore — only scene 4 is literally reaching Earth.
signal got_through

const HIT_EFFECT_SCENE := preload("res://scenes/HitEffect.tscn")
const RIM_SHADER := preload("res://assets/shaders/ship_rim.gdshader")
## How much higher each further armour hit rings than the one before.
const ARMOUR_PITCH_STEP: float = 0.1
const EARTH_Z: float = 9.0

## The hulls the fleet is drawn from, one picked per ship as it spawns.
##
## They are interchangeable by construction: blender/export_rebuild.py writes
## every one of them centred on its own bounds and facing +Z, so there is no
## per-hull transform here. They are *not* the same size any more — the gunship
## and the heavy cruiser are well over the saucer — so the collision box is
## measured off whichever hull a ship is wearing (see `_fit_collision_to`)
## instead of being one shape for all. Adding a fourth is an export plus a line
## in this array.
##
## The pick is plain random, with no "don't repeat the last one" of the kind
## CampaignData's fact pool needs. Two ships in a wave sharing a hull reads as a
## fleet flying in formation; two runs in a row teaching the same fact reads as
## a broken kiosk. Only one of those is worth code.
const HULLS: Array[PackedScene] = [
	preload("res://assets/object/alien/alien_ship.glb"),
	preload("res://assets/object/alien/alien_ship_2.glb"),
	preload("res://assets/object/alien/alien_ship_3.glb"),
]

enum FlightMode { DIRECT, STRAFE, WEAVE, SWOOP }

## A hull this ship always wears, instead of drawing one from `HULLS`. The ore
## carrier sets it: it is its own ship, not a scout in armour.
@export var hull_override: PackedScene

## Hit box per hull, measured once off the hull's own geometry and then shared.
static var _hull_boxes: Dictionary = {}

## Ticket 22: each hull's materials, made self-lit once per hull and shared by
## every ship wearing it (keyed by model file and surface), so a wave of twenty
## ships is still three or four materials, not sixty. Worn only while
## Config's display.alien_glow is above 0; at 0 (the default) every hull wears
## its own exported material, exactly as before the ticket.
static var _glow_materials: Dictionary = {}
## This ship's hull meshes and the glow material each surface would wear.
var _glow_surfaces: Array = []
## The venue rim (ticket 13), one material for the whole fleet, so a change of
## Config's display.alien_rim reaches every ship in flight at once.
static var _rim_material: ShaderMaterial
## The rim's colour on a dark sky; a scene whose sky is bright sets its own
## (CampaignData's `look.rim`, through SceneLook).
const RIM_LIGHT := Color(0.78, 0.93, 1.0)

@export var speed: float = 8.0
@export var score_value: int = 100
## Laser hits this ship survives before the last one destroys it. 1 for a scout;
## Mars' ore carrier is the armoured exception.
@export var hit_points: int = 1

# How fast the hull swings onto a new heading, as a rate per second. Low enough
# that the ship banks through a weave instead of snapping between angles, high
# enough that it never looks like it is drifting sideways.
const TURN_RESPONSE: float = 6.0

## Ground clearance. A ship flies the course its flight mode gives it, and where
## rock stands in the way (Mars' sandstone ledges and boulders) it climbs over
## and then sinks back onto that course. It looks ahead along the way it is
## actually moving, so it is already rising as it reaches the rock rather than
## popping up on contact.
##
## The floor comes from the scene's set (`SceneLook.flight_floor`, handed over by
## the spawner); null is open space and the ship flies its course untouched.
var flight_floor: FlightFloor
## How far above the rock the hull's underside stays.
const CLEARANCE: float = 0.6
## Seconds ahead along the ship's own ground track that it checks for rock.
const LOOK_AHEAD: Array[float] = [0.3, 0.6, 0.9, 1.2]
## How quickly it climbs toward the height it needs (per second), and how fast
## it sinks back once past (m/s). Climbing is the urgent one.
const CLIMB_RESPONSE: float = 5.0
const SINK_SPEED: float = 2.0
## Height above its course the ship is flying at right now, to clear the ground.
var _lift: float = 0.0

var velocity: Vector3 = Vector3.ZERO
# Smoothed heading the hull points along. Starts unset: the spawner assigns
# `velocity` after the ship is in the tree, so the first real direction only
# shows up on the first physics frame.
var _facing: Vector3 = Vector3.ZERO
var flight_mode: FlightMode = FlightMode.DIRECT
var _destroyed: bool = false
## It got through: past the line, never shot down.
var escaped: bool = false
var _hits_taken: int = 0
# The armour shell's authored strength, remembered so damage can fade it towards
# nothing from whatever the scene set it to.
var _armour_alpha: float = 0.0
var _armour_glow: float = 0.0
var _wobble_time: float = 0.0
var _wobble_amp_x: float = 0.0
var _wobble_amp_y: float = 0.0
var _weave_amp: float = 0.0
var _weave_freq: float = 0.0
var _swoop_amp: float = 0.0
var _swoop_freq: float = 0.0

func _ready() -> void:
	add_to_group("aliens")
	_wear_a_hull()
	_apply_rim()
	Config.changed.connect(_on_config_changed)
	area_entered.connect(_on_area_entered)
	_wobble_time = randf() * TAU
	_wobble_amp_x = randf_range(0.4, 1.2)
	_wobble_amp_y = randf_range(0.2, 0.7)
	var armour := get_node_or_null("Armour") as MeshInstance3D
	if armour != null:
		var material := armour.get_surface_override_material(0) as StandardMaterial3D
		if material != null:
			_armour_alpha = material.albedo_color.a
			_armour_glow = material.emission_energy_multiplier

func _wear_a_hull() -> void:
	"""Hang one of the fleet's hulls under `Model`.

	`Model` is an empty in the scene rather than a fixed mesh precisely so this
	can choose. Everything else — the steering, the armour damage, `_explode`
	hiding it — only ever talks to that parent node, so the rest of the script
	neither knows nor cares which ship it is wearing. The ore carrier inherits
	this along with everything else and varies too: what marks a carrier out at a
	glance is its size, its armour shell and its glow, not its silhouette.
	"""
	var hull_scene: PackedScene = hull_override if hull_override != null else HULLS[randi() % HULLS.size()]
	var hull := hull_scene.instantiate()
	$Model.add_child(hull)
	_fit_collision_to(hull_scene, hull)
	_apply_glow(hull_scene, hull)
	# Bigger on the root, never on Model: the hit box, the flight-floor
	# clearance, the armour shell and the explosion all follow the root's scale,
	# so they stay true to the ship that is drawn. (The carrier arrives already
	# scaled to its CampaignData size; this multiplies on.)
	scale *= size_factor(hull_scene)


## How much bigger than its model a ship wearing `hull_scene` flies: Config's
## aliens.scale, the same for every hull (1.0, the models' own size, by
## default). `hull_scene` is kept so a per-hull factor has somewhere to go.
static func size_factor(_hull_scene: PackedScene) -> float:
	return Config.get_float("aliens", "scale")


## Self-lit copies of the hull's own materials (ticket 22): the base colour back
## to full strength (the export dims it to 80 %) and the base-colour texture fed
## back in as emission, at Config's display.alien_glow. So every ship glows in
## its own colours, the same way on every type, and never sinks into a dark
## sky; no bloom, so no haze. Off (0) by default: see `_dress_glow()`.
func _apply_glow(hull_scene: PackedScene, hull: Node) -> void:
	for node in hull.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for surface in mesh.get_surface_override_material_count():
			var key := "%s:%s:%d" % [hull_scene.resource_path, mesh.name, surface]
			if not _glow_materials.has(key):
				var base := mesh.get_active_material(surface) as StandardMaterial3D
				if base == null:
					continue
				var glowing := base.duplicate() as StandardMaterial3D
				glowing.albedo_color = Color(1.0, 1.0, 1.0, base.albedo_color.a)
				glowing.emission_enabled = true
				glowing.emission = Color.WHITE
				glowing.emission_texture = base.albedo_texture
				glowing.emission_energy_multiplier = Config.get_float("display", "alien_glow")
				_glow_materials[key] = glowing
			_glow_surfaces.append([mesh, surface, _glow_materials[key]])
	_dress_glow()


## Glow on: the self-lit copies. Glow 0: the hull's own materials, untouched.
func _dress_glow() -> void:
	var on := Config.get_float("display", "alien_glow") > 0.0
	# The cache outlives the ships: the glow may have been changed on the staff
	# screen while no ship was flying to hear it, so bring it up to date first.
	if on:
		refresh_glow()
	for entry in _glow_surfaces:
		(entry[0] as MeshInstance3D).set_surface_override_material(entry[1], entry[2] if on else null)


## Every self-lit hull material, at the current Config glow.
static func refresh_glow() -> void:
	var energy := Config.get_float("display", "alien_glow")
	for material in _glow_materials.values():
		(material as StandardMaterial3D).emission_energy_multiplier = energy


## The shared glow materials, for tests.
static func glow_materials() -> Array:
	return _glow_materials.values()


## The shared rim material, at the current Config strength.
static func rim_material() -> ShaderMaterial:
	if _rim_material == null:
		_rim_material = ShaderMaterial.new()
		_rim_material.shader = RIM_SHADER
		_rim_material.set_shader_parameter("rim_color", RIM_LIGHT)
	_rim_material.set_shader_parameter("strength", Config.get_float("display", "alien_rim"))
	return _rim_material


## The rim colour for the scene being fought in.
static func set_rim_color(color: Color) -> void:
	rim_material().set_shader_parameter("rim_color", color)


func _apply_rim() -> void:
	"""Light the hull's silhouette so it reads under venue glare.

	Every mesh of the hull wears the rim as its overlay, so it outlines the whole
	ship, the ore carrier's hull included (its translucent armour shell is left
	alone: the shell is already a glow). At strength 0 the overlay comes off
	altogether rather than drawing nothing.
	"""
	var strength := Config.get_float("display", "alien_rim")
	var overlay: Material = rim_material() if strength > 0.0 else null
	for mesh in $Model.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_overlay = overlay


func _on_config_changed(section: String, key: String) -> void:
	if section == "display" and key == "alien_rim":
		_apply_rim()
	elif section == "aliens" and key == "hitbox_scale":
		_apply_hitbox_scale()
	elif section == "display" and key == "alien_glow":
		refresh_glow()
		_dress_glow()


func _fit_collision_to(hull_scene: PackedScene, hull: Node3D) -> void:
	"""Size the hit box to the hull the ship is wearing.

	The box is the hull's tight bounds, measured over its actual vertices — not
	`mesh.get_aabb()` pushed through the node's transform, which over-reports on
	a hull whose glTF node carries a rotation. A near miss counting as a hit is
	the friendly side to err on for this audience, so there is no margin taken
	off; the geometry is the minimum.
	"""
	if not _hull_boxes.has(hull_scene):
		var box := BoxShape3D.new()
		box.size = _hull_bounds(hull).size
		_hull_boxes[hull_scene] = box
	$CollisionShape3D.shape = _hull_boxes[hull_scene]
	_apply_hitbox_scale()


## Ticket 39: what a laser can hit is a little bigger than the ship, for small
## fingers — Config's aliens.hitbox_scale on the collision *node*. The shape
## itself stays the hull's exact bounds, so the ship's spacing (`core_radius`)
## and its clearance over rock, which read the shape, are unchanged.
func _apply_hitbox_scale() -> void:
	$CollisionShape3D.scale = Vector3.ONE * Config.get_float("aliens", "hitbox_scale")
	_refresh_hitbox_view()


## Debug builds only: draw every ship's real hit box (Config testing.show_hitboxes,
## or F3 in the battle). A release build never shows it, whatever the file says.
static var debug_hitboxes: bool = false


static func hitbox_view_allowed(configured: int, is_debug: bool) -> bool:
	if configured != 0 and not is_debug:
		push_warning("Config: testing.show_hitboxes only works in debug builds; ignored")
		return false
	return configured != 0


static func showing_hitboxes() -> bool:
	return OS.is_debug_build() and (debug_hitboxes or hitbox_view_allowed(Config.get_int("testing", "show_hitboxes"), true))


func _refresh_hitbox_view() -> void:
	var shape := $CollisionShape3D as CollisionShape3D
	var view := shape.get_node_or_null("HitboxView")
	if not showing_hitboxes():
		if view != null:
			view.queue_free()
		return
	if view != null:
		view.free()
	var half := (shape.shape as BoxShape3D).size * 0.5
	var lines := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.3, 1.0, 0.4)
	material.no_depth_test = true
	lines.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for a in 8:
		for b in 8:
			# The 12 edges: corners that differ in exactly one axis.
			if b > a and [1, 2, 4].has(a ^ b):
				for corner in [a, b]:
					lines.surface_add_vertex(Vector3(
						half.x if corner & 1 else -half.x,
						half.y if corner & 2 else -half.y,
						half.z if corner & 4 else -half.z))
	lines.surface_end()
	var mesh := MeshInstance3D.new()
	mesh.name = "HitboxView"
	mesh.mesh = lines
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shape.add_child(mesh)


func _hull_bounds(hull: Node3D) -> AABB:
	var bounds := AABB()
	var started := false
	var to_model: Transform3D = $Model.global_transform.affine_inverse()
	for mesh in hull.find_children("*", "MeshInstance3D", true, false):
		var instance := mesh as MeshInstance3D
		var xform: Transform3D = to_model * instance.global_transform
		for surface in instance.mesh.get_surface_count():
			var vertices: PackedVector3Array = instance.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				var point := xform * vertex
				if started:
					bounds = bounds.expand(point)
				else:
					bounds = AABB(point, Vector3.ZERO)
					started = true
	return bounds


func _physics_process(delta: float) -> void:
	if _destroyed:
		return
	var previous := global_position
	# Back down onto the course, so the flight mode moves the ship along it as
	# if no rock were there; the lift goes back on top afterwards.
	global_position.y -= _lift
	var on_course := global_position
	_wobble_time += delta
	var wobble := Vector3(
		sin(_wobble_time * 1.7) * _wobble_amp_x,
		sin(_wobble_time * 1.2 + 1.0) * _wobble_amp_y,
		0.0
	)
	match flight_mode:
		FlightMode.DIRECT:
			if velocity == Vector3.ZERO:
				global_position.z += speed * delta
			else:
				global_position += (velocity + wobble) * delta
		FlightMode.STRAFE:
			global_position += (velocity + wobble) * delta
		FlightMode.WEAVE:
			var lateral := Vector3(sin(_wobble_time * _weave_freq) * _weave_amp, 0.0, 0.0)
			global_position += (velocity + wobble + lateral) * delta
		FlightMode.SWOOP:
			var vertical := Vector3(0.0, sin(_wobble_time * _swoop_freq) * _swoop_amp, 0.0)
			global_position += (velocity + wobble + vertical) * delta
			global_position.y = maxf(global_position.y, 0.3)
	var aside := _keep_apart(delta) * delta
	global_position += aside
	global_position.y = maxf(global_position.y, 0.3)
	global_position.y += _clear_the_ground(global_position - on_course, delta)
	# Steered off the step *including* the lift, so a ship climbing over rock
	# noses up, and dips its nose coming down the far side — but not the
	# sidestep that keeps it off another ship, which it makes without turning.
	_steer(global_position - previous - aside, delta)
	if global_position.z >= EARTH_Z:
		# Done before the signal (ticket 32): from here a laser can no longer
		# shoot it down, so an escaped ship can't also count as a kill.
		_destroyed = true
		escaped = true
		got_through.emit()
		queue_free()

## Ticket 21: bigger ships must not fly through one another. Ships whose cores
## come within SEPARATION_MARGIN of touching slide apart, sideways and up or
## down only — never faster or slower along their course, so a wave's timing
## and every ship's arrival are unchanged. Smoothed, so it reads as two pilots
## giving way, not as a bounce.
const SEPARATION_MARGIN: float = 1.8
const SEPARATION_SPEED: float = 11.0
const SEPARATION_RESPONSE: float = 8.0
var _apart := Vector3.ZERO


## Half the hull's smaller footprint side, at this ship's scale: the part of a
## ship that must never be inside another.
func core_radius() -> float:
	var box := ($CollisionShape3D.shape as BoxShape3D).size
	return 0.5 * minf(box.x, box.z) * scale.x


func _keep_apart(delta: float) -> Vector3:
	var push := Vector3.ZERO
	var mine := core_radius()
	for node in get_tree().get_nodes_in_group("aliens"):
		var other := node as AlienShip
		if other == null or other == self or other._destroyed:
			continue
		var offset := global_position - other.global_position
		var reach := (mine + other.core_radius()) * SEPARATION_MARGIN
		var distance := offset.length()
		if distance < reach:
			# Two ships in the same spot have no "away"; give them one.
			var away := offset / distance if distance > 0.001 else Vector3.UP
			push += away * (1.0 - distance / reach)
	var heading := velocity.normalized() if velocity != Vector3.ZERO else Vector3.BACK
	push -= heading * push.dot(heading)
	_apart = _apart.lerp(push * SEPARATION_SPEED, minf(1.0, delta * SEPARATION_RESPONSE))
	return _apart


func _clear_the_ground(step: Vector3, delta: float) -> float:
	"""How far above its course the ship flies this frame; it is on course now.

	Climbs smoothly toward the highest rock found along the next second or so of
	its ground track (taken from the step it really moved, so a weave's swerve is
	looked along too), and never less than what the rock directly under it needs:
	the look-ahead makes the climb smooth, the floor under it makes it certain.
	"""
	if flight_floor == null:
		return 0.0
	var track := Vector3(step.x, 0.0, step.z) / maxf(delta, 0.0001)
	var under := _climb_needed(global_position)
	var wanted := under
	for seconds in LOOK_AHEAD:
		wanted = maxf(wanted, _climb_needed(global_position + track * seconds))
	if wanted > _lift:
		_lift = lerpf(_lift, wanted, minf(1.0, delta * CLIMB_RESPONSE))
	else:
		_lift = move_toward(_lift, wanted, SINK_SPEED * delta)
	_lift = maxf(_lift, under)
	return _lift


func _climb_needed(at: Vector3) -> float:
	"""How far the ship would have to rise at `at` to clear the rock there by
	`CLEARANCE` — over its whole footprint, not just its centre. 0 when clear."""
	var box := ($CollisionShape3D.shape as BoxShape3D).size * scale
	var reach := maxf(box.x, box.z) * 0.5
	var ground := flight_floor.height_at(at.x, at.z)
	for offset in [Vector2(reach, 0.0), Vector2(-reach, 0.0), Vector2(0.0, reach), Vector2(0.0, -reach)]:
		ground = maxf(ground, flight_floor.height_at(at.x + offset.x, at.z + offset.y))
	return maxf(0.0, ground + box.y * 0.5 + CLEARANCE - at.y)


func _steer(step: Vector3, delta: float) -> void:
	"""Point the hull along the way it actually moved this frame.

	Taken from the travelled step rather than `velocity`, so the wobble and the
	weave/swoop offsets steer the ship too — those are most of what a strafing
	alien's heading is made of, and without them it would slide sideways while
	staring straight ahead.
	"""
	if step.is_zero_approx():
		return
	var heading := step.normalized()
	if _facing.is_zero_approx():
		_facing = heading
	else:
		_facing = _facing.lerp(heading, minf(1.0, delta * TURN_RESPONSE)).normalized()
	# look_at aims the node's -Z at its target and the saucer is modelled facing
	# +Z, so it is given the point *behind* the ship to look at.
	var up := Vector3.UP
	if absf(_facing.dot(up)) > 0.99:
		up = Vector3.BACK
	look_at(global_position - _facing, up)

func _on_area_entered(area: Area3D) -> void:
	if _destroyed:
		return
	if area.is_in_group("lasers"):
		take_hit()


## Take one laser hit. Everything with a single hit point — every alien but the
## ore carrier — goes straight through this to `_explode()`.
func take_hit() -> void:
	if _destroyed:
		return
	_hits_taken += 1
	if _hits_taken >= hit_points:
		_explode()
		return
	_show_armour_damage()


func _show_armour_damage() -> void:
	"""A hit the ship walked away from, made obvious.

	Without this a carrier that takes three hits reads as three misses, and the
	player stops shooting at the one target on the screen that is worth 400. The
	shell fading step by step is the health bar — it says *keep going*, and it
	says how much further, without putting a gauge on a 3D object.

	The sound says the same thing: a metallic ring rather than an explosion, so
	the ear also hears a hit that did not finish the job.
	"""
	# Higher with every hit, so the ear hears the armour giving way (ticket 20):
	# the first hit rings at its own pitch, each one after a step above it.
	Audio.play("armour_hit", -3.0, 0.04, 1.0 + ARMOUR_PITCH_STEP * float(_hits_taken - 1))
	# Sparks, not an explosion: the hit landed, the ship flies on (ticket 23).
	var effect := HIT_EFFECT_SCENE.instantiate()
	effect.kind = HitEffect.Kind.SPARKS
	effect.size = scale.x
	get_parent().add_child(effect)
	effect.global_position = global_position

	var armour := get_node_or_null("Armour") as MeshInstance3D
	if armour == null:
		return
	var material := armour.get_surface_override_material(0) as StandardMaterial3D
	if material == null:
		return
	# The shell material is local to the scene (see OreCarrier.tscn), so this
	# fades this one carrier and not every carrier on the field.
	var remaining := float(hit_points - _hits_taken) / float(maxi(1, hit_points))
	material.albedo_color.a = _armour_alpha * remaining
	material.emission_energy_multiplier = _armour_glow * remaining

func _explode() -> void:
	_destroyed = true
	$Model.visible = false
	# An armoured ship goes up with the heavier sample, matched to the bigger
	# particle burst below. `hit_points` rather than `scale`, because armour is
	# what makes a carrier a carrier — a scout scaled up is still a scout.
	Audio.play("carrier_explode" if hit_points > 1 else "alien_explode", -1.0, 0.07)
	var effect := HIT_EFFECT_SCENE.instantiate()
	# A bigger ship goes up bigger. The carrier is the hardest kill on the field
	# and the payoff should look like it. Set before it enters the tree, where
	# it builds its layers at that size.
	effect.size = maxf(1.0, scale.x)
	get_parent().add_child(effect)
	effect.global_position = global_position
	# Emitted before freeing, while global_position is still readable.
	destroyed.emit(global_position, score_value)
	queue_free()
