--!strict
-- TRAIN-001 : les 7 ateliers d'entraînement de la pelouse des Tilleuls.
-- Source : assets/blender/training/export/training.json (positions en studs, repère Roblox Y haut,
-- mêmes coordonnées que la carte des Tilleuls importée, origine Blender (0,0,0)).
-- La montée de stat (trained[stat]) n'est volontairement PAS branchée ici : elle attend le feu vert du créateur.
-- Déblocage progressif (créateur, 2026-12-08, MSG-014-CODE) : les 7 ateliers n'existent pas avant la demi-finale
-- (UNLOCK_QUEST terminée). La quête AUTO_QUEST demande de réussir le mini-jeu de chaque atelier (score cible) ; une fois
-- sa récompense réclamée, l'entraînement automatique (séances, TrainingService) s'ouvre.
-- Mini-jeu d'atelier : un seul geste (taper au bon moment), moins de 20 s, sans hasard ni PV qui font échouer. Le rythme
-- (instants des cibles) est fixe, dans les données ; le client envoie seulement les instants de ses taps et le SERVEUR
-- recalcule le score (TrainingDrills.score).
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
	-- Mini-jeu : instants (s, depuis le départ) auxquels il faut taper ; fixes, sans hasard.
	rhythm: { number },
	targetScore: number, -- score minimal (sur 3 points par cible) pour valider l'atelier en quête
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
		rhythm = { 2.0, 3.5, 5.0, 6.5, 8.0, 9.5, 11.0, 12.5 },
		targetScore = 16,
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
		rhythm = { 2.0, 3.8, 5.6, 7.4, 9.2, 11.0, 12.8, 14.6 },
		targetScore = 15,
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
		rhythm = { 2.0, 3.2, 5.0, 6.2, 8.0, 9.2, 11.0, 12.2 },
		targetScore = 16,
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
		rhythm = { 2.0, 2.9, 4.8, 5.7, 7.6, 8.5, 10.4, 11.3 },
		targetScore = 15,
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
		rhythm = { 2.0, 3.1, 4.2, 5.3, 6.4, 7.5, 8.6, 9.7 },
		targetScore = 15,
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
		rhythm = { 2.0, 3.6, 5.1, 6.5, 7.8, 9.0, 10.1, 11.1 },
		targetScore = 16,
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
		rhythm = { 2.0, 3.5, 5.0, 6.5, 9.0, 10.5, 12.0, 13.5 },
		targetScore = 16,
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

-- Déblocage (voir en-tête). Quêtes de Config/Quests.
TrainingDrills.UNLOCK_QUEST = "p1_c5_brumenoire" -- terminée : les ateliers apparaissent sur la pelouse
TrainingDrills.AUTO_QUEST = "p1_c5b_ateliers" -- réclamée : l'entraînement automatique (séances) s'ouvre

-- Réglages du mini-jeu : fenêtres de tap (s, de part et d'autre de la cible) et points marqués.
TrainingDrills.GAME = {
	approach = 1.0, -- s pendant lesquelles une cible est annoncée avant son instant
	perfectWindow = 0.09,
	goodWindow = 0.18,
	okWindow = 0.30,
	perfectPoints = 3,
	goodPoints = 2,
	okPoints = 1,
	tail = 1.0, -- s après la dernière cible avant la fin
	maxExtraTaps = 4, -- taps tolérés au-delà du nombre de cibles (le serveur refuse au-delà)
	submitSlack = 25, -- s : délai maximal entre le départ et le rendu du score (serveur)
}
TrainingDrills.BY_ID = {} :: { [string]: Drill }
TrainingDrills.BY_STAT = {} :: { [PlayerStats.StatId]: Drill }

for _, drill in LIST do
	assert(TrainingDrills.BY_ID[drill.id] == nil, "Atelier en double : " .. drill.id)
	assert(UIImages.get(drill.icon), "Icône d'atelier inconnue : " .. drill.icon)
	TrainingDrills.BY_ID[drill.id] = drill
	TrainingDrills.BY_STAT[drill.stat] = drill
end

-- Les 7 ateliers sont-ils ouverts ? `done` = PlayerData.questLog.done.
function TrainingDrills.ateliersOpen(done: { [string]: boolean }): boolean
	return done[TrainingDrills.UNLOCK_QUEST] == true
end

-- L'entraînement automatique est-il ouvert ? `claimed` = PlayerData.questLog.claimed.
function TrainingDrills.autoOpen(claimed: { [string]: boolean }): boolean
	return claimed[TrainingDrills.AUTO_QUEST] == true
end

-- Durée du mini-jeu d'un atelier (s), toujours bien en dessous de 20.
function TrainingDrills.duration(drill: Drill): number
	return (drill.rhythm[#drill.rhythm] or 0) + TrainingDrills.GAME.tail
end

function TrainingDrills.maxScore(drill: Drill): number
	return #drill.rhythm * TrainingDrills.GAME.perfectPoints
end

-- Recalcule le score d'un atelier à partir des instants de tap (s depuis le départ). Chaque tap valide la cible
-- libre la plus proche dans la fenêtre « ok » ; une cible ne compte qu'une fois. Renvoie le score et les points par
-- cible (0 = ratée). Fonction pure : le serveur est seul juge, le client s'en sert pour l'affichage.
function TrainingDrills.score(drill: Drill, taps: { number }): (number, { number })
	local game = TrainingDrills.GAME
	local sorted = table.clone(taps)
	table.sort(sorted)
	local points: { number } = table.create(#drill.rhythm, 0)
	local taken: { boolean } = table.create(#drill.rhythm, false)
	local total = 0
	for _, tap in sorted do
		local bestIndex = 0
		local bestDelta = game.okWindow
		for index, beat in drill.rhythm do
			local delta = math.abs(tap - beat)
			if not taken[index] and delta <= bestDelta then
				bestDelta = delta
				bestIndex = index
			end
		end
		if bestIndex > 0 then
			taken[bestIndex] = true
			local gained = if bestDelta <= game.perfectWindow
				then game.perfectPoints
				elseif bestDelta <= game.goodWindow then game.goodPoints
				else game.okPoints
			points[bestIndex] = gained
			total += gained
		end
	end
	return total, points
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
