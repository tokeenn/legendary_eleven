"""Inspection en lecture seule du lobby (Lobby_v6_Nuit.blend) pour préparer les boîtes de collision Studio.

Sortie JSON sur stdout : collections (nombre d'objets), puis pour chaque mesh :
nom, collections, dimensions et boîte englobante mondiale (Blender, mètres).
Aucune modification du .blend.

Usage :
  blender -b --factory-startup --python tools/blender/lobby_collision_boxes.py -- <Lobby_v6_Nuit.blend>
"""
import bpy
import json
import os
import sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
if not argv:
    raise SystemExit("usage : blender -b --factory-startup --python lobby_collision_boxes.py -- <blend>")
blend = os.path.abspath(argv[0])
bpy.ops.wm.open_mainfile(filepath=blend)

collections = {}
for coll in bpy.data.collections:
    collections[coll.name] = len(coll.objects)

objects = []
for ob in bpy.context.scene.objects:
    if ob.type != "MESH":
        continue
    corners = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    lo = [min(c[i] for c in corners) for i in range(3)]
    hi = [max(c[i] for c in corners) for i in range(3)]
    objects.append(
        {
            "name": ob.name,
            "collections": [c.name for c in ob.users_collection],
            "min": [round(v, 3) for v in lo],
            "max": [round(v, 3) for v in hi],
            "size": [round(hi[i] - lo[i], 3) for i in range(3)],
            "verts": len(ob.data.vertices),
        }
    )

print("LOBBY_JSON_BEGIN")
print(json.dumps({"blend": blend, "collections": collections, "objects": objects}, ensure_ascii=False))
print("LOBBY_JSON_END")
