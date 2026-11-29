# Hub des joueurs + hologrammes (collections « Hub » et « HubHolo » de Tilleuls_Entree.blend) → un seul FBX.
# Lecture seule du .blend. Usage :
#   blender --background --factory-startup Tilleuls_Entree.blend --python tools/blender/export_hub.py -- Hub.fbx
# Pose de l'image 1 (pose de repos des hologrammes, que le jeu anime ensuite).
# Une matière par pièce dans Roblox : les objets sont séparés par matière
#   M_Palette / M_Holo_* / M_HoloBeam_* / M_Holo_Outfit → <nom> ; M_HoloEdge_* → <nom>__Edge ;
#   M_Glass → <nom>__Glass ; M_Hub<Couleur> → <nom>__Hub<Couleur> (néons des pôles).
import bpy, bmesh, sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roblox_fbx  # export commun : textures intégrées + contrôles Roblox

out = sys.argv[sys.argv.index("--") + 1]
scene = bpy.context.scene
scene.frame_set(1)


def suffix(mat):
    n = mat.name
    if n.startswith("M_HoloEdge"):
        return "__Edge"
    if n == "M_Glass":
        return "__Glass"
    if n.startswith("M_Hub"):
        return "__" + n[2:]
    return ""


def split(ob):
    slots = [s.material for s in ob.material_slots]
    if len([m for m in slots if m]) <= 1:
        return [ob]
    base = ob.name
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
        name = base + suffix(m)
        if name == base:
            ob.name = base + "__source"
        piece = bpy.data.objects.new(name, mesh)
        piece.matrix_world = ob.matrix_world.copy()
        mesh.materials.clear()
        mesh.materials.append(m)
        scene.collection.objects.link(piece)
        pieces.append(piece)
    return pieces


selected = []
for coll in ("Hub", "HubHolo"):
    for ob in list(bpy.data.collections[coll].all_objects):
        if ob.type == "MESH":
            selected += split(ob)
for name in ("HubSpawn", "Bus_TravelPoint"):   # reperes (apparition, zone de voyage du bus)
    marker = bpy.data.objects.get(name)
    if marker:
        selected.append(marker)
# vantaux du bus : exportes portes fermees (l'ouverture Door_Open_* est refaite en Tween dans Roblox)
for ob in selected:
    if ob.name.startswith("Bus_Door"):
        ob.animation_data_clear()
        ob.location = (0, 0, 0)

roblox_fbx.export(selected, out)
print("OK", len(selected), "objets ->", out)
for ob in selected:
    print("P", ob.name)
