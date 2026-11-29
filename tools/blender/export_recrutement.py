# Animation de recrutement (Recrutement_Stade.blend) -> FBX animes pour Roblox (Animation Editor / import 3D).
# Lecture seule du .blend. Usage :
#   blender --background --factory-startup Recrutement_Stade.blend --python tools/blender/export_recrutement.py -- <dossier_sortie>
# Produit :
#   Mannequin.fbx (R6 sans animation) + Celebrate_<Rarete>.fbx (marche du joueur, 6 raretes)
#   CineRig.fbx + Cam_<Normal|Fast>_<Rarete>.fbx + Cam_Calibration.fbx (camera bakee sur l'os CameraBone)
#   Prop_Tifo.fbx, Prop_Screen.fbx (accessoires animes)
#   Stadium_<objet>.fbx (pieces statiques : decal de poste, rampes pyro, cables d'ecran)
# Meme regles que roblox_fbx : metres, Forward -Z / Up Y, textures integrees (Principled BSDF), <= 20 000 tris.
import bpy, bmesh, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roblox_fbx

out = sys.argv[sys.argv.index("--") + 1]
os.makedirs(out, exist_ok=True)
sc = bpy.data.scenes["Stade_National"]
if bpy.context.window:
    bpy.context.window.scene = sc
assert bpy.context.scene == sc, "lancer avec la scene Stade_National active (-S Stade_National avant --python)"
vl = sc.view_layers[0]
RAR = ("Common", "Rare", "Epic", "Legendary", "Mythic", "Secret")


def split(ob):
    """une matiere par piece (Roblox n en garde qu une) : copie de l objet par matiere (parent/armature conserves)."""
    mats = [s.material for s in ob.material_slots]
    if len([m for m in mats if m]) <= 1:
        return [ob]
    pieces = []
    for idx, m in enumerate(mats):
        if not m:
            continue
        bm = bmesh.new(); bm.from_mesh(ob.data)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != idx], context="FACES")
        if not bm.faces:
            bm.free(); continue
        me = ob.data.copy(); bm.to_mesh(me); bm.free()
        me.materials.clear(); me.materials.append(m)
        for p in me.polygons: p.material_index = 0
        cp = ob.copy(); cp.data = me; cp.name = f"{ob.name}__{m.name}"
        for c in ob.users_collection: c.objects.link(cp)
        pieces.append(cp)
    ob.hide_set(True)
    return pieces




def clear_nla(o):
    if o.animation_data:
        for t in list(o.animation_data.nla_tracks):
            o.animation_data.nla_tracks.remove(t)


def fbx(objs, path, rig=None, action=None, anim=True):
    meshes = [o for o in objs if o.type == "MESH"]
    if roblox_fbx.check(meshes):
        raise SystemExit("Export annule : objet trop lourd dans " + path)
    roblox_fbx.prepare_materials(meshes)
    for o in vl.objects:
        o.select_set(False)
    if rig is not None:
        clear_nla(rig)
        rig.animation_data_create()
        rig.animation_data.action = action
        if action:
            sc.frame_start, sc.frame_end = int(action.frame_range[0]), int(action.frame_range[1])
    for o in objs:
        o.hide_set(False); o.hide_viewport = False; o.select_set(True)
    vl.objects.active = objs[0]
    bpy.ops.export_scene.fbx(
        filepath=path, use_selection=True, object_types={"ARMATURE", "MESH"},
        apply_unit_scale=True, apply_scale_options="FBX_SCALE_UNITS", axis_forward="-Z", axis_up="Y",
        add_leaf_bones=False, use_armature_deform_only=True, bake_anim=anim, bake_anim_use_nla_strips=False,
        bake_anim_use_all_actions=False, bake_anim_force_startend_keying=True, mesh_smooth_type="FACE",
        path_mode="COPY", embed_textures=True)
    print("FBX ecrit :", path)


done = []
man, mrig = bpy.data.objects["Mannequin"], bpy.data.objects["MannequinRig"]
mrig.location = (0, 0, 0)
manp = split(man)
fbx([mrig] + manp, os.path.join(out, "Mannequin.fbx"), mrig, None, anim=False); done.append("Mannequin")
for r in RAR:
    fbx([mrig] + manp, os.path.join(out, f"Celebrate_{r}.fbx"), mrig, bpy.data.actions[f"Celebrate_{r}"]); done.append(f"Celebrate_{r}")
crig, cmesh = bpy.data.objects["CineRig"], bpy.data.objects["CineRigMesh"]
fbx([crig, cmesh], os.path.join(out, "CineRig.fbx"), crig, None, anim=False); done.append("CineRig")
for a in sorted((a for a in bpy.data.actions if a.name.startswith("Cam_")), key=lambda a: a.name):
    fbx([crig, cmesh], os.path.join(out, a.name + ".fbx"), crig, a); done.append(a.name)
for rn, meshes, an in (("TifoRig", ["Tifo", "TifoTube"], "Prop_Tifo"), ("ScreenRig", ["ScreenCube"], "Prop_Screen")):
    rg = bpy.data.objects[rn]
    fbx([rg] + [p for m in meshes for p in split(bpy.data.objects[m])], os.path.join(out, an + ".fbx"), rg, bpy.data.actions[an]); done.append(an)
statics = ["PositionDecal"] + [f"Pyro_{i}" for i in range(1, 9)] + [f"ScreenCable_{i}" for i in range(1, 5)]
for n in statics:
    o = bpy.data.objects.get(n)
    if o:
        roblox_fbx.export(split(o), os.path.join(out, f"Stadium_{n}.fbx")); done.append(n)
print("OK", len(done), "fichiers ->", out)
