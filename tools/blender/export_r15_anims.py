# Animations R15 (R15-001 / MATCH-001) : <fichier>.blend → une KeyframeSequence R15 par action R15_<Nom> (.rbxmx) + index JSON.
# Auteur : Claude Desktop (2026-11-30). Lecture seule du .blend.
# Usage :
#   blender --background --factory-startup Match_R15.blend --python tools/blender/export_r15_anims.py -- <dossier_sortie> [rig]
#
# Gabarit : assets/blender/r15/r15_lib.py (joints J). Si assets/rigs/r15_blocky.json (relevé Studio) existe, ses C0/C1 et
# CFrames de pièces remplacent les valeurs approchées. Transform = C0⁻¹ · Part0⁻¹ · Part1 · C1 (Pose.CFrame = Motor6D.Transform).
# Contrôle : à la pose de repos, toutes les Transform valent l'identité.
import bpy, sys, os, json, math
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
OUT = args[0]; RIG = args[1] if len(args) > 1 else "MatchRig15"
INDEX = args[2] if len(args) > 2 else "r15_anims.json"      # ex. r15_recrue.json pour l'invocation et les hologrammes
os.makedirs(OUT, exist_ok=True)
U = 0.36
FPS = 30
STEP = 2
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
lib = {"__file__": os.path.join(ROOT, "assets", "blender", "r15", "r15_lib.py")}
exec(compile(open(os.path.join(ROOT, "assets", "blender", "r15", "r15_lib.py"), encoding="utf-8").read(), "r15_lib.py", "exec"), lib)
J = lib["J"]

# Motor6D R15 : nom → (Part0, Part1, articulation)
MOTORS = {"Root": ("HumanoidRootPart", "LowerTorso", "Root"), "Waist": ("LowerTorso", "UpperTorso", "Waist"),
          "Neck": ("UpperTorso", "Head", "Neck")}
for s in ("Left", "Right"):
    MOTORS.update({f"{s}Shoulder": ("UpperTorso", f"{s}UpperArm", f"{s}Shoulder"),
                   f"{s}Elbow": (f"{s}UpperArm", f"{s}LowerArm", f"{s}Elbow"),
                   f"{s}Wrist": (f"{s}LowerArm", f"{s}Hand", f"{s}Wrist"),
                   f"{s}Hip": ("LowerTorso", f"{s}UpperLeg", f"{s}Hip"),
                   f"{s}Knee": (f"{s}UpperLeg", f"{s}LowerLeg", f"{s}Knee"),
                   f"{s}Ankle": (f"{s}LowerLeg", f"{s}Foot", f"{s}Ankle")})
CENTER = {"HumanoidRootPart": (0, 2.35, 0), "LowerTorso": (0, 2.35, 0), "UpperTorso": (0, 3.4, 0), "Head": (0, 4.8, 0)}
for s, sx in (("Left", -1), ("Right", 1)):
    CENTER.update({f"{s}UpperArm": (sx * 1.5, 3.625, 0), f"{s}LowerArm": (sx * 1.5, 2.575, 0), f"{s}Hand": (sx * 1.5, 1.925, 0),
                   f"{s}UpperLeg": (sx * 0.5, 1.75, 0), f"{s}LowerLeg": (sx * 0.5, 0.8, 0), f"{s}Foot": (sx * 0.5, 0.16, -0.15)})
REST = {n: Matrix.Translation(Vector(c)) for n, c in CENTER.items()}
C0 = {m: Matrix.Translation(Vector(J[j]) - Vector(CENTER[p0])) for m, (p0, p1, j) in MOTORS.items()}
C1 = {m: Matrix.Translation(Vector(J[j]) - Vector(CENTER[p1])) for m, (p0, p1, j) in MOTORS.items()}
SOURCE = "approché (r15_lib.py)"
dump = os.path.join(ROOT, "assets", "rigs", "r15_blocky.json")
if lib.get("DUMP"):
    d = lib["DUMP"]
    def cfm(v): return Matrix(((v[3], v[4], v[5], v[0]), (v[6], v[7], v[8], v[1]), (v[9], v[10], v[11], v[2]), (0, 0, 0, 1)))
    hrp = Matrix.Translation((0, lib["HRP_Y"], 0))
    for p in d["parts"]: REST[p["name"]] = hrp @ cfm(p["cframeRelHRP"])
    for j in d["joints"]:
        if j["name"] in MOTORS: C0[j["name"]] = cfm(j["c0"]); C1[j["name"]] = cfm(j["c1"])
    SOURCE = "relevé Studio (r15_blocky.json, AnimationConstraint)"

M = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
CW = Matrix.Scale(1 / U, 4) @ M; CWI = CW.inverted()
CONTACT = {"RightFoot": Vector((0, 0.05, -0.45)), "LeftFoot": Vector((0, 0.05, -0.45)), "Head": Vector((0, 0.15, -0.65)),
           "RightHand": Vector((0, -0.2, 0))}                          # décalage depuis le centre de la pièce
ANIMS = {  # nom : (priorité, membre de contact au Hit)
    "Idle": ("Movement", None), "Walk": ("Movement", None), "Run": ("Movement", None), "Sprint": ("Movement", None),
    "Dribble": ("Movement", "RightFoot"), "DribbleSprint": ("Movement", "RightFoot"), "Defend": ("Action", None), "Stop": ("Action", None), "GKReady": ("Action", None),
    "GKSave": ("Action", "RightHand"), "Tackle": ("Action", "LeftFoot"), "Header": ("Action", "Head"),
    "Shot": ("Action", "RightFoot"), "Pass": ("Action", "RightFoot"), "Receive": ("Action", "RightFoot"),
    "Celebrate": ("Action", None), "Dejected": ("Action", None),
}
PRIORITY = {"Idle": 0, "Movement": 1, "Action": 2}
TREE = {"HumanoidRootPart": ["LowerTorso"], "LowerTorso": ["UpperTorso", "LeftUpperLeg", "RightUpperLeg"],
        "UpperTorso": ["Head", "LeftUpperArm", "RightUpperArm"]}
for s in ("Left", "Right"):
    TREE.update({f"{s}UpperArm": [f"{s}LowerArm"], f"{s}LowerArm": [f"{s}Hand"], f"{s}UpperLeg": [f"{s}LowerLeg"], f"{s}LowerLeg": [f"{s}Foot"]})
MOTOR_OF = {p1: m for m, (p0, p1, j) in MOTORS.items()}

rig = bpy.data.objects[RIG]; scene = bpy.context.scene


def assign(action):
    if rig.animation_data is None: rig.animation_data_create()
    rig.animation_data.action = action
    try:
        if action is not None and len(action.slots): rig.animation_data.action_slot = action.slots[0]
    except AttributeError:
        pass


def parts_at(frame):
    scene.frame_set(frame)
    out = {"HumanoidRootPart": REST["HumanoidRootPart"].copy()}
    for name in REST:
        if name == "HumanoidRootPart": continue
        pb = rig.pose.bones[name]
        Dm = rig.matrix_world @ pb.matrix @ pb.bone.matrix_local.inverted() @ rig.matrix_world.inverted()
        out[name] = (CW @ Dm @ CWI) @ REST[name]
    return out


def transforms(parts):
    return {p1: C0[m].inverted() @ parts[p0].inverted() @ parts[p1] @ C1[m] for m, (p0, p1, j) in MOTORS.items()}


def ortho(m):
    q = m.to_quaternion().normalized(); r = q.to_matrix().to_4x4(); r.translation = m.translation; return r


REF = [0]


def ref():
    REF[0] += 1; return f"RBX{REF[0]:06d}"


def cf_xml(m):
    m = ortho(m); t = m.translation
    v = dict(X=t.x, Y=t.y, Z=t.z, R00=m[0][0], R01=m[0][1], R02=m[0][2], R10=m[1][0], R11=m[1][1], R12=m[1][2],
             R20=m[2][0], R21=m[2][1], R22=m[2][2])
    return '<CoordinateFrame name="CFrame">' + "".join(f"<{k}>{x:.6f}</{k}>" for k, x in v.items()) + "</CoordinateFrame>"


def pose_xml(part, tf):
    kids = "".join(pose_xml(c, tf) for c in TREE.get(part, []))
    m = Matrix.Identity(4) if part == "HumanoidRootPart" else tf[part]
    w = 0.0 if part == "HumanoidRootPart" else 1.0
    return (f'<Item class="Pose" referent="{ref()}"><Properties><string name="Name">{part}</string>{cf_xml(m)}'
            f'<token name="EasingDirection">0</token><token name="EasingStyle">0</token><float name="Weight">{w}</float>'
            f'</Properties>{kids}</Item>')


def keyframe_xml(t, tf, markers):
    mk = "".join(f'<Item class="KeyframeMarker" referent="{ref()}"><Properties><string name="Name">{m}</string>'
                 f'<string name="Value"></string></Properties></Item>' for m in markers)
    return (f'<Item class="Keyframe" referent="{ref()}"><Properties><string name="Name">Keyframe</string>'
            f'<float name="Time">{t:.4f}</float></Properties>{pose_xml("HumanoidRootPart", tf)}{mk}</Item>')


