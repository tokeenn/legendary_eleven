# Animations de match (MATCH-001) : Match_Joueur.blend → une KeyframeSequence R6 par animation (.rbxmx) + index JSON.
# Auteur : Claude Desktop (2026-11-30). Lecture seule du .blend.
# Usage :
#   blender --background --factory-startup Match_Joueur.blend --python tools/blender/export_match_anims.py -- <dossier_sortie>
#
# Principe : pour chaque image, la matrice de déformation de chaque os Blender (pose × repos⁻¹) est convertie dans le
# repère Roblox (x = −xB, y = zB, z = yB, en studs : 1 stud = 0,36 m ; le joueur regarde −Z comme dans Blender il regarde −Y),
# appliquée à la pièce R6 au repos, puis traduite en Motor6D.Transform :
#   Part1 = Part0 · C0 · Transform · C1⁻¹   ⇒   Transform = C0⁻¹ · Part0⁻¹ · Part1 · C1
# avec les C0/C1 standards du personnage R6. Contrôle : à la pose de repos, toutes les Transform valent l'identité.
import bpy, sys, os, json, math
from mathutils import Matrix, Vector

OUT = sys.argv[sys.argv.index("--") + 1]
os.makedirs(OUT, exist_ok=True)
U = 0.36
STEP = 2                                   # une clé toutes les 2 images (30 i/s → 15 clés/s), interpolation linéaire
FPS = 30
ANIMS = {  # nom : (priorité, boucle, marqueurs {nom Roblox : image}, membre de contact au « Hit »)
    "Idle": ("Movement", True, {}, None),
    "Walk": ("Movement", True, {}, None),
    "Run": ("Movement", True, {}, None),
    "Dribble": ("Movement", True, {"Hit": 7}, "Right Leg"),
    "Defend": ("Action", True, {}, None),
    "Stop": ("Action", False, {}, None),
    "GKReady": ("Action", True, {}, None),
    "GKSave": ("Action", False, {"Hit": 15, "Land": 22}, "Right Arm"),
    "Tackle": ("Action", False, {"Hit": 12, "Land": 8}, "Left Leg"),
    "Header": ("Action", False, {"Hit": 15, "Land": 26}, "Head"),
}
PRIORITY = {"Idle": 0, "Movement": 1, "Action": 2}


def cf(x, y, z, *r):
    return Matrix(((r[0], r[1], r[2], x), (r[3], r[4], r[5], y), (r[6], r[7], r[8], z), (0, 0, 0, 1)))


# R6 : (Part0, Part1, C0, C1) — valeurs standards du personnage R6 de Roblox
JOINTS = {
    "Torso": ("HumanoidRootPart", cf(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), cf(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)),
    "Head": ("Torso", cf(0, 1, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), cf(0, -0.5, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)),
    "Right Arm": ("Torso", cf(1, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), cf(-0.5, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)),
    "Left Arm": ("Torso", cf(-1, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), cf(0.5, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)),
    "Right Leg": ("Torso", cf(1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), cf(0.5, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)),
    "Left Leg": ("Torso", cf(-1, -1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), cf(-0.5, 1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)),
}
REST = {"HumanoidRootPart": Matrix.Translation((0, 3, 0)), "Torso": Matrix.Translation((0, 3, 0)),
        "Head": Matrix.Translation((0, 4.5, 0)), "Right Arm": Matrix.Translation((1.5, 3, 0)),
        "Left Arm": Matrix.Translation((-1.5, 3, 0)), "Right Leg": Matrix.Translation((0.5, 1, 0)),
        "Left Leg": Matrix.Translation((-0.5, 1, 0))}
# Blender (m) → Roblox (studs)
M = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
CW = Matrix.Scale(1 / U, 4) @ M
CWI = CW.inverted()
# point de contact (repos, repère Roblox) des membres qui touchent le ballon
CONTACT = {"Right Leg": Vector((0.5, 0.15, -0.7)), "Left Leg": Vector((-0.5, 0.15, -0.7)),
           "Head": Vector((0, 5.05, -0.2)), "Right Arm": Vector((1.5, 2.0, -0.4))}

rig = bpy.data.objects["MatchRig"]
scene = bpy.context.scene


def assign(action):
    if rig.animation_data is None: rig.animation_data_create()
    rig.animation_data.action = action
    try:
        if len(action.slots): rig.animation_data.action_slot = action.slots[0]
    except AttributeError:
        pass


def parts_at(frame):
    scene.frame_set(frame)
    out = {"HumanoidRootPart": REST["HumanoidRootPart"].copy()}
    for name in REST:
        if name == "HumanoidRootPart": continue
        pb = rig.pose.bones[name]
        D = rig.matrix_world @ pb.matrix @ pb.bone.matrix_local.inverted() @ rig.matrix_world.inverted()
        out[name] = (CW @ D @ CWI) @ REST[name]
    return out


def transforms(parts):
    t = {}
    for name, (p0, C0, C1) in JOINTS.items():
        t[name] = C0.inverted() @ parts[p0].inverted() @ parts[name] @ C1
    return t


def ortho(m):
    """re-orthonormalise la rotation (les déformations d'os sont rigides, on corrige seulement l'arrondi)."""
    q = m.to_quaternion().normalized(); r = q.to_matrix().to_4x4(); r.translation = m.translation; return r


