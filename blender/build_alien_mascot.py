"""Build the green alien mascot from primitives: no 3D generator, no API key.

The reference is planning/characters/Green_alien_waving_*.png: a lime-green, one-eyed bean
with two ball-tipped antennae, a big open smile, darker spots, stubby legs, and one hand
raised in a wave. This script models that design from code so the model can be rebuilt and
tweaked by editing numbers here, not by hand in the viewport.

How it is made
  * The skin (body, antennae, arms, hands, fingers, legs, feet) is a set of *sphere sweeps*:
    balls placed densely along a line with a varying radius. They overlap freely, then one
    voxel remesh fuses them into a single seamless surface and a smooth pass rounds the
    joins, which is what gives the soft, toy-like cartoon look.
  * The mouth is cut into that skin with a boolean; the cut faces take the mouth colour.
  * The eye is one UV sphere whose poles point along the gaze, so the iris and pupil are
    just rings of faces given another material: perfectly round, no decals to float.
  * Its dark rim, the brow line and the spots are fitted to the finished skin by ray casts.

Coordinates: Blender Z up, the alien faces -Y (Front view, Numpad 1), feet on z = 0,
about 1.9 m tall like the title astronaut.

Run it headless (about a minute; too long for a live MCP call, which times out at 180 s):
  blender --background --factory-startup --python blender/build_alien_mascot.py
          -- --out planning/characters/alien.blend [--render preview.png]
--out saves a .blend holding only the AlienMascot scene; --render renders the front view.
"""

import math
import random
import sys
import time

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

SCENE = "AlienMascot"
PREFIX = "Alien_"

# Voxel size of the skin remesh. Fingers and antenna stalks are only a few voxels across,
# so raising this rounds them away first.
VOXEL = 0.007
SMOOTH_FACTOR = 0.5
SMOOTH_REPEAT = 8
FACET = 0.012            # largest facet of a building ball, in metres
MAX_SEGMENTS = 192
SWEEP_STEP = 0.1         # ball spacing along a sweep, as a fraction of its radius; wider ripples
# The fused skin is decimated to about this many faces before the mouth is cut: the cut is
# then quick, and the game needs far fewer than the remesh makes anyway.
SKIN_FACES = 50000

# Flat colours (sRGB hex) picked from the reference.
COLOURS = {
    "skin": ("8CCF3C", 0.45),
    "spot": ("5C9F24", 0.5),
    "brow": ("4E8E22", 0.5),
    "outline": ("1F3646", 0.4),
    "sclera": ("F6F9FB", 0.25),
    "iris": ("3A8CC6", 0.2),
    "iris_rim": ("1D5A8E", 0.2),
    "pupil": ("0C1824", 0.15),
    "shine": ("FFFFFF", 0.1),
    "mouth": ("6A1424", 0.6),
    "tongue": ("EE7686", 0.45),
}

# ---------------------------------------------------------------- shape (metres)

# Torso: a bean, wider at the belly than the head. (point, radius) along the spine;
# squashed front to back.
TORSO = [((0, -0.03, 0.71), 0.52), ((0, -0.015, 1.00), 0.455), ((0, 0.0, 1.31), 0.39)]
TORSO_DEPTH = 0.84

# Antennae: stalks from the head to ball tips, the right one leaning further out.
ANTENNAE = [
    [((-0.20, 0.0, 1.55), 0.026), ((-0.25, 0.0, 1.72), 0.022), ((-0.29, 0.0, 1.84), 0.022)],
    [((0.21, 0.0, 1.55), 0.026), ((0.31, 0.0, 1.71), 0.022), ((0.41, 0.0, 1.81), 0.022)],
]
ANTENNA_BALL = 0.068

# Legs and feet. Feet are flattened ovals turned out a little.
LEG = [((0.25, 0.0, 0.40), 0.165), ((0.27, -0.02, 0.12), 0.135)]
FOOT_CENTRE = (0.29, -0.07, 0.085)
FOOT_RADII = (0.18, 0.21, 0.085)
FOOT_TURN = 20.0

