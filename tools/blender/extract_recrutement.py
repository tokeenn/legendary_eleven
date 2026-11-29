# Animation de recrutement (Recrutement_Stade.blend) → données pour le jeu (lecture seule du .blend).
# Usage :
#   blender --background --factory-startup Recrutement_Stade.blend --python tools/blender/extract_recrutement.py -- recrutement.json
# Puis : node tools/gen_recruit_data.js recrutement.json markers.json  (génère src/shared/Recruit/RecruitData.luau)
# • Caméra : objet CineCam animé par CineCam_<Version>_<Rareté> (trajet) et CineLens_<…> (focale), image par image.
# • Joueur : MannequinRig (os R6) animé par Celebrate_<Rareté> : matrice monde de chaque os, image par image,
#   plus la pose de repos (pour recaler les pièces R6 du jeu).
# • Défilé ×5 (BLD-001) : plans CineCam_Multi_<Open|Walk|Alert|Lineup> et marche Walk_Multi (clé « Multi »).
# Coordonnées Blender de cette scène (tunnel en +Y), en mètres.
import bpy, sys, json

out = sys.argv[sys.argv.index("--") + 1]
scene = bpy.context.scene
cam = bpy.data.objects["CineCam"]
rig = bpy.data.objects["MannequinRig"]
VERSIONS = ("Normal", "Fast")
MULTI_SHOTS = ("Multi_Open", "Multi_Walk", "Multi_Alert", "Multi_Lineup")
WALKS = {"Multi": "Walk_Multi"}  # marches hors célébrations : clé du jeu → action Blender
RARITIES = ("Common", "Rare", "Epic", "Legendary", "Mythic", "Secret")
BONES = ("HumanoidRootPart", "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg")


def assign(idb, action):
    if idb.animation_data is None:
        idb.animation_data_create()
    ad = idb.animation_data
    ad.action = action
    try:
        if action is not None and len(action.slots) > 0:
            ad.action_slot = action.slots[0]
    except AttributeError:
        pass


def last_frame(action):
    return int(round(action.frame_range[1]))


def mat(m):
    return [round(m[r][c], 5) for r in range(3) for c in range(4)]


data = {"fps": scene.render.fps, "sensor": cam.data.sensor_width, "cameras": {}, "celebrations": {}, "rest": {}}

# Pose de repos du joueur (avant toute action).
assign(rig, None)
for name in BONES:
    b = rig.data.bones[name]
    data["rest"][name] = mat(rig.matrix_world @ b.matrix_local)

SHOT_KEYS = [f"{version}_{rarity}" for version in VERSIONS for rarity in RARITIES] + list(MULTI_SHOTS)
for key in SHOT_KEYS:
    path = bpy.data.actions.get("CineCam_" + key)
    lens = bpy.data.actions.get("CineLens_" + key)
    if path is None:
        continue
    assign(cam, path)
    assign(cam.data, lens)
    frames = []
    for f in range(0, last_frame(path) + 1):
        scene.frame_set(f)
        frames.append({"m": mat(cam.matrix_world), "lens": round(cam.data.lens, 3)})
    data["cameras"][key] = frames

POSE_KEYS = [(rarity, "Celebrate_" + rarity) for rarity in RARITIES] + list(WALKS.items())
for rarity, action_name in POSE_KEYS:
    action = bpy.data.actions.get(action_name)
    if action is None:
        continue
    assign(rig, action)
    frames = []
    for f in range(0, last_frame(action) + 1):
        scene.frame_set(f)
        frames.append({name: mat(rig.matrix_world @ rig.pose.bones[name].matrix) for name in BONES})
    data["celebrations"][rarity] = frames

json.dump(data, open(out, "w"))
print("OK caméras", {k: len(v) for k, v in data["cameras"].items()}, "célébrations", {k: len(v) for k, v in data["celebrations"].items()})