def cframe_xml(name, m):
    m = ortho(m); t = m.translation
    vals = dict(X=t.x, Y=t.y, Z=t.z, R00=m[0][0], R01=m[0][1], R02=m[0][2], R10=m[1][0], R11=m[1][1], R12=m[1][2],
                R20=m[2][0], R21=m[2][1], R22=m[2][2])
    inner = "".join(f"<{k}>{v:.6f}</{k}>" for k, v in vals.items())
    return f'<CoordinateFrame name="{name}">{inner}</CoordinateFrame>'


REF = [0]


def ref():
    REF[0] += 1; return f"RBX{REF[0]:06d}"


def pose_xml(name, cfm, children, weight=1.0):
    kids = "".join(children)
    return (f'<Item class="Pose" referent="{ref()}"><Properties><string name="Name">{name}</string>'
            f'{cframe_xml("CFrame", cfm)}<token name="EasingDirection">0</token><token name="EasingStyle">0</token>'
            f'<float name="Weight">{weight}</float></Properties>{kids}</Item>')


def keyframe_xml(time, tf, markers):
    limbs = [pose_xml(n, tf[n], []) for n in ("Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg")]
    torso = pose_xml("Torso", tf["Torso"], limbs)
    root = pose_xml("HumanoidRootPart", Matrix.Identity(4), [torso], weight=0.0)
    mk = "".join(f'<Item class="KeyframeMarker" referent="{ref()}"><Properties><string name="Name">{m}</string>'
                 f'<string name="Value"></string></Properties></Item>' for m in markers)
    return (f'<Item class="Keyframe" referent="{ref()}"><Properties><string name="Name">Keyframe</string>'
            f'<float name="Time">{time:.4f}</float></Properties>{root}{mk}</Item>')


# --- contrôle : pose de repos → Transform = identité
rest_act = bpy.data.actions.new("_Rest"); assign(rest_act)
for pb in rig.pose.bones:
    pb.rotation_euler = (0, 0, 0); pb.location = (0, 0, 0)
scene.frame_set(1)
err = max(max(abs(a - b) for a, b in zip(sum((list(r) for r in tf), []), sum((list(r) for r in Matrix.Identity(4)), [])))
          for tf in transforms(parts_at(1)).values())
print(f"CONTROLE repos : écart max à l'identité = {err:.2e}")
assert err < 1e-4, "C0/C1 ou repos incohérents"

index = {}
for name, (prio, loop, markers, contact) in ANIMS.items():
    act = bpy.data.actions["MatchAnim_" + name]; assign(act)
    n = int(act["frames"])
    frames = list(range(1, n + 2, STEP))
    if frames[-1] != n + 1: frames.append(n + 1)
    for f in markers.values():
        if f not in frames: frames.append(f)
    frames.sort()
    kfs = []; hit_point = None
    for f in frames:
        parts = parts_at(f)
        mk = [m for m, mf in markers.items() if mf == f]
        kfs.append(keyframe_xml((f - 1) / FPS, transforms(parts), mk))
        if "Hit" in mk and contact:
            local = REST[contact].inverted() @ CONTACT[contact]
            world = parts[contact] @ local
            hrp = parts["HumanoidRootPart"].inverted() @ world
            hit_point = [round(hrp.x, 3), round(hrp.y, 3), round(hrp.z, 3)]
    body = (f'<Item class="KeyframeSequence" referent="{ref()}"><Properties><string name="Name">MatchAnim_{name}</string>'
            f'<bool name="Loop">{"true" if loop else "false"}</bool><token name="Priority">{PRIORITY[prio]}</token>'
            f'</Properties>{"".join(kfs)}</Item>')
    xml = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
           'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">' + body + '</roblox>')
    fn = f"MatchAnim_{name}.rbxmx"
    open(os.path.join(OUT, fn), "w", encoding="utf-8").write(xml)
    index[name] = {"file": fn, "duration": round(n / FPS, 4), "loop": loop, "priority": prio,
                   "markers": {m: round((f - 1) / FPS, 4) for m, f in markers.items()},
                   "hitPointHRP": hit_point, "keyframes": len(frames)}
    print("ANIM", name, n, "images,", len(frames), "clés,", prio, "boucle" if loop else "", markers, hit_point or "")

ball = bpy.data.objects.get("Match_Ball")
index["_ball"] = {"file": "Match_Ball.fbx", "diameterStuds": round(2 * max(v.co.length for v in ball.data.vertices) / U, 3)}
index["_notes"] = ("Repère : studs, Roblox ; hitPointHRP = point de contact (pied / tête / main) dans le repère du "
                   "HumanoidRootPart au marqueur Hit : placer le ballon à ce point + son rayon vers l'avant (−Z).")
json.dump(index, open(os.path.join(OUT, "match_anims.json"), "w", encoding="utf-8"), indent=2, ensure_ascii=False)
# ballon : exporteur commun (palette intégrée)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roblox_fbx
roblox_fbx.export([ball], os.path.join(OUT, "Match_Ball.fbx"))
print("OK", len(ANIMS), "animations ->", OUT)