# Raised, waving arm: the character's right, so -X (screen left in Front view).
WAVE_ARM = [((-0.40, 0.0, 0.95), 0.135), ((-0.60, -0.02, 1.04), 0.105), ((-0.70, -0.04, 1.17), 0.078)]
# Lowered arm (+X), hand hanging by the hip with the fingers pointing down.
REST_ARM = [((0.40, 0.0, 0.85), 0.135), ((0.55, -0.02, 0.70), 0.11), ((0.63, -0.03, 0.56), 0.08)]

# Hands are cartoon mittens: a flat palm that widens out of the wrist (no ball on a stick,
# which left a lump and a crease), three short, fat fingers close together, and a thumb
# set out to one side. Each hand gives its wrist, the direction the fingers point
# ("along"), the direction they spread ("across"), the way the palm faces, how far the
# fingers curl toward it, how far they fan, and which side the thumb is on.
WAVE_HAND = {"wrist": (-0.70, -0.04, 1.17), "along": (-0.22, -0.04, 1.0), "across": (1.0, 0.0, 0.0),
             "palm": (0.0, -1.0, 0.0), "curl": 6.0, "spread": 20.0, "thumb": -1.0,
             "fingers": [(-0.07, 0.13), (0.0, 0.15), (0.07, 0.135)]}
# The hanging hand's palm faces the leg, so its thumb points forward rather than into the hip.
REST_HAND = {"wrist": (0.63, -0.03, 0.56), "along": (0.12, -0.06, -1.0), "across": (0.45, -1.0, 0.0),
             "palm": (-1.0, 0.0, 0.0), "curl": 28.0, "spread": 10.0, "thumb": 1.0,
             "thumb_pose": (0.07, 0.08, 22.0, 0.08),     # relaxed: lies along the fingers
             "fingers": [(-0.066, 0.10), (0.0, 0.115), (0.066, 0.105)]}
# The palm's cross-section along the hand: (distance from the wrist, (across, thick, along) radii).
PALM = [(0.0, (0.074, 0.064, 0.064)), (0.06, (0.098, 0.056, 0.07)), (0.11, (0.10, 0.052, 0.06))]
# Each hand's "fingers": (offset across the knuckles, length). Radius tapers base to tip.
FINGER_RADII = (0.043, 0.037)
FINGER_ROOT = 0.03        # fingers start this far back inside the palm
# Thumb: distance along the palm, offset to the side, angle out from the fingers, length.
THUMB = (0.05, 0.085, 58.0, 0.085)

# The eye: where the gaze ray meets the skin, how big, how far it bulges out.
EYE_HEIGHT = 1.27
EYE_RADIUS = 0.225
EYE_DEPTH = 0.20
EYE_SINK = 0.13          # ellipsoid centre behind the skin; front bulges EYE_DEPTH - EYE_SINK
IRIS = 0.125
IRIS_RIM = 0.108         # the darker outer band of the iris starts here
PUPIL = 0.062
SHINES = [((-0.05, 0.05), 0.042), ((0.055, -0.045), 0.018)]   # (u, v) offset, radius
EYE_OUTLINE = 0.013

# Brow crease above the eye: an arc around the eye's centre.
BROW_RADIUS = 0.30
BROW_SPAN = (60.0, 120.0)   # degrees, 90 = straight up
BROW_THICKNESS = 0.009

# Mouth: a D-shaped smile cut into the skin. The top edge rises toward the corners.
MOUTH_CENTRE_Z = 0.995
MOUTH_RADII = (0.24, 0.16, 0.20)
MOUTH_SMILE = 0.10       # how far the corners of the top edge rise
MOUTH_INSET = 0.02       # cutter centre behind the skin surface
TONGUE = ((0.0, 0.075, 0.855), (0.12, 0.08, 0.06))   # offset from the mouth's skin point

