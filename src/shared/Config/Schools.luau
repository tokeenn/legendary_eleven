--!strict
-- Écoles du coach. L'école donne le nom du club, le niveau des installations, des bonus permanents,
-- les couleurs de l'interface et l'écusson du club.
-- Tout coach démarre dans l'école de départ ; le tirage d'école se débloque par l'histoire.

local Rarities = require(script.Parent.Rarities)
local Types = require(script.Parent.Parent.Types)

export type CrestShape = "shield" | "round" | "diamond" | "square"

export type Palette = {
	primary: Color3, -- bandeau, boutons d'école, notes : doit rester lisible sur le papier crème
	secondary: Color3, -- liseré, sous-titre, emblème : doit rester lisible sur `primary`
}

export type Crest = {
	shape: CrestShape,
	emblem: string, -- 1 à 2 caractères (initiales du club)
}

export type School = {
	id: string,
	displayName: string,
	clubName: string,
	rarity: Rarities.Rarity,
	description: string,
	facilityLevel: number, -- niveau de départ du centre d'entraînement (1–5)
	bonus: Types.Bonus,
	palette: Palette,
	crest: Crest,
	starter: boolean?, -- école de départ : hors tirage
}

local hex = Color3.fromHex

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

Schools.STARTER_ID = "tilleuls"

-- Le tirage d'école se débloque en battant cette équipe de l'histoire (id dans Config/Teams).
Schools.REROLL_UNLOCK_TEAM = "port_gris"

Schools.LIST = {
	-- Départ (hors tirage)
	{
		id = "tilleuls",
		displayName = "Collège des Tilleuls",
		clubName = "Underdog FC",
		rarity = "Common",
		description = "Trois joueurs, un terrain bosselé et beaucoup d'envie.",
		facilityLevel = 1,
		bonus = {},
		palette = { primary = hex("1E4FA3"), secondary = hex("FFC72C") },
		crest = { shape = "shield", emblem = "U" },
		starter = true,
	},
	-- Commun
	{
		id = "north_high",
		displayName = "Lycée du Quartier Nord",
		clubName = "Nord FC",
		rarity = "Common",
		description = "Un terrain en stabilisé et des filets troués.",
		facilityLevel = 1,
		bonus = {},
		palette = { primary = hex("3A4A5C"), secondary = hex("E8E2D0") },
		crest = { shape = "round", emblem = "N" },
	},
	{
		id = "docks_college",
		displayName = "Collège des Docks",
		clubName = "Docks United",
		rarity = "Common",
		description = "On s'entraîne entre deux conteneurs.",
		facilityLevel = 1,
		bonus = { stats = { tactics = 1 } },
		palette = { primary = hex("1F5E63"), secondary = hex("F28C28") },
		crest = { shape = "square", emblem = "DU" },
	},
	{
		id = "plains_agri",
		displayName = "Lycée Agricole des Plaines",
		clubName = "Les Tracteurs",
		rarity = "Common",
		description = "Des joueurs robustes, forgés aux travaux des champs.",
		facilityLevel = 1,
		bonus = { styleAffinity = { style = "Power", percent = 3 } },
		palette = { primary = hex("4E6B2A"), secondary = hex("F2C94C") },
		crest = { shape = "shield", emblem = "T" },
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
		palette = { primary = hex("7A1F2B"), secondary = hex("E8D9B0") },
		crest = { shape = "shield", emblem = "SA" },
	},
	{
		id = "riverside",
		displayName = "Collège Riverside",
		clubName = "Riverside Rovers",
		rarity = "Rare",
		description = "Un réseau d'anciens élèves qui finance le club.",
		facilityLevel = 2,
		bonus = { stats = { scouting = 2 }, incomeMultiplier = 1.1 },
		palette = { primary = hex("1B5E8C"), secondary = hex("9FD8E8") },
		crest = { shape = "round", emblem = "R" },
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
		palette = { primary = hex("2B2B2B"), secondary = hex("D7263D") },
		crest = { shape = "diamond", emblem = "K" },
	},
	{
		id = "horizon",
		displayName = "Lycée Sportif Horizon",
		clubName = "Horizon SC",
		rarity = "Epic",
		description = "Section sport-études et piste d'athlétisme.",
		facilityLevel = 3,
		bonus = { stats = { training = 4 }, incomeMultiplier = 1.25 },
		palette = { primary = hex("B4441A"), secondary = hex("FFE08A") },
		crest = { shape = "round", emblem = "H" },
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
		palette = { primary = hex("4B2A7B"), secondary = hex("E2B84A") },
		crest = { shape = "shield", emblem = "AR" },
	},
} :: { School }

Schools.BY_ID = {} :: { [string]: School }
-- Écoles obtenables par tirage (l'école de départ en est exclue).
Schools.ROLLABLE = {} :: { School }
for _, school in Schools.LIST do
	assert(Schools.BY_ID[school.id] == nil, "École en double : " .. school.id)
	assert(utf8.len(school.crest.emblem) ~= nil, "Emblème invalide : " .. school.id)
	Schools.BY_ID[school.id] = school
	if not school.starter then
		table.insert(Schools.ROLLABLE, school)
	end
end
assert(Schools.BY_ID[Schools.STARTER_ID], "École de départ inconnue : " .. Schools.STARTER_ID)

function Schools.get(id: string?): School?
	return if id then Schools.BY_ID[id] else nil
end

return Schools
