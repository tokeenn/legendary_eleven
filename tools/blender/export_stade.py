# Grand Stade National → deux FBX pour Roblox (lecture seule du .blend).
# Usage :
#   blender --background --factory-startup Stade_National.blend --python tools/blender/export_stade.py -- Stade.fbx Fans.fbx stade.json
# • Stade.fbx : structure + ambiance statique, séparée par matière (une matière par pièce dans Roblox) :
#     M_Glass → __Glass, M_Neon → __Neon, M_Warm → __Warm, M_Screen → __Screen, M_HoloEdge_* → __Edge.
#   Les meshes trop lourds pour Roblox (> 18 000 triangles) sont coupés en morceaux « <nom>_P<i> ».
#   Non exportés : public instancié (Crowd), confettis, flammes et faisceaux du ciel (recréés en effets Roblox).
# • Fans.fbx : les 24 modèles de supporters (pour les premiers rangs).
# • stade.json : repères, projecteurs, pyro, faisceaux du ciel (positions Blender, mètres).
import bpy, bmesh, sys, json, math
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roblox_fbx  # export commun : textures intégrées + contrôles Roblox
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
out_stade, out_fans, out_json = args
scene = bpy.context.scene
scene.frame_set(1)
MAX_TRIS = 18000
MARKERS = ("PlayerSpawn", "TunnelExit", "CenterSpot", "BenchHome", "BenchAway")
SKIP_PREFIX = ("Crowd", "Confetti", "Pyro_Flame", "SkyBeam", "Fan_")


def suffix(name):
    if name == "M_Glass":
        return "__Glass"
    if name in ("M_Neon", "M_Warm", "M_Screen"):
        return "__" + name[2:]
    if name.startswith("M_HoloEdge"):
        return "__Edge"
    return ""


def center(ob):
    pts = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    return [round(v, 3) for v in sum(pts, Vector()) / 8]


def tri_count(mesh):
    return sum(len(p.vertices) - 2 for p in mesh.polygons)


def new_piece(name, mesh, src):
    piece = bpy.data.objects.new(name, mesh)
    piece.matrix_world = src.matrix_world.copy()
    scene.collection.objects.link(piece)
    return piece


def split_heavy(ob):
    """Coupe un mesh trop lourd en tranches le long de son plus grand axe (faces entières)."""
    tris = tri_count(ob.data)
    if tris <= MAX_TRIS:
        return [ob]
    n = math.ceil(tris / MAX_TRIS)
    mw = ob.matrix_world
    centers = [mw @ p.center for p in ob.data.polygons]
    axis = max(range(3), key=lambda a: max(c[a] for c in centers) - min(c[a] for c in centers))
    order = sorted(range(len(centers)), key=lambda i: centers[i][axis])
    per = math.ceil(len(order) / n)
    pieces = []
    base = ob.name
    for k in range(n):
        keep = set(order[k * per:(k + 1) * per])
        mesh = ob.data.copy()
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
        bm.to_mesh(mesh)
        bm.free()
        pieces.append(new_piece(f"{base}_P{k}", mesh, ob))
    ob.name = base + "__heavy"
    return pieces


def split_materials(ob):
    slots = [s.material for s in ob.material_slots]
    if len([m for m in slots if m]) <= 1:
        return [ob]
    base = ob.name
    ob.name = base + "__source"  # libère le nom avant de créer les pièces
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
        mesh.materials.clear()
        mesh.materials.append(m)
        pieces.append(new_piece(base + suffix(m.name), mesh, ob))
    return pieces


def export(objs, path):
    roblox_fbx.export(objs, path)


# ── Données (avant découpe) ──────────────────────────────────────────────────
data = {"markers": {}, "floods": [], "pyro": [], "skybeams": []}
for name in MARKERS:
    ob = bpy.data.objects.get(name)
    if ob:
        data["markers"][name] = center(ob)
for ob in bpy.data.objects:
    if ob.type == "LIGHT" and ob.name.startswith("Flood_"):
        d = ob.matrix_world.to_3x3() @ Vector((0, 0, -1))
        data["floods"].append({"name": ob.name, "pos": [round(v, 3) for v in ob.matrix_world.translation],
                               "dir": [round(v, 4) for v in d]})
    elif ob.name.startswith("Pyro_Base"):
        data["pyro"].append({"name": ob.name, "pos": center(ob)})
    elif ob.name.startswith("SkyBeam") and ob.type == "MESH":
        pts = [ob.matrix_world @ v.co for v in ob.data.vertices]
        low = min(pts, key=lambda p: p.z)
        high = max(pts, key=lambda p: p.z)
        data["skybeams"].append({"name": ob.name, "base": [round(v, 3) for v in low], "top": [round(v, 3) for v in high]})

# ── Stade ────────────────────────────────────────────────────────────────────
selected = []
for ob in list(bpy.data.objects):
    if ob.type != "MESH" or ob.name.startswith(SKIP_PREFIX) or len(ob.data.polygons) == 0:
        continue
    if ob.name in MARKERS:
        selected.append(ob)
        continue
    if not ob.visible_get():
        continue
    for piece in split_materials(ob):
        selected += split_heavy(piece)
export(selected, out_stade)

# ── Supporters ───────────────────────────────────────────────────────────────
# La collection des supporters est exclue de la vue : copies liées à la scène (même mesh).
fans = []
for ob in [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("Fan_")]:
    name = ob.name
    ob.name = name + "__src"
    fans.append(new_piece(name, ob.data, ob))
export(fans, out_fans)

json.dump(data, open(out_json, "w"), indent=1)
print("OK stade", len(selected), "pièces, fans", len(fans))
heavy = [ob.name for ob in selected if "." in ob.name or ob.name.rsplit("_P", 1)[-1].isdigit()]
print("DECOUPES", heavy)
