# Export de la carte en un seul FBX pour Roblox (lecture seule du .blend : rien n'est enregistré).
# Usage : blender --background --factory-startup Tilleuls_Entree.blend --python tools/blender/export_map.py -- Tilleuls.fbx
#
# Roblox n'a qu'une matière par objet importé : on sépare donc en mémoire
#   • les vitres (M_Glass) des objets qui en ont → « <nom>__Glass » ;
#   • les effets de l'intro par matière (cœur / lueur) → « <nom>__Core », « <nom>__Glow ».
# Les effets sont exportés à l'image FX_FRAME (le jeu les replace ensuite image par image).
import bpy, bmesh, sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roblox_fbx  # export commun : textures intégrées + contrôles Roblox

out = sys.argv[sys.argv.index("--") + 1]
FX_FRAME = 443
MARKERS = {"IntroStart", "IntroGate", "IntroPitch", "IntroEnd", "PlayerSpawn"}
FX_PREFIXES = ("Bolt_", "Charge_", "Spark_", "Shockwave", "Halo_Card", "Door_Rays")
SKIP = {"Logo_Title"}  # le logo n'est jamais exporté

scene = bpy.context.scene
scene.frame_set(FX_FRAME)

def is_fx(ob):
    return ob.name.startswith(FX_PREFIXES)

def split_by_material(ob, suffix_for):
    """Crée un objet par matière (copies en mémoire) ; renvoie la liste des nouveaux objets."""
    base = ob.name
    ob.name = base + "__source"  # libère le nom pour la pièce principale
    pieces = []
    for index, slot in enumerate(ob.material_slots):
        if not slot.material:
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
        piece = bpy.data.objects.new(base + suffix_for(slot.material.name), mesh)
        piece.matrix_world = ob.matrix_world.copy()
        mesh.materials.clear()
        mesh.materials.append(slot.material)
        scene.collection.objects.link(piece)
        pieces.append(piece)
    return pieces

def fx_suffix(mat_name):
    if "Core" in mat_name:
        return "__Core"
    if "Glow" in mat_name:
        return "__Glow"
    return ""

def glass_suffix(mat_name):
    return "__Glass" if mat_name == "M_Glass" else ""

# Le hub des joueurs et ses hologrammes ont leur propre export (export_hub.py, séparé par matière).
HUB_OBJECTS = {"HubSpawn"}
for coll_name in ("Hub", "HubHolo"):
    coll = bpy.data.collections.get(coll_name)
    if coll:
        HUB_OBJECTS |= {o.name for o in coll.all_objects}

selected = []
for ob in list(bpy.data.objects):
    if ob.type != "MESH" or ob.name in SKIP or ob.name in HUB_OBJECTS:
        continue
    if ob.name in MARKERS:
        selected.append(ob)
        continue
    if is_fx(ob):
        mats = [s.material.name for s in ob.material_slots if s.material]
        selected += split_by_material(ob, fx_suffix) if len(mats) > 1 else [ob]
        continue
    if ob.parent and ob.parent.name == "Cam_IntroFlight":
        continue
    if not ob.visible_get():
        continue
    mats = [s.material.name for s in ob.material_slots if s.material]
    if "M_Glass" in mats and len(mats) > 1:
        selected += split_by_material(ob, glass_suffix)
    else:
        selected.append(ob)

roblox_fbx.export(selected, out)
print("OK", len(selected), "objets ->", out)
