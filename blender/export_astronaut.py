"""
Dark Sector — the title screen's waving astronaut.

    planning/characters/astronaut_2k.glb -> assets/object/astronaut/astronaut.glb

The source is an image-to-3D model of the generated astronaut picture
(`planning/characters/astronaut_2k.png`, prompt in tools/character_prompts.md):
one textured mesh of ~1.8M faces, no
skeleton, already standing in the waving pose with its left arm up. This script
turns it into something the title can play:

* **welds** the texture seams the glTF import splits open (the mesh is one
  shell underneath) and **decimates** to ~44k faces;
* keeps the **base colour only**, capped at TEXTURE_SIZE. The title draws it
  unlit, like the 2D art it was made from: the painting already carries its
  own shading, and lighting it again would shade it twice;
* puts the **origin between the feet**;
* builds a **four-bone rig**: body (pivoting at the feet), upper arm, forearm,
  and hand;
* keys a looping **wave** action. The forearm swings out from the elbow and
  back three times, the hand flaps a beat behind it, then the arm rests. The
  body sways a little about the feet the whole time.

Weights
-------
The raised hand sits a few centimetres from the helmet's ear disc. Any weighting
by straight-line distance (Blender's envelopes, "nearest bone") drags the disc
along with the hand. So the arm is found by distance **along the surface** from
the fingertips. Measured on this model, the ear disc is ~1.1 units away that
way, against 0.13 in a straight line. Each arm vertex is then shared between the
three arm bones by nearness to their segments.

How to run
----------
Headless, from the repo root:

    "<blender>/blender.exe" --background --factory-startup \
        --python blender/export_astronaut.py [-- --preview <dir>]

`--preview` also renders the front view at the wave's extremes into <dir>,
which is how to check that only the arm moves. The joint positions in JOINTS
were read off a gridded front and side render of the source; re-measure them if
the source model is replaced.
"""

import heapq
import math
import os
import sys

import bpy
import mathutils
from mathutils import Matrix, Quaternion, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "planning", "characters", "astronaut_2k.glb")
OUT = os.path.join(ROOT, "assets", "object", "astronaut", "astronaut.glb")

DECIMATE_RATIO = 0.025          # 1.78M faces -> ~44k
TEXTURE_SIZE = 1024
FPS = 24
LOOP_FRAMES = 96                # 4 s

# Source coordinates (Blender, Z up, the model facing -Y), measured on a
# gridded render; the arm's centre line at each joint.
JOINTS = {
    "shoulder": Vector((0.17, -0.044, 0.03)),
    "elbow": Vector((0.38, -0.093, -0.03)),
    "wrist": Vector((0.47, -0.151, 0.13)),
    "tip": Vector((0.63, -0.18, 0.37)),
}
# Fingertip seeds for the surface distance: the outermost part of the hand
# (source coordinates, before the feet are moved to the origin).
SEED_MIN_X = 0.6
SEED_MIN_Z = 0.2
# The arm ends this far along the surface from the fingertips past the shoulder
# joint, blended over SHOULDER_BLEND either side.
SHOULDER_BLEND = 0.06
# Within the arm, how sharply a vertex prefers its nearest bone (units).
BONE_SOFTNESS = 0.025

# The wave, in degrees about the world Y axis (toward the viewer), positive =
# away from the head. (frame, degrees)
FOREARM_KEYS = [(0, 0), (8, 20), (18, 4), (28, 22), (38, 4), (48, 20), (60, 0), (96, 0)]
HAND_KEYS = [(0, 0), (12, 9), (22, -7), (32, 9), (42, -7), (52, 6), (62, 0), (96, 0)]
# A slow sway of the whole body about the feet, so it is never a still picture.
BODY_KEYS = [(0, 0), (24, 1.4), (48, 0), (72, -1.4), (96, 0)]


def log(*args):
    print("[astronaut]", *args, flush=True)


def clear_scene():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)


def import_source():
    bpy.ops.import_scene.gltf(filepath=SRC)
    mesh = next(o for o in bpy.data.objects if o.type == 'MESH')
    mesh.name = mesh.data.name = "Astronaut"
    return mesh


def weld_and_decimate(mesh):
    bpy.context.view_layer.objects.active = mesh
    mesh.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.remove_doubles(threshold=0.0001)
    bpy.ops.object.mode_set(mode='OBJECT')
    mod = mesh.modifiers.new("decimate", 'DECIMATE')
    mod.ratio = DECIMATE_RATIO
    bpy.ops.object.modifier_apply(modifier=mod.name)
    log("decimated to", len(mesh.data.polygons), "faces")


def base_colour_only(mesh):
    """Rebuilds the material as base colour -> Principled, texture capped."""
    mat = mesh.data.materials[0]
    nodes = mat.node_tree.nodes
    bsdf = next(n for n in nodes if n.type == 'BSDF_PRINCIPLED')
    link = bsdf.inputs["Base Color"].links[0]
    image = link.from_node.image
    for n in list(nodes):
        if n not in (bsdf, link.from_node) and n.type != 'OUTPUT_MATERIAL':
            nodes.remove(n)
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = 1.0
    if image.size[0] > TEXTURE_SIZE:
        image.scale(TEXTURE_SIZE, TEXTURE_SIZE)
    image.name = "astronaut_basecolor"
    mat.name = "Astronaut"
    log("texture", tuple(image.size))