# Spots on the front, from the reference: (x, z, radius). More are scattered on the back.
SPOTS = [
    (-0.27, 1.51, 0.036), (-0.20, 1.43, 0.022), (0.34, 1.43, 0.042), (0.37, 1.30, 0.027),
    (-0.44, 0.56, 0.066), (-0.38, 0.45, 0.026), (0.29, 0.57, 0.060), (0.36, 0.47, 0.030),
    (-0.43, 0.84, 0.028), (0.42, 0.78, 0.025), (0.12, 0.34, 0.030), (-0.10, 1.58, 0.020),
]
BACK_SPOTS = 14
SPOT_THICKNESS = 0.012
SEED = 7


# ---------------------------------------------------------------- helpers

def srgb_to_linear(hexstr):
    out = []
    for i in (0, 2, 4):
        c = int(hexstr[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return out


def make_material(key):
    hexstr, roughness = COLOURS[key]
    name = PREFIX + key
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    try:
        mat.use_nodes = True
    except (AttributeError, TypeError):
        pass
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    rgb = srgb_to_linear(hexstr)
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = 0.0
    mat.diffuse_color = (*rgb, 1.0)
    return mat


class Parts:
    """Plain vertex and face lists for many overlapping balls.

    bmesh.ops.create_uvsphere slows down sharply as one bmesh grows, and a few hundred
    fine balls never finished. Copying a precomputed unit sphere keeps it linear.
    """

    def __init__(self):
        self.verts = []
        self.faces = []
        self.count = 0

    def add(self, points, faces):
        self.verts.append(points)
        self.faces.extend(tuple(i + self.count for i in f) for f in faces)
        self.count += len(points)


_UNIT_SPHERES = {}


def unit_sphere(segments):
    """Vertices (numpy, n x 3) and faces of a UV sphere of radius 1, poles on Z."""
    if segments not in _UNIT_SPHERES:
        rings = segments // 2
        pts = [(0.0, 0.0, 1.0)]
        for i in range(1, rings):
            theta = math.pi * i / rings
            for j in range(segments):
                phi = math.tau * j / segments
                pts.append((math.sin(theta) * math.cos(phi), math.sin(theta) * math.sin(phi), math.cos(theta)))
        pts.append((0.0, 0.0, -1.0))
        south = len(pts) - 1

        def ring(i, j):
            return 1 + (i - 1) * segments + j % segments

        faces = [(0, ring(1, j), ring(1, j + 1)) for j in range(segments)]
        for i in range(1, rings - 1):
            faces += [(ring(i, j), ring(i + 1, j), ring(i + 1, j + 1), ring(i, j + 1)) for j in range(segments)]
        faces += [(ring(rings - 1, j + 1), ring(rings - 1, j), south) for j in range(segments)]
        _UNIT_SPHERES[segments] = (np.array(pts), faces)
    return _UNIT_SPHERES[segments]


def ball(parts, centre, radii, rotation=None, segments=16):
    """An ellipsoid with the given radii, turned by a 3x3 rotation.

    Its facets are kept finer than FACET: the remesh copies the union's surface faithfully,
    so coarse balls leave their faceting on the skin as a visible grid.
    """
    segments = max(segments, min(MAX_SEGMENTS, 2 * math.ceil(math.pi * max(radii) / FACET)))
    pts, faces = unit_sphere(segments)
    rot = np.array(rotation or Matrix.Identity(3))
    parts.add(((pts * np.array(radii)) @ rot.T) + np.array(centre), faces)


def sweep(bm, chain, depth=1.0, segments=24):
    """Balls packed along a polyline of (point, radius): fused later by the remesh."""
    points = [(Vector(p), r) for p, r in chain]
    for i in range(len(points) - 1):
        (a, ra), (b, rb) = points[i], points[i + 1]
        steps = max(1, math.ceil((b - a).length / (min(ra, rb) * SWEEP_STEP)))
        last = i == len(points) - 2
        for k in range(steps + (1 if last else 0)):
            t = k / steps
            r = ra + (rb - ra) * t
            ball(bm, a.lerp(b, t), (r, r * depth, r), segments=segments)


def finger(parts, base, direction, palm, length, curl):
    """A fat finger in two segments, the outer one bent toward the palm by curl radians."""
    r0, r1 = FINGER_RADII
    mid = base + direction * (length * 0.5)
    bent = (direction * math.cos(curl) + palm * math.sin(curl)).normalized()
    tip = mid + bent * (length * 0.5)
    sweep(parts, [(base, r0), (mid, (r0 + r1) * 0.5), (tip, r1)])


def hand(parts, spec):
    wrist = Vector(spec["wrist"])
    along = Vector(spec["along"]).normalized()
    across = Vector(spec["across"])
    across = (across - along * across.dot(along)).normalized()
    palm = Vector(spec["palm"])
    palm = (palm - along * palm.dot(along) - across * palm.dot(across)).normalized()
    rot = Matrix((across, palm, along)).transposed()

    # The palm: flattened balls swept out of the wrist, widening toward the knuckles.
    for (s0, r0), (s1, r1) in zip(PALM, PALM[1:]):
        steps = max(1, math.ceil((s1 - s0) / (min(min(r0), min(r1)) * SWEEP_STEP)))
        for k in range(steps + 1):
            t = k / steps
            radii = [x + (y - x) * t for x, y in zip(r0, r1)]
            ball(parts, wrist + along * (s0 + (s1 - s0) * t), radii, rot)

    knuckles = wrist + along * (PALM[-1][0] - FINGER_ROOT)
    curl = math.radians(spec["curl"])
    fingers = spec["fingers"]
    widest = max(abs(o) for o, _ in fingers) or 1.0
    for offset, length in fingers:
        fan = math.radians(spec["spread"]) * offset / widest
        direction = along * math.cos(fan) + across * math.sin(fan)
        finger(parts, knuckles + across * offset, direction, palm, length, curl)

    at, out, angle, length = spec.get("thumb_pose", THUMB)
    side = spec["thumb"]
    a = math.radians(angle)
    base = wrist + along * at + across * (side * out)
    direction = along * math.cos(a) + across * (side * math.sin(a))
    finger(parts, base, direction, palm, length, curl * 0.5)


def frame_from_normal(n):
    """Right, up and forward axes for a part that faces along n (n points out of the skin)."""
    f = n.normalized()
    u = Vector((1.0, 0.0, 0.0))
    u = (u - f * f.dot(u)).normalized()
    v = f.cross(u).normalized()
    return u, v, f


def frame_matrix(u, v, f):
    return Matrix((u, v, f)).transposed()      # columns: local X->u, Y->v, Z->f


def mesh_object(name, geometry, collection, materials):
    """A mesh object from a Parts or a bmesh (which is freed)."""
    me = bpy.data.meshes.new(name)
    if isinstance(geometry, Parts):
        me.from_pydata(np.concatenate(geometry.verts).tolist(), [], geometry.faces)
        me.update()
    else:
        geometry.to_mesh(me)
        geometry.free()
    for mat in materials:
        me.materials.append(mat)
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    ob = bpy.data.objects.new(name, me)
    collection.objects.link(ob)
    return ob


def apply_modifiers(ob, depsgraph):
    depsgraph.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(depsgraph))
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    me.name = ob.name
    bpy.data.meshes.remove(old)


def tube(name, points, radius, mat, collection, depsgraph, cyclic=False):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 3
    cu.use_fill_caps = True
    spline = cu.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for p, co in zip(spline.points, points):
        p.co = (*co, 1.0)
    spline.use_cyclic_u = cyclic
    tmp = bpy.data.objects.new(name + "_curve", cu)
    collection.objects.link(tmp)
    depsgraph.update()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(depsgraph))
    me.name = name
    bpy.data.objects.remove(tmp)
    bpy.data.curves.remove(cu)
    me.materials.append(mat)
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    ob = bpy.data.objects.new(name, me)
    collection.objects.link(ob)
    return ob


