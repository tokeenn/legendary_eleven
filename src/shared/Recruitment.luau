--!strict
-- Règles du dossier de recrutement : coûts, taux effectifs selon le palier de réputation, note générale.

local Config = script.Parent.Config
local Rarities = require(Config.Rarities)
local Notoriety = require(Config.Notoriety)
local PlayerStats = require(Config.PlayerStats)
local Techniques = require(Config.Techniques)

type Rarity = Rarities.Rarity

local Recruitment = {}

Recruitment.COST_SINGLE = 500 -- Prestige
Recruitment.COST_MULTI = 2250 -- Prestige, 5 recrues (−10 %)
Recruitment.MULTI_COUNT = 5

-- Garantie : un Légendaire au plus tard au 100e recrutement (si le palier l'autorise).
Recruitment.PITY = { threshold = 100, minRarity = "Legendary" :: Rarity }

local function rank(rarity: Rarity): number
	return table.find(Rarities.ORDER, rarity) :: number
end

-- Taux affichés et utilisés : les raretés au-dessus du palier sont reversées sur la rareté maximale.
function Recruitment.effectiveRates(maxRarity: Rarity): { [Rarity]: number }
	local rates: { [Rarity]: number } = {}
	local overflow = 0
	for _, rarity in Rarities.ORDER do
		local rate = Rarities.INFO[rarity].standardRate
		if rank(rarity) > rank(maxRarity) then
			overflow += rate
			rates[rarity] = 0
		else
			rates[rarity] = rate
		end
	end
	rates[maxRarity] += overflow
	return rates
end

function Recruitment.maxRarityFor(notorietyLifetime: number): Rarity
	return Notoriety.getTier(notorietyLifetime).maxRecruitRarity
end

-- La garantie ne s'applique que si le palier permet d'obtenir sa rareté.
function Recruitment.pityFor(maxRarity: Rarity)
	return if rank(maxRarity) >= rank(Recruitment.PITY.minRarity) then Recruitment.PITY else nil
end

-- Note générale (1–99) d'après les stats clés du poste.
local WEIGHTS: { [Techniques.Role]: { [PlayerStats.StatId]: number } } = {
	GK = { guard = 0.5, body = 0.3, guts = 0.2 },
	DF = { guard = 0.45, body = 0.35, speed = 0.2 },
	MF = { control = 0.45, speed = 0.3, stamina = 0.25 },
	FW = { kick = 0.5, speed = 0.3, control = 0.2 },
}

function Recruitment.overall(stats: PlayerStats.StatBlock, role: Techniques.Role): number
	local value = 0
	for stat, weight in WEIGHTS[role] do
		value += stats[stat] * weight
	end
	return math.clamp(math.floor(value * 1.6 + 8 + 0.5), 1, 99)
end

Recruitment.ROLE_NAME = {
	GK = "GARDIEN",
	DF = "DÉFENSEUR",
	MF = "MILIEU",
	FW = "ATTAQUANT",
} :: { [Techniques.Role]: string }

return Recruitment
