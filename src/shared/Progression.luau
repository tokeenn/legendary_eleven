--!strict
-- Niveaux, XP et calcul des stats effectives d'un joueur.

local Config = script.Parent.Config
local Rarities = require(Config.Rarities)
local PlayerStats = require(Config.PlayerStats)
local Techniques = require(Config.Techniques)
local Training = require(Config.Training)

type StatBlock = PlayerStats.StatBlock

local Progression = {}

-- XP nécessaire pour passer du niveau `level` au suivant.
function Progression.xpToNext(level: number): number
	if level >= PlayerStats.MAX_LEVEL then
		return math.huge
	end
	return math.floor(25 * level ^ 1.55) + 25
end

-- Niveau maximum d'un joueur selon sa rareté (docs/design/PROGRESSION.md § 1.1).
function Progression.maxLevel(rarity: Rarities.Rarity): number
	return math.min(Rarities.INFO[rarity].maxLevel, PlayerStats.MAX_LEVEL)
end

-- Ajoute de l'XP ; renvoie le nouveau niveau et l'XP restante dans ce niveau.
-- `cap` = niveau maximum (rareté) ; au plafond, l'XP en trop est perdue.
function Progression.addXP(level: number, xp: number, gained: number, cap: number?): (number, number)
	local limit = math.min(cap or PlayerStats.MAX_LEVEL, PlayerStats.MAX_LEVEL)
	xp += math.max(0, gained)
	while level < limit and xp >= Progression.xpToNext(level) do
		xp -= Progression.xpToNext(level)
		level += 1
	end
	if level >= limit then
		level = limit
		xp = 0
	end
	return level, xp
end

-- XP encore nécessaire pour atteindre le plafond `cap` depuis (level, xp).
function Progression.xpToCap(level: number, xp: number, cap: number): number
	local total = 0
	for l = level, cap - 1 do
		total += Progression.xpToNext(l)
	end
	return math.max(0, total - xp)
end

local function zero(): StatBlock
	return { kick = 0, body = 0, control = 0, guard = 0, speed = 0, stamina = 0, guts = 0 }
end

-- Stats effectives. Avec `cap` (DATA-002, plafond niveau 99 du personnage) : la valeur de niveau monte
-- linéairement de `base` (niveau 1) à 75 % du plafond au niveau max de la rareté ; `trained` ajoute les points
-- d'entraînement, puis la stat est bornée par `cap`. Sans `cap` : ancienne courbe (base + croissance × niveau).
-- `equipment` reste accepté pour compatibilité (remplacé par les titres).
function Progression.computeStats(
	base: StatBlock,
	role: Techniques.Role,
	rarity: Rarities.Rarity,
	level: number,
	trained: StatBlock?,
	equipment: { { [PlayerStats.StatId]: number } }?,
	cap: StatBlock?
): StatBlock
	local growth = PlayerStats.GROWTH_BY_ROLE[role]
	local rarityGrowth = Rarities.INFO[rarity].growth
	local maxLevel = Progression.maxLevel(rarity)
	local levelFraction = if maxLevel > 1 then math.clamp((level - 1) / (maxLevel - 1), 0, 1) else 1
	local result = zero()
	for _, stat in PlayerStats.ORDER do
		local value
		if cap and cap[stat] then
			value = base[stat] + (cap[stat] * 0.75 - base[stat]) * levelFraction
		else
			value = base[stat] + growth[stat] * rarityGrowth * (level - 1)
		end
		if trained then
			value += trained[stat] or 0
		end
		if equipment then
			for _, bonus in equipment do
				value += bonus[stat] or 0
			end
		end
		if cap and cap[stat] then
			value = math.min(value, cap[stat])
		end
		result[stat] = math.floor(value)
	end
	return result
end

-- Points d'entraînement encore disponibles pour ce joueur.
function Progression.remainingTrainingPoints(rarity: Rarities.Rarity, trained: StatBlock): number
	local used = 0
	for _, stat in PlayerStats.ORDER do
		used += trained[stat]
	end
	return math.max(0, Rarities.INFO[rarity].trainingCap - used)
end

export type TrainingModifiers = {
	facilityLevel: number,
	coachTraining: number, -- stat coach « Entraînement »
	coachTimeMultiplier: number, -- bonus de lignée
	passTimeMultiplier: number, -- gamepass Entraînement Express
	xpMultiplier: number, -- gamepass + boosts temporaires
}

-- Durée réelle et XP réelle d'une séance.
function Progression.trainingResult(session: Training.Session, mods: TrainingModifiers): (number, number)
	local duration =
		math.max(30, math.floor(session.duration * mods.coachTimeMultiplier * mods.passTimeMultiplier))
	local xp = math.floor(
		session.xp
			* Training.facilityMultiplier(mods.facilityLevel)
			* Training.coachMultiplier(mods.coachTraining)
			* mods.xpMultiplier
	)
	return duration, xp
end

return Progression
