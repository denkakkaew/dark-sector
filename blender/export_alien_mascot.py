"""
Dark Sector — the title screen's waving green alien.

    blender/build_alien_mascot.py (modelled from code) -> assets/object/alien_mascot/alien_mascot.glb

The companion of export_astronaut.py, for the mascot on the other side of the menu. There is
no source download: this builds the model with build_alien_mascot.build(), then

* **decimates** the skin and spots to a title-screen budget (the eye and its rings are kept
  as built, so they stay round);
* **joins** every part into one mesh with one material per colour. The colours are flat, so
  unlike the astronaut's painting the title lights this model;
* builds the same **four-bone rig** as the astronaut: body (pivoting at the feet), upper
  arm, forearm and hand, on the raised arm's joints, which come from the build script's
  WAVE_ARM and WAVE_HAND, so moving the arm there moves the rig with it;
* keys a looping **wave**: the forearm swings out from the elbow and back three times, the
  hand flaps a beat behind it, then the arm rests, while the body sways about the feet.
  It is a little longer than the astronaut's, so the two never wave in step.

Weights
-------
As for the astronaut, the arm is found by distance **along the surface** from the
fingertips: the raised arm rises past the side of the head, which is near in a straight
line and far along the skin. Each arm vertex is then shared between the three arm bones by
nearness to their segments. The eye, spots, brow and tongue are separate shells, so each of
their vertices copies the weights of the nearest skin vertex: a spot on the arm moves with
the arm.

How to run
----------
Headless, from the repo root:

    "<blender>/blender.exe" --background --factory-startup \
        --python blender/export_alien_mascot.py [-- --preview <dir>]

`--preview` also renders the front view at the wave's extremes into <dir>.
"""

import heapq
import math
import os
import sys

import bmesh
import bpy
from mathutils import Quaternion, Vector
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import build_alien_mascot as alien  # noqa: E402

OUT = os.path.join(ROOT, "assets", "object", "alien_mascot", "alien_mascot.glb")

SKIN_TRIANGLES = 34000
SPOT_RATIO = 0.35
FPS = 24
LOOP_FRAMES = 108               # 4.5 s: out of step with the astronaut's 4 s

_HAND = alien.WAVE_HAND
_ALONG = Vector(_HAND["along"]).normalized()
JOINTS = {
    "shoulder": Vector((-0.40, 0.0, 0.97)),
    "elbow": Vector(alien.WAVE_ARM[1][0]),
    "wrist": Vector(_HAND["wrist"]),
    "tip": Vector(_HAND["wrist"]) + _ALONG * 0.30,
}
# Fingertip seeds for the surface distance: skin this far past the wrist along the hand.
SEED_REACH = 0.20
SHOULDER_BLEND = 0.06
BONE_SOFTNESS = 0.04

# The raised arm is on -X, where a positive turn about +Y swings it in toward the head;
# keys are written with positive = outward and flipped by this.
SIDE = -1.0
# (frame, degrees about the world Y axis, toward the viewer)
FOREARM_KEYS = [(0, 0), (9, 22), (20, 2), (31, 24), (42, 2), (53, 22), (66, 0), (108, 0)]
HAND_KEYS = [(0, 0), (13, 10), (24, -8), (35, 10), (46, -8), (57, 7), (68, 0), (108, 0)]
BODY_KEYS = [(0, 0), (27, 1.4), (54, 0), (81, -1.4), (108, 0)]


def log(*args):
    print("[alien]", *args, flush=True)