# contrôle de repos
rest = bpy.data.actions.new("_Rest"); assign(rest)
for pb in rig.pose.bones: pb.rotation_euler = (0, 0, 0); pb.location = (0, 0, 0)
err = max(max(abs(a - b) for a, b in zip(sum((list(r) for r in tf), []), sum((list(r) for r in Matrix.Identity(4)), [])))
          for tf in transforms(parts_at(1)).values())
print(f"CONTROLE repos ({SOURCE}) : écart max à l'identité = {err:.2e}")
assert err < 1e-3, "repos incohérent (au-delà des arrondis du relevé)"

index = {"_rig": "R15", "_source": SOURCE}
# lot à exporter : toutes les actions R15_<Nom> du fichier (priorité / contact : propriétés de l'action, sinon table ANIMS)
BATCH = []
for _a in bpy.data.actions:
    if not _a.name.startswith("R15_") or "frames" not in _a: continue
    _n = _a.name[4:]
    _p, _c = ANIMS.get(_n, ("Action", None))
    BATCH.append((_n, (_a.get("priority", _p), _a.get("contact", _c))))
for name, (prio, contact) in sorted(BATCH):
    act = bpy.data.actions.get("R15_" + name)
    if act is None: print("absent :", name); continue
    assign(act)
    n = int(act["frames"]); loop = bool(act["loop"])
    markers = {m.name: m.frame for m in act.pose_markers}
    frames = sorted(set(list(range(1, n + 2, STEP)) + [n + 1] + list(markers.values())))
    kfs = []; hit = None
    for f in frames:
        parts = parts_at(f); mk = [m for m, mf in markers.items() if mf == f]
        kfs.append(keyframe_xml((f - 1) / FPS, transforms(parts), mk))
        if "Hit" in mk and contact:
            w = parts[contact] @ CONTACT[contact]
            h = parts["HumanoidRootPart"].inverted() @ w
            hit = [round(h.x, 3), round(h.y, 3), round(h.z, 3)]
    body = (f'<Item class="KeyframeSequence" referent="{ref()}"><Properties><string name="Name">R15_{name}</string>'
            f'<bool name="Loop">{"true" if loop else "false"}</bool><token name="Priority">{PRIORITY[prio]}</token>'
            f'</Properties>{"".join(kfs)}</Item>')
    xml = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
           'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">' + body + "</roblox>")
    fn = f"R15_{name}.rbxmx"; open(os.path.join(OUT, fn), "w", encoding="utf-8").write(xml)
    # déplacement / rotation de fin (repère HRP) : le moteur replace la racine à Resolve pour éviter le « saut » de pose
    last = parts_at(n + 1); hinv = last["HumanoidRootPart"].inverted()
    lt_end = hinv @ last["LowerTorso"]; lt_rest = hinv @ REST["LowerTorso"]
    dpos = lt_end.translation - lt_rest.translation
    fwd = lt_end.to_3x3() @ Vector((0, 0, -1))
    yaw = math.degrees(math.atan2(-fwd.x, -fwd.z))
    index[name] = {"file": fn, "duration": round(n / FPS, 4), "loop": loop, "priority": prio,
                   "markers": {m: round((f - 1) / FPS, 4) for m, f in markers.items()}, "hitPointHRP": hit,
                   "endOffsetHRP": [round(dpos.x, 3), 0.0, round(dpos.z, 3)], "endYawDeg": round(yaw, 1),
                   "keyframes": len(frames)}
    print("ANIM", name, n, "images", len(frames), "clés", prio, "boucle" if loop else "", markers, hit or "")

ball = bpy.data.objects.get("Match_Ball")
if ball:
    index["_ball"] = {"file": "Match_Ball.fbx", "diameterStuds": round(2 * max(v.co.length for v in ball.data.vertices) / U, 3)}
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import roblox_fbx
    roblox_fbx.export([ball], os.path.join(OUT, "Match_Ball.fbx"))
index["_notes"] = ("Studs Roblox ; hitPointHRP = point de contact dans le repère du HumanoidRootPart au marqueur Hit ; "
                   "placer le ballon à ce point + son rayon vers l'avant (−Z). Idle en priorité Idle, déplacements en Movement, gestes en Action.")
json.dump(index, open(os.path.join(OUT, INDEX), "w", encoding="utf-8"), indent=2, ensure_ascii=False)
print("OK", len([k for k in index if not k.startswith("_")]), "animations ->", OUT)