def feet_to_origin(mesh):
    lowest = min(v.co.z for v in mesh.data.vertices)
    shift = Vector((0, 0, -lowest))
    mesh.data.transform(Matrix.Translation(shift))
    for key in JOINTS:
        JOINTS[key] = JOINTS[key] + shift
    return shift


def build_armature():
    data = bpy.data.armatures.new("AstronautRig")
    rig = bpy.data.objects.new("AstronautRig", data)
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


def surface_distance_from_fingertips(mesh, shift):
    verts = [v.co.copy() for v in mesh.data.vertices]
    adjacent = [[] for _ in verts]
    for e in mesh.data.edges:
        a, b = e.vertices
        length = (verts[a] - verts[b]).length
        adjacent[a].append((b, length))
        adjacent[b].append((a, length))
    dist = [math.inf] * len(verts)
    heap = []
    for i, co in enumerate(verts):
        if co.x > SEED_MIN_X and co.z > SEED_MIN_Z + shift.z:
            dist[i] = 0.0
            heap.append((0.0, i))
    heapq.heapify(heap)
    while heap:
        d, u = heapq.heappop(heap)
        if d > dist[u]:
            continue
        for w, length in adjacent[u]:
            if d + length < dist[w]:
                dist[w] = d + length
                heapq.heappush(heap, (dist[w], w))
    return verts, dist


def segment_distance(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def skin(mesh, rig, shift):
    verts, dist = surface_distance_from_fingertips(mesh, shift)
    # How far along the surface the shoulder is: the arm surface nearest the
    # shoulder joint.
    near_shoulder = [dist[i] for i, co in enumerate(verts)
                     if (co - JOINTS["shoulder"]).length < 0.12 and dist[i] < math.inf]
    near_shoulder.sort()
    shoulder_d = near_shoulder[len(near_shoulder) // 2]
    log("surface distance fingertips -> shoulder %.3f" % shoulder_d)

    groups = {name: mesh.vertex_groups.new(name=name) for name in ("body", "upper_arm", "forearm", "hand")}
    segments = {
        "upper_arm": (JOINTS["shoulder"], JOINTS["elbow"]),
        "forearm": (JOINTS["elbow"], JOINTS["wrist"]),
        "hand": (JOINTS["wrist"], JOINTS["tip"]),
    }
    arm_count = 0
    for i, co in enumerate(verts):
        arm = 1.0 - smoothstep(shoulder_d - SHOULDER_BLEND, shoulder_d + SHOULDER_BLEND, dist[i])
        if arm > 0.0:
            arm_count += 1
            scores = {n: math.exp(-segment_distance(co, a, b) / BONE_SOFTNESS) for n, (a, b) in segments.items()}
            total = sum(scores.values()) or 1.0
            for name, score in scores.items():
                w = arm * score / total
                if w > 0.001:
                    groups[name].add([i], w, 'REPLACE')
        if arm < 1.0:
            groups["body"].add([i], 1.0 - arm, 'REPLACE')
    log("arm vertices", arm_count, "of", len(verts))

    mesh.parent = rig
    mod = mesh.modifiers.new("rig", 'ARMATURE')
    mod.object = rig


def key_rotation(pose_bone, keys, pivot_axis=Vector((0, 1, 0))):
    """Keys rotations about a world axis, converted into the bone's own space."""
    rest = pose_bone.bone.matrix_local.to_3x3()
    pose_bone.rotation_mode = 'QUATERNION'
    for frame, degrees in keys:
        world = Quaternion(pivot_axis, math.radians(degrees)).to_matrix()
        local = (rest.inverted() @ world @ rest).to_quaternion()
        pose_bone.rotation_quaternion = local
        pose_bone.keyframe_insert("rotation_quaternion", frame=frame)


def animate(rig):
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_start, scene.frame_end = 0, LOOP_FRAMES
    rig.animation_data_create()
    action = bpy.data.actions.new("wave")
    rig.animation_data.action = action
    key_rotation(rig.pose.bones["forearm"], FOREARM_KEYS)
    key_rotation(rig.pose.bones["hand"], HAND_KEYS)
    key_rotation(rig.pose.bones["body"], BODY_KEYS)
    return action


def preview(rig, out_dir):
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.display.shading.light = 'FLAT'
    scene.display.shading.color_type = 'TEXTURE'
    scene.render.resolution_x, scene.render.resolution_y = 450, 600
    cam_data = bpy.data.cameras.new("preview")
    cam_data.type = 'ORTHO'
    cam_data.ortho_scale = 2.1
    cam = bpy.data.objects.new("preview", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    views = {"front": Vector((0, -5, 0.95)), "side": Vector((5, 0, 0.95))}
    for frame in (0, 8, 18, 28):
        scene.frame_set(frame)
        for name, at in views.items():
            cam.location = at
            cam.rotation_euler = (Vector((0, 0, 0.95)) - at).to_track_quat('-Z', 'Y').to_euler()
            scene.render.filepath = os.path.join(out_dir, "wave_%s_%02d.png" % (name, frame))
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
        export_image_format='JPEG',
        export_jpeg_quality=90,
    )
    log("wrote", OUT, "%.1f MB" % (os.path.getsize(OUT) / 1e6))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    preview_dir = argv[argv.index("--preview") + 1] if "--preview" in argv else None
    clear_scene()
    mesh = import_source()
    weld_and_decimate(mesh)
    base_colour_only(mesh)
    shift = feet_to_origin(mesh)
    rig = build_armature()
    skin(mesh, rig, shift)
    animate(rig)
    if preview_dir:
        preview(rig, preview_dir)
    export(mesh, rig)


main()
