--!strict
-- Noms de famille tirables par le coach (lignée).
-- Noms de famille seuls : pas de prénoms, designs ni descriptions renvoyant à des personnages.

local Rarities = require(script.Parent.Rarities)
local Types = require(script.Parent.Parent.Types)

export type Surname = {
	id: string,
	displayName: string,
	rarity: Rarities.Rarity,
	perk: string, -- texte affiché au joueur (recalculé depuis la rareté, voir RARITY_BONUS)
	bonus: Types.Bonus,
}

local Surnames = {}

Surnames.RATES = {
	Common = 60,
	Rare = 27,
	Epic = 9.5,
	Legendary = 3,
	Mythic = 0.5,
}

-- Garantie : un nom Légendaire ou mieux au plus tard au 50e tirage sans en obtenir.
Surnames.PITY = { threshold = 50, minRarity = "Legendary" :: Rarities.Rarity }

local function common(name: string, stat: "tactics" | "training" | "scouting" | "charisma"): Surname
	local stats: Types.PartialStats = {
		tactics = if stat == "tactics" then 1 else nil,
		training = if stat == "training" then 1 else nil,
		scouting = if stat == "scouting" then 1 else nil,
		charisma = if stat == "charisma" then 1 else nil,
	}
	return {
		id = string.lower(name),
		displayName = name,
		rarity = "Common",
		perk = "+1 à une stat de coach.",
		bonus = { stats = stats },
	}
end

Surnames.LIST = {
	-- Commun
	common("Martin", "charisma"),
	common("Durand", "training"),
	common("Silva", "tactics"),
	common("Tanaka", "training"),
	common("Müller", "tactics"),
	common("Rossi", "charisma"),
	common("Kim", "scouting"),
	common("Dubois", "scouting"),
	common("Smith", "training"),
	common("Nakamura", "tactics"),
	-- Rare
	{
		id = "fischer",
		displayName = "Fischer",
		rarity = "Rare",
		perk = "Recrutement +4, notoriété ×1,1.",
		bonus = { stats = { scouting = 4 }, notorietyMultiplier = 1.1 },
	},
	{
		id = "moreau",
		displayName = "Moreau",
		rarity = "Rare",
		perk = "Entraînement +3.",
		bonus = { stats = { training = 3 } },
	},
	{
		id = "castillo",
		displayName = "Castillo",
		rarity = "Rare",
		perk = "Charisme +3.",
		bonus = { stats = { charisma = 3 } },
	},
	{
		id = "okafor",
		displayName = "Okafor",
		rarity = "Rare",
		perk = "Tactique +3.",
		bonus = { stats = { tactics = 3 } },
	},
	{
		id = "takeda",
		displayName = "Takeda",
		rarity = "Rare",
		perk = "Recrutement +3.",
		bonus = { stats = { scouting = 3 } },
	},
	-- Épique
	{
		id = "kurogane",
		displayName = "Kurogane",
		rarity = "Epic",
		perk = "Tactique +6, style Puissance +5 %.",
		bonus = { stats = { tactics = 6 }, styleAffinity = { style = "Power", percent = 5 } },
	},
	{
		id = "valmont",
		displayName = "Valmont",
		rarity = "Epic",
		perk = "Charisme +6, notoriété ×1,15.",
		bonus = { stats = { charisma = 6 }, notorietyMultiplier = 1.15 },
	},
	{
		id = "asakura",
		displayName = "Asakura",
		rarity = "Epic",
		perk = "Entraînement +6, style Vitesse +5 %.",
		bonus = { stats = { training = 6 }, styleAffinity = { style = "Speed", percent = 5 } },
	},
	-- Légendaire
	{
		id = "dark",
		displayName = "Dark",
		rarity = "Legendary",
		perk = "Tactique +12, style Mental +10 %, super tactiques −20 % de MP.",
		bonus = {
			stats = { tactics = 12 },
			styleAffinity = { style = "Mind", percent = 10 },
			tacticCostMultiplier = 0.8,
		},
	},
	{
		id = "shirogane",
		displayName = "Shirogane",
		rarity = "Legendary",
		perk = "Recrutement +10, Entraînement +5.",
		bonus = { stats = { scouting = 10, training = 5 } },
	},
	-- Mythique
	{
		id = "evans",
		displayName = "Evans",
		rarity = "Mythic",
		perk = "Charisme +10, Entraînement +6, techniques de gardien +15 %, notoriété ×1,3.",
		bonus = {
			stats = { charisma = 10, training = 6 },
			roleAffinity = { role = "GK", percent = 15 },
			notorietyMultiplier = 1.3,
		},
	},
} :: { Surname }

-- PROGRESSION.md § 5 (DEV-005) : le coach n'a que deux bonus, donnés par la rareté de son nom.
-- Les bonus écrits plus haut (stats, styles, MP…) sont historiques et remplacés ici ; les raretés ne changent pas.
Surnames.RARITY_BONUS = {
	Common = { trainingYield = 0.05, notorietyMultiplier = 1.00 },
	Rare = { trainingYield = 0.10, notorietyMultiplier = 1.05 },
	Epic = { trainingYield = 0.15, notorietyMultiplier = 1.10 },
	Legendary = { trainingYield = 0.20, notorietyMultiplier = 1.20 },
	Mythic = { trainingYield = 0.30, notorietyMultiplier = 1.30 },
} :: { [Rarities.Rarity]: { trainingYield: number, notorietyMultiplier: number } }

local function perkText(trainingYield: number, notorietyMultiplier: number): string
	local notoriety = ("%.2f"):format(notorietyMultiplier):gsub("%.", ",")
	return ("Entraînement +%d %% · Notoriété ×%s"):format(
		math.floor(trainingYield * 100 + 0.5),
		notoriety
	)
end

for _, surname in Surnames.LIST do
	local rule = Surnames.RARITY_BONUS[surname.rarity]
	surname.bonus = { trainingYield = rule.trainingYield, notorietyMultiplier = rule.notorietyMultiplier }
	surname.perk = perkText(rule.trainingYield, rule.notorietyMultiplier)
end

Surnames.BY_ID = {} :: { [string]: Surname }
for _, surname in Surnames.LIST do
	assert(Surnames.BY_ID[surname.id] == nil, "Nom en double : " .. surname.id)
	Surnames.BY_ID[surname.id] = surname
end

function Surnames.get(id: string?): Surname?
	return if id then Surnames.BY_ID[id] else nil
end

return Surnames
