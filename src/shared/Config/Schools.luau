--!strict
-- Écoles tirables par le coach. L'école donne le nom du club, le niveau des installations
-- et des bonus permanents.

local Rarities = require(script.Parent.Rarities)
local Types = require(script.Parent.Parent.Types)

export type School = {
	id: string,
	displayName: string,
	clubName: string,
	rarity: Rarities.Rarity,
	description: string,
	facilityLevel: number, -- niveau de départ du centre d'entraînement (1–5)
	bonus: Types.Bonus,
}

local Schools = {}

Schools.RATES = {
	Common = 60,
	Rare = 27,
	Epic = 10,
	Legendary = 3,
	Mythic = 0,
}

-- Garantie : une école Épique ou mieux au plus tard au 30e tirage sans en obtenir.
Schools.PITY = { threshold = 30, minRarity = "Epic" :: Rarities.Rarity }

Schools.LIST = {
	-- Commun
	{
		id = "north_high",
		displayName = "Lycée du Quartier Nord",
		clubName = "Nord FC",
		rarity = "Common",
		description = "Un terrain en stabilisé et des filets troués.",
		facilityLevel = 1,
		bonus = {},
	},
	{
		id = "docks_college",
		displayName = "Collège des Docks",
		clubName = "Docks United",
		rarity = "Common",
		description = "On s'entraîne entre deux conteneurs.",
		facilityLevel = 1,
		bonus = { stats = { tactics = 1 } },
	},
	{
		id = "plains_agri",
		displayName = "Lycée Agricole des Plaines",
		clubName = "Les Tracteurs",
		rarity = "Common",
		description = "Des joueurs robustes, forgés aux travaux des champs.",
		facilityLevel = 1,
		bonus = { styleAffinity = { style = "Power", percent = 3 } },
	},
	-- Rare
	{
		id = "saint_aubin",
		displayName = "Lycée Saint-Aubin",
		clubName = "Saint-Aubin AC",
		rarity = "Rare",
		description = "Un vrai gymnase et un coach adjoint motivé.",
		facilityLevel = 2,
		bonus = { stats = { training = 2 } },
	},
	{
		id = "riverside",
		displayName = "Collège Riverside",
		clubName = "Riverside Rovers",
		rarity = "Rare",
		description = "Un réseau d'anciens élèves qui finance le club.",
		facilityLevel = 2,
		bonus = { stats = { scouting = 2 }, incomeMultiplier = 1.1 },
	},
	-- Épique
	{
		id = "koryu",
		displayName = "Académie Kōryū",
		clubName = "Kōryū Dragons",
		rarity = "Epic",
		description = "Une académie où la tactique est enseignée comme un art martial.",
		facilityLevel = 3,
		bonus = { stats = { tactics = 4 }, styleAffinity = { style = "Technique", percent = 5 } },
	},
	{
		id = "horizon",
		displayName = "Lycée Sportif Horizon",
		clubName = "Horizon SC",
		rarity = "Epic",
		description = "Section sport-études et piste d'athlétisme.",
		facilityLevel = 3,
		bonus = { stats = { training = 4 }, incomeMultiplier = 1.25 },
	},
	-- Légendaire
	{
		id = "aurore_royale",
		displayName = "Institut Aurore Royale",
		clubName = "Aurore Royale",
		rarity = "Legendary",
		description = "Stade privé, mécènes et liste d'attente de recrues.",
		facilityLevel = 4,
		bonus = {
			stats = { charisma = 4, scouting = 4 },
			incomeMultiplier = 1.5,
			notorietyMultiplier = 1.2,
		},
	},
} :: { School }

Schools.BY_ID = {} :: { [string]: School }
for _, school in Schools.LIST do
	assert(Schools.BY_ID[school.id] == nil, "École en double : " .. school.id)
	Schools.BY_ID[school.id] = school
end

function Schools.get(id: string?): School?
	return if id then Schools.BY_ID[id] else nil
end

return Schools
