# Extraction de l'intro (lecture seule) : trajectoire de Cam_IntroFlight, ouverture des portes, repères.
# Usage :
#   blender --background --factory-startup Tilleuls_Entree.blend --python tools/blender/extract_intro.py -- intro.json
# Puis : node tools/gen_intro_path.js intro.json  (génère src/client/Intro/IntroPath.luau)
import bpy, json, sys
from mathutils import Vector

out = sys.argv[sys.argv.index("--") + 1]
scene = bpy.context.scene
cam = bpy.data.objects["Cam_IntroFlight"]
STEP = 2  # une image sur deux : le jeu interpole entre les échantillons

def mat(m):
    return [round(m[r][c], 4) for r in range(3) for c in range(4)]

frames, doors = [], {"School_Door_L": [], "School_Door_R": []}
for f in range(scene.frame_start, scene.frame_end + 1, STEP):
    scene.frame_set(f)
    frames.append({"f": f, "m": mat(cam.matrix_world), "lens": round(cam.data.lens, 3)})
    for name in doors:
        ob = bpy.data.objects.get(name)
        if ob:
            doors[name].append(mat(ob.matrix_world))

scene.frame_set(scene.frame_start)
markers = {}
for name in ("IntroStart", "IntroGate", "IntroPitch", "IntroEnd", "PlayerSpawn"):
    ob = bpy.data.objects.get(name)
    if ob:
        # Les origines sont toutes au centre du portail : on prend le centre de la géométrie.
        pts = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
        markers[name] = [round(v, 4) for v in sum(pts, Vector()) / 8]

json.dump({
    "fps": scene.render.fps, "step": STEP, "start": scene.frame_start, "end": scene.frame_end,
    "sensor_width": cam.data.sensor_width, "res": [scene.render.resolution_x, scene.render.resolution_y],
    "frames": frames, "doors": doors, "markers": markers,
}, open(out, "w"))
print("OK", len(frames), "échantillons", list(markers))
