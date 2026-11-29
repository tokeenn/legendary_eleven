--!strict
-- Notoriété du coach.
-- • notorietyLifetime : total gagné depuis le début, ne baisse jamais → détermine le palier.
-- • notoriety : solde dépensable pour recruter.

local Rarities = require(script.Parent.Rarities)

export type Tier = {
	id: string,
	displayName: string,
	min: number, -- notoriété cumulée requise
	maxRecruitRarity: Rarities.Rarity, -- rareté maximale recrutable à ce palier
}

local Notoriety = {}

Notoriety.TIERS = {
	{ id = "unknown", displayName = "Inconnu", min = 0, maxRecruitRarity = "Common" },
	{ id = "local", displayName = "Local", min = 100, maxRecruitRarity = "Rare" },
	{ id = "regional", displayName = "Régional", min = 500, maxRecruitRarity = "Epic" },
	{ id = "national", displayName = "National", min = 2500, maxRecruitRarity = "Legendary" },
	{ id = "world", displayName = "Mondial", min = 10000, maxRecruitRarity = "Legendary" },
	{ id = "legendary", displayName = "Légendaire", min = 50000, maxRecruitRarity = "Mythic" },
} :: { Tier }

-- Coût en notoriété pour recruter un joueur ciblé (le recrutement aléatoire reste séparé).
Notoriety.RECRUIT_COST = {
	Common = 10,
	Rare = 40,
	Epic = 150,
	Legendary = 600,
	Mythic = 2500,
	Secret = 10000,
} :: { [Rarities.Rarity]: number }

function Notoriety.getTier(lifetime: number): Tier
	local current = Notoriety.TIERS[1]
	for _, tier in Notoriety.TIERS do
		if lifetime >= tier.min then
			current = tier
		end
	end
	return current
end

-- Gain réel après application des bonus du coach.
function Notoriety.computeGain(base: number, multiplier: number): number
	return math.max(0, math.floor(base * multiplier + 0.5))
end

return Notoriety