def skin_bvh(ob):
    me = ob.data
    verts = [ob.matrix_world @ v.co for v in me.vertices]
    polys = [tuple(p.vertices) for p in me.polygons]
    return BVHTree.FromPolygons(verts, polys)


def front_hit(bvh, x, z, from_back=False):
    y = 5.0 if from_back else -5.0
    d = Vector((0.0, -1.0 if from_back else 1.0, 0.0))
    loc, normal, _, _ = bvh.ray_cast(Vector((x, y, z)), d)
    return loc, normal


def inside(bvh, point):
    loc, normal, _, _ = bvh.find_nearest(point)
    return loc is not None and (point - loc).dot(normal) < 0.0


# ---------------------------------------------------------------- scene

def fresh_scene():
    old = bpy.data.scenes.get(SCENE)
    if old is not None:
        for ob in list(old.collection.all_objects):
            bpy.data.objects.remove(ob, do_unlink=True)
        if len(bpy.data.scenes) > 1:
            bpy.data.scenes.remove(old)
    for me in list(bpy.data.meshes):
        if me.name.startswith(PREFIX) and me.users == 0:
            bpy.data.meshes.remove(me)
    if bpy.context.window is None:
        # Headless: build in the context scene, so operators (the glTF export) see it.
        scene = bpy.context.scene
        for ob in list(scene.collection.all_objects):
            bpy.data.objects.remove(ob, do_unlink=True)
        scene.name = SCENE
        return scene
    scene = bpy.data.scenes.new(SCENE)
    bpy.context.window.scene = scene
    return scene


