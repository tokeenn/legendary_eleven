--!strict
-- TRAIN-001 : les 7 ateliers d'entraînement de la pelouse des Tilleuls.
-- Source : assets/blender/training/export/training.json (positions en studs, repère Roblox Y haut,
-- mêmes coordonnées que la carte des Tilleuls importée, origine Blender (0,0,0)).
-- La montée de stat (trained[stat]) n'est volontairement PAS branchée ici : elle attend le feu vert du créateur.
-- `animation` / `success` sont les clés de Config/TrainAnims (généré depuis r15_training.json).

local PlayerStats = require(script.Parent.PlayerStats)
local UIImages = require(script.Parent.UIImages)

export type Drill = {
	id: string, -- "Train_kick"
	stat: PlayerStats.StatId, -- la stat travaillée (clé de PlayerStats.ORDER)
	displayName: string, -- libellé de l'atelier ("Tirs au but", ...)
	description: string, -- phrase du panneau d'atelier
	position: Vector3, -- studs, relatif à l'origine de la carte des Tilleuls
	yaw: number, -- degrés, 0 = regarde -Z Roblox
	animation: string, -- clé Config/TrainAnims, boucle
	success: string, -- clé Config/TrainAnims, réussite
	zoneRadius: number,
	color: Color3, -- couleur de la stat (anneau de zone, onglet, panneau)
	icon: string, -- clé Config/UIImages de l'icône de stat
}

local LIST: { Drill } = {
	{
		id = "Train_kick",
		stat = "kick",
		displayName = "Tirs au but",
		description = "Tirs sur cibles suspendues devant le but : précision et puissance.",
		position = Vector3.new(-121.43, 0, -589.29),
		yaw = 90,
		animation = "Train_Kick",
		success = "Train_Success",
		zoneRadius = 21.4,
		color = Color3.fromHex("FF5A36"),
		icon = "stat_kick",
	},
	{
		id = "Train_body",
		stat = "body",
		displayName = "Musculation",
		description = "Pneu à tirer et traîneau à pousser : gagne en puissance.",
		position = Vector3.new(-114.29, 0, -450),
		yaw = -90,
		animation = "Train_Body",
		success = "Train_Success",
		zoneRadius = 21.4,
		color = Color3.fromHex("C9CFDA"),
		icon = "stat_body",
	},
	{
		id = "Train_control",
		stat = "control",
		displayName = "Jonglage",
		description = "Slalom balle au pied entre les plots et jongles.",
		position = Vector3.new(7.14, 0, -496.43),
		yaw = 0,
		animation = "Train_Control",
		success = "Train_Success",
		zoneRadius = 21.4,
		color = Color3.fromHex("3FB8FF"),
		icon = "stat_control",
	},
	{
		id = "Train_guard",
		stat = "guard",
		displayName = "Duel défensif",
		description = "Arrêts face au lance-balles et tacles sur mannequins.",
		position = Vector3.new(176.79, 0, -589.29),
		yaw = 90,
		animation = "Train_Guard",
		success = "Train_Success",
		zoneRadius = 21.4,
		color = Color3.fromHex("8FA3FF"),
		icon = "stat_guard",
	},
	{
		id = "Train_speed",
		stat = "speed",
		displayName = "Sprints",
		description = "Échelle de rythme et sprints navette.",
		position = Vector3.new(-51.79, 0, -685.71),
		yaw = -90,
		animation = "Train_Speed",
		success = "Train_Success",
		zoneRadius = 21.4,
		color = Color3.fromHex("2EE6FF"),
		icon = "stat_speed",
	},
	{
		id = "Train_stamina",
		stat = "stamina",
		displayName = "Footing",
		description = "Tours de terrain avec pneu et montée des marches des gradins.",
		position = Vector3.new(98.21, 0, -441.07),
		yaw = -90,
		animation = "Train_Stamina",
		success = "Train_Success",
		zoneRadius = 21.4,
		color = Color3.fromHex("3FD67A"),
		icon = "stat_stamina",
	},
	{
		id = "Train_guts",
		stat = "guts",
		displayName = "Mental d'acier",
		description = "Esquive le barrage de ballons et encaisse au centre du cercle.",
		position = Vector3.new(0, 0, -589.29),
		yaw = 0,
		animation = "Train_Guts",
		success = "Train_Success",
		zoneRadius = 21.4,
		color = Color3.fromHex("FF3B4E"),
		icon = "stat_guts",
	},
}

local TrainingDrills = {}

TrainingDrills.MAP_NAME = "Tilleuls"
-- Repère de la pelouse des Tilleuls : `training.json` est exprimé dans le repère Blender de la carte
-- (pelouse centrée en (0, 0, −589,29) studs), pas dans le pivot du modèle importé. On s'ancre donc sur
-- la vraie pièce `Pitch_Grass` pour que les ateliers restent sur la pelouse même si la carte est déplacée.
TrainingDrills.PITCH_PART = "Pitch_Grass"
TrainingDrills.PITCH_CENTER_LOCAL = Vector3.new(0, 0, -589.29)
TrainingDrills.LIST = LIST
TrainingDrills.BY_ID = {} :: { [string]: Drill }
TrainingDrills.BY_STAT = {} :: { [PlayerStats.StatId]: Drill }

for _, drill in LIST do
	assert(TrainingDrills.BY_ID[drill.id] == nil, "Atelier en double : " .. drill.id)
	assert(UIImages.get(drill.icon), "Icône d'atelier inconnue : " .. drill.icon)
	TrainingDrills.BY_ID[drill.id] = drill
	TrainingDrills.BY_STAT[drill.stat] = drill
end

function TrainingDrills.get(id: unknown): Drill?
	return if type(id) == "string" then TrainingDrills.BY_ID[id] else nil
end

-- Position monde d'un atelier : origine Blender déduite de `Pitch_Grass` × position studs × yaw.
function TrainingDrills.worldCFrame(drill: Drill): CFrame?
	local map = workspace:FindFirstChild(TrainingDrills.MAP_NAME)
	local pitch = if map then map:FindFirstChild(TrainingDrills.PITCH_PART, true) else nil
	if not pitch or not pitch:IsA("BasePart") then
		return nil
	end
	local origin = Vector3.new(
		pitch.Position.X - TrainingDrills.PITCH_CENTER_LOCAL.X,
		pitch.Position.Y + pitch.Size.Y / 2 - TrainingDrills.PITCH_CENTER_LOCAL.Y,
		pitch.Position.Z - TrainingDrills.PITCH_CENTER_LOCAL.Z
	)
	return CFrame.new(origin) * CFrame.new(drill.position) * CFrame.Angles(0, math.rad(drill.yaw), 0)
end

return TrainingDrills
