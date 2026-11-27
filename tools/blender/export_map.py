# Export de la carte en un seul FBX pour l'Importateur 3D de Roblox (lecture seule du .blend : rien n'est enregistré).
# Usage : blender --background --factory-startup Tilleuls_Entree.blend --python tools/blender/export_map.py -- Tilleuls.fbx
import bpy, sys
out = sys.argv[sys.argv.index("--") + 1]
# Effets de l'intro (accrochés à la caméra) et rayons : pas dans la carte du jeu.
SKIP_PARENTS = {"Cam_IntroFlight"}
SKIP_NAMES = {"Door_Rays"}
# Repères utilisés par le jeu (intro) : toujours exportés, même masqués dans Blender.
MARKERS = {"IntroStart", "IntroGate", "IntroPitch", "IntroEnd", "PlayerSpawn"}
bpy.ops.object.select_all(action="DESELECT")
count = 0
for ob in bpy.data.objects:
    if ob.type != "MESH" or ob.name in SKIP_NAMES:
        continue
    if ob.parent and ob.parent.name in SKIP_PARENTS:
        continue
    if ob.name in MARKERS:
        ob.hide_set(False)  # en mémoire seulement : le .blend n'est pas enregistré
        ob.hide_viewport = False
    elif not ob.visible_get():
        continue
    ob.select_set(True)
    count += 1
bpy.ops.export_scene.fbx(filepath=out, use_selection=True, object_types={"MESH"},
    apply_unit_scale=True, apply_scale_options="FBX_SCALE_UNITS", axis_forward="-Z", axis_up="Y",
    mesh_smooth_type="FACE", path_mode="COPY", embed_textures=True, bake_anim=False)
print("OK", count, "objets ->", out)
