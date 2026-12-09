# Extraction d'une cinématique de super-technique (lecture seule du .blend, rien n'est enregistré) :
#   - une KeyframeSequence R15 (.rbxmx) par armature animée (mêmes poses que export_r15_anims.py) ;
#   - un JSON : caméras image par image (coupes franches = marqueurs liés à une caméra), position de chaque rig,
#     accessoires suivis (ballon, ancre de traînée), marqueurs.
# Usage :
#   blender -b --factory-startup <Clip>_R15.blend --python tools/blender/extract_sig_clips.py -- <dossier_sortie> <nom_clip>
# Puis : node tools/gen_sig_clips.js (publication Open Cloud faite à part, ids dans tools/sig_export/published_sig_ids.json).
# Repère de sortie : studs Roblox, origine = origine Blender ; Roblox (x, y, z) = (−x, z, y) Blender, échelle 1/0,36.
import bpy, sys, os, json, math, re
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
OUTDIR, CLIP = args[0], args[1]
os.makedirs(OUTDIR, exist_ok=True)

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
SRC = open(os.path.join(HERE, "export_r15_anims.py"), encoding="utf-8").read()
head = SRC.split("rig = bpy.data.objects[RIG]")[0]
tail = SRC.split("rig = bpy.data.objects[RIG]")[1].split("# contrôle de repos")[0]
armatures = [o for o in bpy.data.objects if o.type == "ARMATURE"]
G = {"__file__": os.path.join(HERE, "export_r15_anims.py"), "__name__": "exp"}
sys.argv = [sys.argv[0], "--", OUTDIR, armatures[0].name]
exec(compile(head + "rig = bpy.data.objects[RIG]" + tail, "export_r15_anims.py", "exec"), G)
scene = bpy.context.scene
FPS = G["FPS"]; STEP = G["STEP"]; CW = G["CW"]; CWI = G["CWI"]; REST = G["REST"]; U = G["U"]
N = scene.frame_end
M3 = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))

# caméras liées aux marqueurs de la timeline (une caméra par plan, coupes franches)
marks = sorted([(m.frame, m.name, m.camera) for m in scene.timeline_markers if m.camera], key=lambda t: t[0])
cut_frames = [f for f, _, _ in marks]


def cam_at(f):
    cam = None
    for mf, _, c in marks:
        if mf <= f: cam = c
    return cam or scene.camera


def conv_rot(m):
    r = M3 @ m.to_3x3()
    q = r.to_quaternion().normalized().to_matrix()
    return q


def r4(v): return round(v, 4)


def cam_row(f):
    scene.frame_set(f)
    cam = cam_at(f)
    w = cam.matrix_world
    t = CW @ w.translation
    r = conv_rot(w)
    sw = cam.data.sensor_width
    fit_h = sw * scene.render.resolution_y / scene.render.resolution_x   # capteur effectif vertical (16:9 : 20,25)
    fov = math.degrees(2 * math.atan((fit_h / 2) / cam.data.lens))
    row = [r4(t.x), r4(t.y), r4(t.z)] + [r4(r[i][j]) for i in range(3) for j in range(3)] + [round(fov, 3)]
    return row, cam.name


def hrp_row(rig, f):
    scene.frame_set(f)
    wc = CW @ rig.matrix_world @ CWI
    m = wc @ REST["HumanoidRootPart"]
    t = m.translation
    r = m.to_3x3().to_quaternion().normalized().to_matrix()
    return [r4(t.x), r4(t.y), r4(t.z)] + [r4(r[i][j]) for i in range(3) for j in range(3)]


def prop_row(ob, f):
    scene.frame_set(f)
    t = CW @ ob.matrix_world.translation
    return [r4(t.x), r4(t.y), r4(t.z)]


cams, camnames = [], []
for f in range(1, N + 1):
    row, nm = cam_row(f); cams.append(row); camnames.append(nm)

rigs = {}
for rg in armatures:
    act = rg.animation_data.action if rg.animation_data else None
    if act is None:
        continue
    G["rig"] = rg
    G["assign"](act)
    frames = sorted(set(list(range(1, N + 1, STEP)) + [N] + cut_frames))
    kfs = []
    for f in frames:
        parts = G["parts_at"](f)
        kfs.append(G["keyframe_xml"]((f - 1) / FPS, G["transforms"](parts), []))
    # séquence : même enveloppe que export_r15_anims.py (voir sa fin d'écriture)
    name = act.name
    xml = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
           'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4"><Item class="KeyframeSequence" '
           f'referent="{G["ref"]()}"><Properties><string name="Name">{name}</string><bool name="Loop">false</bool>'
           f'<token name="Priority">2</token></Properties>' + "".join(kfs) + "</Item></roblox>")
    fn = f"{name}.rbxmx"
    open(os.path.join(OUTDIR, fn), "w", encoding="utf-8").write(xml)
    root = [hrp_row(rg, f) for f in range(1, N + 1)]
    moving = any(max(abs(a - b) for a, b in zip(root[0], r)) > 1e-3 for r in root)
    rigs[rg.name] = {"action": name, "file": fn, "root": root if moving else root[0], "moving": moving,
                     "duration": round((N - 1) / FPS, 4)}
    print("RIG", rg.name, name, len(frames), "clés", "mobile" if moving else "fixe")

props = {}
for ob in bpy.data.objects:
    if re.search(r"(_Ballon|TraineeAncre)$", ob.name):
        props[ob.name] = [prop_row(ob, f) for f in range(1, N + 1)]

out = {"clip": CLIP, "fps": FPS, "frames": N, "markers": [[f, n] for f, n, _ in marks], "cams": cams,
       "rigs": rigs, "props": props}
json.dump(out, open(os.path.join(OUTDIR, CLIP + ".json"), "w"), separators=(",", ":"))
print("OK", CLIP, N, "images,", len(rigs), "rigs,", len(props), "accessoires,", len(marks), "plans")
