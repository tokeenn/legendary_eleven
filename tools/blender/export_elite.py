# Académie d'élite : export d'un seul FBX pour Roblox + extraction de l'intro (lecture seule du .blend).
# Usage :
#   blender --background --factory-startup Elite_Academy.blend --python tools/blender/export_elite.py -- Elite.fbx elite.json
# Puis : node tools/gen_elite_intro.js elite.json  (génère src/client/Intro/EliteIntroData.luau)
#
# Roblox n'a qu'une matière par objet importé : chaque objet est séparé par matière
#   M_Palette → <nom>, M_Neon → <nom>__Neon, M_NeonRed → __NeonRed, M_Warm → __Warm,
#   M_Glass → __Glass, M_Floor → __Floor, M_EmblemGlow → __Glow.
# Les volumes de brume (Haze_*) ne sont pas exportés : Roblox les remplace par Atmosphere.
import bpy, bmesh, sys, json, math
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roblox_fbx  # export commun : textures intégrées + contrôles Roblox
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
out_fbx, out_json = args[0], args[1]
scene = bpy.context.scene
MARKERS = ("ArrivalStart", "AvenueMid", "CorridorExit", "PitchView", "PlayerSpawn")
SUFFIX = {"M_Palette": "", "M_Neon": "__Neon", "M_NeonRed": "__NeonRed", "M_Warm": "__Warm",
          "M_Glass": "__Glass", "M_Floor": "__Floor", "M_EmblemGlow": "__Glow"}
STEP = 2


def r(v, n=3):
    return round(v, n)


# ── Données de l'intro (avant toute modification) ─────────────────────────────
cam = bpy.data.objects["Cam_EntryFlight"]


def mat(m):
    return [r(m[i][j], 4) for i in range(3) for j in range(4)]


def emission(name):
    m = bpy.data.materials.get(name)
    if not m or not m.use_nodes:
        return None
    for n in m.node_tree.nodes:
        if n.type == "EMISSION":
            return n.inputs["Strength"]
    return None


lights = [o for o in bpy.data.objects if o.type == "LIGHT"]
energy = {o.name: [] for o in lights}
mats = {k: [] for k in ("M_Neon", "M_NeonRed", "M_Warm", "M_EmblemGlow")}
frames = []
for f in range(scene.frame_start, scene.frame_end + 1):
    scene.frame_set(f)
    if (f - scene.frame_start) % STEP == 0:
        frames.append({"f": f, "m": mat(cam.matrix_world), "lens": r(cam.data.lens)})
        for k in mats:
            s = emission(k)
            mats[k].append(r(s.default_value, 4) if s else 0)
    for o in lights:
        energy[o.name].append(o.data.energy)

out_lights = []
for o in lights:
    e = energy[o.name]
    on = next((i for i, v in enumerate(e) if v > 1e-3), None)
    d = o.matrix_world.to_3x3() @ Vector((0, 0, -1))
    L = o.data
    out_lights.append({
        "name": o.name, "type": L.type, "pos": [r(v) for v in o.matrix_world.translation],
        "dir": [r(v, 4) for v in d], "color": [r(v) for v in L.color],
        "energy": r(max(e)), "final": r(e[-1]), "onFrame": None if on is None else scene.frame_start + on,
        "angle": r(math.degrees(L.spot_size), 2) if L.type == "SPOT" else None,
        "blend": r(L.spot_blend) if L.type == "SPOT" else None,
        "size": r(L.size) if L.type == "AREA" else None,
    })

markers = {}
for name in MARKERS:
    ob = bpy.data.objects.get(name)
    if ob:
        pts = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
        markers[name] = [r(v, 4) for v in sum(pts, Vector()) / 8]

json.dump({"fps": scene.render.fps, "start": scene.frame_start, "end": scene.frame_end, "step": STEP,
           "sensor_width": cam.data.sensor_width, "res": [scene.render.resolution_x, scene.render.resolution_y],
           "frames": frames, "mats": mats, "lights": out_lights, "markers": markers}, open(out_json, "w"))

# ── Export FBX (image finale : tout allumé, peu importe pour la géométrie) ───
scene.frame_set(scene.frame_end)


def split(ob):
    base = ob.name
    slots = [s.material for s in ob.material_slots]
    if len([m for m in slots if m]) <= 1:
        return [ob]
    ob.name = base + "__source"
    pieces = []
    for index, m in enumerate(slots):
        if not m:
            continue
        mesh = ob.data.copy()
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != index], context="FACES")
        if not bm.faces:
            bm.free()
            continue
        bm.to_mesh(mesh)
        bm.free()
        piece = bpy.data.objects.new(base + SUFFIX.get(m.name, "__" + m.name), mesh)
        piece.matrix_world = ob.matrix_world.copy()
        mesh.materials.clear()
        mesh.materials.append(m)
        scene.collection.objects.link(piece)
        pieces.append(piece)
    return pieces


selected = []
for ob in list(bpy.data.objects):
    if ob.type != "MESH" or ob.name.startswith("Haze_"):
        continue
    if ob.name in MARKERS:
        selected.append(ob)
        continue
    if not ob.visible_get():
        continue
    selected += split(ob)

roblox_fbx.export(selected, out_fbx)
print("OK", len(selected), "objets,", len(out_lights), "lumières ->", out_fbx)