def triangles(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def decimate(ob, ratio, depsgraph):
    mod = ob.modifiers.new("decimate", 'DECIMATE')
    mod.ratio = ratio
    alien.apply_modifiers(ob, depsgraph)


def join(scene):
    """Every mesh part into one object, the skin first; returns it and the skin's vertex count."""
    parts = sorted((o for o in scene.collection.all_objects if o.type == 'MESH'),
                   key=lambda o: o.name != alien.PREFIX + "skin")
    bm = bmesh.new()
    materials = []
    skin_verts = 0
    for ob in parts:
        start = len(bm.faces)
        bm.from_mesh(ob.data)                  # appends: repeated calls join meshes
        bm.faces.ensure_lookup_table()
        remap = []
        for mat in ob.data.materials:
            if mat not in materials:
                materials.append(mat)
            remap.append(materials.index(mat))
        for i in range(start, len(bm.faces)):
            face = bm.faces[i]
            face.material_index = remap[face.material_index] if remap else 0
        if not skin_verts:
            skin_verts = len(bm.verts)
    me = bpy.data.meshes.new("AlienMascot")
    bm.to_mesh(me)
    bm.free()
    for mat in materials:
        me.materials.append(mat)
    mesh = bpy.data.objects.new("AlienMascot", me)
    scene.collection.objects.link(mesh)
    for ob in parts:
        bpy.data.objects.remove(ob)
    for ob in [o for o in scene.objects if o.type in ('CAMERA', 'LIGHT')]:
        bpy.data.objects.remove(ob)
    return mesh, skin_verts


def build_armature():
    data = bpy.data.armatures.new("AlienRig")
    rig = bpy.data.objects.new("AlienRig", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    body = data.edit_bones.new("body")
    body.head, body.tail = Vector((0, 0, 0)), Vector((0, 0, 0.9))
    chain = [("upper_arm", "shoulder", "elbow"), ("forearm", "elbow", "wrist"), ("hand", "wrist", "tip")]
    parent = body
    for name, a, b in chain:
        bone = data.edit_bones.new(name)
        bone.head, bone.tail = JOINTS[a], JOINTS[b]
        bone.parent = parent
        bone.use_connect = parent is not body
        parent = bone
    bpy.ops.object.mode_set(mode='OBJECT')
    return rig


def surface_distance_from_fingertips(verts, edges, skin_verts):
    adjacent = [[] for _ in range(skin_verts)]
    for a, b in edges:
        if a < skin_verts and b < skin_verts:
            length = (verts[a] - verts[b]).length
            adjacent[a].append((b, length))
            adjacent[b].append((a, length))
    dist = [math.inf] * skin_verts
    heap = []
    wrist = JOINTS["wrist"]
    for i in range(skin_verts):
        co = verts[i]
        if co.x < -0.5 and (co - wrist).dot(_ALONG) > SEED_REACH:
            dist[i] = 0.0
            heap.append((0.0, i))
    log("fingertip seeds", len(heap))
    heapq.heapify(heap)
    while heap:
        d, u = heapq.heappop(heap)
        if d > dist[u]:
            continue
        for w, length in adjacent[u]:
            if d + length < dist[w]:
                dist[w] = d + length
                heapq.heappush(heap, (dist[w], w))
    return dist


def segment_distance(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def skin(mesh, rig, skin_verts):
    verts = [v.co.copy() for v in mesh.data.vertices]
    dist = surface_distance_from_fingertips(verts, [tuple(e.vertices) for e in mesh.data.edges], skin_verts)
    near_shoulder = sorted(dist[i] for i in range(skin_verts)
                           if (verts[i] - JOINTS["shoulder"]).length < 0.16 and dist[i] < math.inf)
    shoulder_d = near_shoulder[len(near_shoulder) // 2]
    log("surface distance fingertips -> shoulder %.3f" % shoulder_d)

    segments = {
        "upper_arm": (JOINTS["shoulder"], JOINTS["elbow"]),
        "forearm": (JOINTS["elbow"], JOINTS["wrist"]),
        "hand": (JOINTS["wrist"], JOINTS["tip"]),
    }
    weights = []
    arm_count = 0
    for i in range(skin_verts):
        co = verts[i]
        arm = 1.0 - smoothstep(shoulder_d - SHOULDER_BLEND, shoulder_d + SHOULDER_BLEND, dist[i])
        w = {}
        if arm > 0.0:
            arm_count += 1
            scores = {n: math.exp(-segment_distance(co, a, b) / BONE_SOFTNESS) for n, (a, b) in segments.items()}
            total = sum(scores.values()) or 1.0
            for name, score in scores.items():
                if arm * score / total > 0.001:
                    w[name] = arm * score / total
        if arm < 1.0:
            w["body"] = 1.0 - arm
        weights.append(w)
    log("arm vertices", arm_count, "of", skin_verts)

    tree = KDTree(skin_verts)
    for i in range(skin_verts):
        tree.insert(verts[i], i)
    tree.balance()
    for i in range(skin_verts, len(verts)):
        weights.append(weights[tree.find(verts[i])[1]])

    groups = {name: mesh.vertex_groups.new(name=name) for name in ("body", "upper_arm", "forearm", "hand")}
    for i, w in enumerate(weights):
        for name, value in w.items():
            groups[name].add([i], value, 'REPLACE')

    mesh.parent = rig
    mod = mesh.modifiers.new("rig", 'ARMATURE')
    mod.object = rig


def key_rotation(pose_bone, keys, sign=1.0, pivot_axis=Vector((0, 1, 0))):
    """Keys rotations about a world axis, converted into the bone's own space."""
    rest = pose_bone.bone.matrix_local.to_3x3()
    pose_bone.rotation_mode = 'QUATERNION'
    for frame, degrees in keys:
        world = Quaternion(pivot_axis, math.radians(sign * degrees)).to_matrix()
        pose_bone.rotation_quaternion = (rest.inverted() @ world @ rest).to_quaternion()
        pose_bone.keyframe_insert("rotation_quaternion", frame=frame)


def animate(rig):
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_start, scene.frame_end = 0, LOOP_FRAMES
    rig.animation_data_create()
    action = bpy.data.actions.new("wave")
    rig.animation_data.action = action
    key_rotation(rig.pose.bones["forearm"], FOREARM_KEYS, SIDE)
    key_rotation(rig.pose.bones["hand"], HAND_KEYS, SIDE)
    key_rotation(rig.pose.bones["body"], BODY_KEYS)


def preview(out_dir):
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.display.shading.light = 'STUDIO'
    scene.display.shading.color_type = 'MATERIAL'
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = 450, 520
    cam_data = bpy.data.cameras.new("preview")
    cam_data.type = 'ORTHO'
    cam_data.ortho_scale = 2.3
    cam = bpy.data.objects.new("preview", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.location = Vector((0, -5, 0.95))
    cam.rotation_euler = (math.radians(90), 0, 0)
    for frame in (0, 9, 20, 31):
        scene.frame_set(frame)
        scene.render.filepath = os.path.join(out_dir, "alien_wave_%02d.png" % frame)
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)
    scene.frame_set(0)


def export(mesh, rig):
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    mesh.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(
        filepath=OUT,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_skins=True,
        export_animations=True,
        export_animation_mode='ACTIONS',
    )
    log("wrote", OUT, "%.1f MB" % (os.path.getsize(OUT) / 1e6))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    preview_dir = argv[argv.index("--preview") + 1] if "--preview" in argv else None
    scene = alien.build()
    depsgraph = scene.view_layers[0].depsgraph
    skin_part = bpy.data.objects[alien.PREFIX + "skin"]
    decimate(skin_part, min(1.0, SKIN_TRIANGLES / triangles(skin_part)), depsgraph)
    decimate(bpy.data.objects[alien.PREFIX + "spots"], SPOT_RATIO, depsgraph)
    mesh, skin_verts = join(scene)
    log("joined: %d triangles, %d materials" % (triangles(mesh), len(mesh.data.materials)))
    rig = build_armature()
    skin(mesh, rig, skin_verts)
    animate(rig)
    if preview_dir:
        preview(preview_dir)
    export(mesh, rig)


main()