def stage(scene):
    """A camera, a key light and a soft world, for looking at the model."""
    world = bpy.data.worlds.get(PREFIX + "world") or bpy.data.worlds.new(PREFIX + "world")
    try:
        world.use_nodes = True
    except (AttributeError, TypeError):
        pass
    bg = next((n for n in world.node_tree.nodes if n.type == "BACKGROUND"), None)
    if bg is not None:
        bg.inputs["Color"].default_value = (0.32, 0.34, 0.38, 1.0)
        bg.inputs["Strength"].default_value = 1.0
    scene.world = world

    sun = bpy.data.lights.new(PREFIX + "key", "SUN")
    sun.energy = 3.0
    key = bpy.data.objects.new(PREFIX + "key", sun)
    key.rotation_euler = (math.radians(50), math.radians(-25), math.radians(-30))
    scene.collection.objects.link(key)

    cam_data = bpy.data.cameras.new(PREFIX + "camera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.3
    cam = bpy.data.objects.new(PREFIX + "camera", cam_data)
    cam.location = (0.05, -6.0, 0.97)
    cam.rotation_euler = (math.radians(90), 0.0, 0.0)
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.resolution_x = 900
    scene.render.resolution_y = 1000
    scene.render.film_transparent = True
    for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            continue


# ---------------------------------------------------------------- the alien

def build_skin(collection, depsgraph, mat):
    bm = Parts()
    sweep(bm, TORSO, depth=TORSO_DEPTH, segments=40)
    for stalk in ANTENNAE:
        sweep(bm, stalk, segments=16)
        ball(bm, stalk[-1][0], (ANTENNA_BALL,) * 3)
    for side in (-1.0, 1.0):
        sweep(bm, [((side * p[0], p[1], p[2]), r) for p, r in LEG])
        turn = Matrix.Rotation(math.radians(-side * FOOT_TURN), 3, "Z")
        ball(bm, (side * FOOT_CENTRE[0], FOOT_CENTRE[1], FOOT_CENTRE[2]), FOOT_RADII, turn)
    sweep(bm, WAVE_ARM)
    hand(bm, WAVE_HAND)
    sweep(bm, REST_ARM)
    hand(bm, REST_HAND)

    ob = mesh_object(PREFIX + "skin", bm, collection, [mat])
    print("skin parts: %d faces" % len(ob.data.polygons), flush=True)
    remesh = ob.modifiers.new("remesh", "REMESH")
    remesh.mode = "VOXEL"
    remesh.voxel_size = VOXEL
    remesh.adaptivity = 0.0
    remesh.use_smooth_shade = True
    smooth = ob.modifiers.new("smooth", "SMOOTH")
    smooth.factor = SMOOTH_FACTOR
    smooth.iterations = SMOOTH_REPEAT
    apply_modifiers(ob, depsgraph)
    faces = len(ob.data.polygons)
    print("fused: %d faces" % faces, flush=True)
    if faces > SKIN_FACES:
        decimate = ob.modifiers.new("decimate", "DECIMATE")
        decimate.ratio = SKIN_FACES / faces
        apply_modifiers(ob, depsgraph)
    ob.data.polygons.foreach_set("use_smooth", [True] * len(ob.data.polygons))
    return ob


def cut_mouth(skin, bvh, collection, depsgraph, mouth_mat, tongue_mat):
    hit, _ = front_hit(bvh, 0.0, MOUTH_CENTRE_Z)
    rx, ry, rz = MOUTH_RADII
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=24, radius=1.0)
    for v in bm.verts:
        x, y, z = v.co
        top = MOUTH_SMILE / rz * (x * x)          # unit-space parabola, rising at the corners
        if z > top:
            z = top
        v.co = Vector((x * rx, y * ry, z * rz))
    centre = Vector((0.0, hit.y + MOUTH_INSET, MOUTH_CENTRE_Z))
    bmesh.ops.translate(bm, vec=centre, verts=bm.verts)
    cutter = mesh_object(PREFIX + "mouth_cutter", bm, collection, [mouth_mat])

    mod = skin.modifiers.new("mouth", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.object = cutter
    mod.solver = "FLOAT"      # one simple cutter: the fast solver is enough
    try:
        mod.material_mode = "TRANSFER"
    except (AttributeError, TypeError):
        pass
    cutter.hide_render = True
    cutter.hide_viewport = True
    apply_modifiers(skin, depsgraph)
    bpy.data.objects.remove(cutter)

    bm = Parts()
    offset, radii = TONGUE
    ball(bm, (offset[0], hit.y + offset[1], offset[2]), radii, segments=32)
    mesh_object(PREFIX + "tongue", bm, collection, [tongue_mat])


def build_eye(bvh, collection, depsgraph, mats):
    hit, normal = front_hit(bvh, 0.0, EYE_HEIGHT)
    u, v, f = frame_from_normal(normal)
    centre = hit - f * EYE_SINK

    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=64, v_segments=48, radius=1.0)
    bm.faces.ensure_lookup_table()
    pupil_s, rim_s, iris_s = PUPIL / EYE_RADIUS, IRIS_RIM / EYE_RADIUS, IRIS / EYE_RADIUS
    for face in bm.faces:
        c = face.calc_center_median()
        lateral = math.hypot(c.x, c.y)
        index = 0
        if c.z > 0.0:
            if lateral < pupil_s:
                index = 3
            elif lateral < rim_s:
                index = 1
            elif lateral < iris_s:
                index = 2
        face.material_index = index
    m = Matrix.Translation(centre) @ frame_matrix(u, v, f).to_4x4() @ Matrix.Diagonal(
        (EYE_RADIUS, EYE_RADIUS, EYE_DEPTH, 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    mesh_object(PREFIX + "eye", bm, collection,
                [mats["sclera"], mats["iris"], mats["iris_rim"], mats["pupil"]])

    def on_eye(du, dv):
        rho = math.hypot(du, dv) / EYE_RADIUS
        lift = EYE_DEPTH * math.sqrt(max(0.0, 1.0 - rho * rho))
        return centre + u * du + v * dv + f * lift

    bm = Parts()
    rot = frame_matrix(u, v, f)
    for (du, dv), r in SHINES:
        ball(bm, on_eye(du, dv) + f * 0.004, (r, r, r * 0.3), rot, segments=20)
    mesh_object(PREFIX + "eye_shine", bm, collection, [mats["shine"]])

    # The dark outline where the eyeball meets the skin, found angle by angle.
    ring = []
    for i in range(72):
        phi = math.tau * i / 72
        d = u * math.cos(phi) + v * math.sin(phi)
        found = None
        steps = 200
        for k in range(steps + 1):
            rho = EYE_RADIUS * (0.6 + 0.4 * k / steps)
            lift = EYE_DEPTH * math.sqrt(max(0.0, 1.0 - (rho / EYE_RADIUS) ** 2))
            p = centre + d * rho + f * lift
            if inside(bvh, p):
                found = p
                break
        ring.append(found or centre + d * EYE_RADIUS)
    tube(PREFIX + "eye_outline", ring, EYE_OUTLINE, mats["outline"], collection, depsgraph, cyclic=True)

    # The brow crease, an arc laid on the skin above the eye.
    arc = []
    for i in range(25):
        a = math.radians(BROW_SPAN[0] + (BROW_SPAN[1] - BROW_SPAN[0]) * i / 24)
        target = hit + u * (BROW_RADIUS * math.cos(a)) + v * (BROW_RADIUS * math.sin(a))
        loc, _ = front_hit(bvh, target.x, target.z)
        if loc is not None:
            arc.append(loc)
    tube(PREFIX + "brow", arc, BROW_THICKNESS, mats["brow"], collection, depsgraph)


def build_spots(bvh, collection, mat):
    rng = random.Random(SEED)
    placed = [(x, z, r, False) for x, z, r in SPOTS]
    back = []
    while len(back) < BACK_SPOTS:          # scattered, but never touching: touching spots read as one blob
        x, z, r = rng.uniform(-0.42, 0.42), rng.uniform(0.35, 1.55), rng.uniform(0.022, 0.06)
        if all(math.hypot(x - bx, z - bz) > (r + br) * 1.6 for bx, bz, br in back):
            back.append((x, z, r))
    placed += [(x, z, r, True) for x, z, r in back]
    bm = Parts()
    for x, z, r, back in placed:
        loc, normal = front_hit(bvh, x, z, from_back=back)
        if loc is None:
            continue
        u, v, f = frame_from_normal(normal)
        squash = rng.uniform(0.8, 1.1)
        rot = frame_matrix(u, v, f)
        ball(bm, loc - f * (SPOT_THICKNESS * 0.5), (r, r * squash, SPOT_THICKNESS), rot, segments=20)
    mesh_object(PREFIX + "spots", bm, collection, [mat])


def build():
    started = time.time()
    scene = fresh_scene()
    collection = bpy.data.collections.new(PREFIX + "mascot")
    scene.collection.children.link(collection)
    depsgraph = scene.view_layers[0].depsgraph
    mats = {key: make_material(key) for key in COLOURS}

    skin = build_skin(collection, depsgraph, mats["skin"])
    print("skin: %d faces, %.1fs" % (len(skin.data.polygons), time.time() - started), flush=True)
    bvh = skin_bvh(skin)                     # the eye, spots and mouth fit this, before the cut
    build_eye(bvh, collection, depsgraph, mats)
    build_spots(bvh, collection, mats["spot"])
    skin.data.materials.append(mats["mouth"])
    cut_mouth(skin, bvh, collection, depsgraph, mats["mouth"], mats["tongue"])
    stage(scene)

    faces = sum(len(o.data.polygons) for o in collection.objects if o.type == "MESH")
    print("alien mascot: %d objects, %d faces, %.1fs"
          % (len(collection.objects), faces, time.time() - started), flush=True)
    return scene


def _arg(name):
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    return argv[argv.index(name) + 1] if name in argv else None


if __name__ == "__main__":
    built = build()
    render = _arg("--render")
    if render:
        # Front, three-quarter, side and back: the camera circles the model.
        cam = built.camera
        stem = render[:-4] if render.lower().endswith(".png") else render
        for angle in (0, 35, 90, 180):
            a = math.radians(angle)
            cam.location = (6.0 * math.sin(a) + 0.05 * math.cos(a), -6.0 * math.cos(a), 0.97)
            cam.rotation_euler = (math.radians(90), 0.0, a)
            built.render.filepath = render if angle == 0 else "%s_%d.png" % (stem, angle)
            bpy.ops.render.render(write_still=True, scene=built.name)
            print("rendered", built.render.filepath, flush=True)
        cam.location = (0.05, -6.0, 0.97)
        cam.rotation_euler = (math.radians(90), 0.0, 0.0)
    out = _arg("--out")
    if out:
        for other in [s for s in bpy.data.scenes if s != built]:
            bpy.data.scenes.remove(other)
        bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
        print("wrote", out, flush=True)
