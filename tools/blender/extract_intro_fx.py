# Extraction des effets de l'intro (lecture seule) : pour chaque effet, à chaque échantillon,
# visibilité, transformation (relative à la caméra si l'effet y est accroché) et opacité animée ;
# + intensité de la lumière des portes, soleil et ciel.
# Usage : blender --background --factory-startup Tilleuls_Entree.blend --python tools/blender/extract_intro_fx.py -- fx.json
# Puis : node tools/gen_intro_fx.js fx.json  (génère src/client/Intro/IntroFX.luau)
import bpy, json, sys
from mathutils import Vector

out = sys.argv[sys.argv.index("--") + 1]
scene = bpy.context.scene
cam = bpy.data.objects["Cam_IntroFlight"]
STEP = 2
FX_FRAME = 443  # image à laquelle export_map.py exporte les effets
FX_PREFIXES = ("Bolt_", "Charge_", "Spark_", "Shockwave", "Halo_Card", "Door_Rays")

def anim_paths(idblock):
    paths = set()
    ad = getattr(idblock, "animation_data", None)
    if not ad or not ad.action:
        return paths
    try:
        for layer in ad.action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    paths |= {c.data_path for c in bag.fcurves}
    except Exception:
        paths |= {c.data_path for c in getattr(ad.action, "fcurves", [])}
    return paths

def mat3x4(m):
    return [round(m[r][c], 4) for r in range(3) for c in range(4)]

def emission_of(mat):
    if mat.node_tree:
        for n in mat.node_tree.nodes:
            if n.type == "EMISSION":
                return [round(v, 3) for v in n.inputs["Color"].default_value[:3]], round(n.inputs["Strength"].default_value, 2)
    return [1, 1, 1], 1.0

fx = [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(FX_PREFIXES)]
records = {}
for ob in fx:
    mats = [s.material for s in ob.material_slots if s.material]
    opacity = None
    for m in mats:
        for path in anim_paths(m.node_tree) if m.node_tree else []:
            opacity = (m, path)
    pieces = []
    for m in mats:
        suffix = "__Core" if "Core" in m.name else "__Glow" if "Glow" in m.name else ""
        color, strength = emission_of(m)
        pieces.append({"suffix": suffix if len(mats) > 1 else "", "color": color, "strength": strength})
    records[ob.name] = {"onCamera": ob.parent == cam, "pieces": pieces, "samples": [], "opacity": opacity}

door_light = bpy.data.objects.get("Door_Light")
light_samples = []
for f in range(scene.frame_start, scene.frame_end + 1, STEP):
    scene.frame_set(f)
    cam_inv = cam.matrix_world.inverted()
    for ob in fx:
        rec = records[ob.name]
        m = cam_inv @ ob.matrix_world if rec["onCamera"] else ob.matrix_world
        alpha = 1.0
        if rec["opacity"]:
            mat, path = rec["opacity"]
            alpha = float(mat.node_tree.path_resolve(path))
        rec["samples"].append([0 if ob.hide_render else 1, round(alpha, 3)] + mat3x4(m))
    if door_light:
        light_samples.append(round(door_light.data.energy, 1))

# Transformation de référence (image d'export) : le jeu en déduit le décalage de chaque pièce importée.
scene.frame_set(FX_FRAME)
for ob in fx:
    records[ob.name]["exportWorld"] = mat3x4(ob.matrix_world)
    records[ob.name].pop("opacity")

sun = bpy.data.objects.get("Sun_Key")
world_color = None
if scene.world and scene.world.node_tree:
    for n in scene.world.node_tree.nodes:
        if n.type == "BACKGROUND":
            world_color = [round(v, 3) for v in n.inputs["Color"].default_value[:3]]
json.dump({
    "fps": scene.render.fps, "step": STEP, "start": scene.frame_start, "end": scene.frame_end, "fxFrame": FX_FRAME,
    "fx": records,
    "doorLight": {
        "energy": light_samples,
        "position": [round(v, 3) for v in door_light.matrix_world.translation] if door_light else None,
    },
    "sun": {
        "color": [round(c, 3) for c in sun.data.color],
        "energy": sun.data.energy,
        "direction": [round(v, 4) for v in (sun.matrix_world.to_quaternion() @ Vector((0, 0, -1)))],
    } if sun else None,
    "world": world_color,
}, open(out, "w"))
print("OK", len(fx), "effets,", len(light_samples), "échantillons")
