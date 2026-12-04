--!strict
-- Équipes de l'arc 1 (Tournoi régional). Contenu 100 % original (voir docs/context/PROPRIETE_INTELLECTUELLE.md).

local Styles = require(script.Parent.Styles)
local Rarities = require(script.Parent.Rarities)

export type Team = {
	id: string,
	displayName: string,
	theme: string,
	styles: { Styles.Style }, -- style(s) dominant(s) ; vide = équipe du joueur
	rarity: Rarities.Rarity, -- rareté des joueurs adverses (même formule que les joueurs du coach)
	order: number, -- position dans l'arc
	level: number, -- niveau des joueurs adverses
	-- Fourchette de niveau d'équipe (moyenne des titulaires) : l'histoire avance avec ton équipe — il faut au moins
	-- levelMin pour affronter cette équipe (règle du créateur, 2026-12-01).
	levelMin: number?,
	levelMax: number?,
	isBoss: boolean,
	crest: string?, -- clé UIImages de l'écusson (crest_<id>), nil = pas encore livré
}

local list: { Team } = {
	{
		id = "underdog_fc",
		rarity = "Common",
		displayName = "Underdog FC",
		theme = "Ton équipe : 3 joueurs et un terrain pourri.",
		styles = {},
		order = 0,
		level = 1,
		isBoss = false,
		crest = "crest_underdog_fc",
	},
	{
		id = "port_gris",
		rarity = "Common",
		displayName = "Les Mouettes de Port-Gris",
		theme = "Fils de pêcheurs, costauds et brouillons.",
		styles = { "Power" },
		order = 1,
		level = 2,
		levelMin = 1,
		levelMax = 3,
		isBoss = false,
		crest = "crest_port_gris",
	},
	{
		id = "sakura",
		rarity = "Rare",
		displayName = "Collège Sakura",
		theme = "Club de kendo reconverti, très discipliné.",
		styles = { "Technique" },
		order = 2,
		level = 5,
		levelMin = 4,
		levelMax = 6,
		isBoss = false,
		crest = "crest_sakura",
	},
	{
		id = "ranch_tornado",
		rarity = "Rare",
		displayName = "Ranch Tornado",
		theme = "Cowboys ultra rapides.",
		styles = { "Speed" },
		order = 3,
		level = 9,
		levelMin = 7,
		levelMax = 10,
		isBoss = false,
		crest = "crest_ranch_tornado",
	},
	{
		id = "neon_academy",
		rarity = "Rare",
		displayName = "Académie Néon",
		theme = "Anciens esportifs qui lisent tes actions.",
		styles = { "Mind" },
		order = 4,
		level = 13,
		levelMin = 11,
		levelMax = 14,
		isBoss = false,
		crest = "crest_neon_academy",
	},
	{
		id = "brumenoire",
		rarity = "Epic",
		displayName = "Les Corbeaux de Brumenoire",
		theme = "Équipe gothique : brouillard et feintes.",
		styles = { "Mind" },
		order = 5,
		level = 17,
		levelMin = 15,
		levelMax = 19,
		isBoss = false,
		crest = "crest_brumenoire",
	},
	{
		id = "olympe",
		rarity = "Epic",
		displayName = "Institut Olympe",
		theme = "Le rival : école de riches, coach manipulateur.",
		styles = { "Technique", "Power" },
		order = 6,
		level = 22,
		levelMin = 20,
		levelMax = 25,
		isBoss = false,
		crest = "crest_olympe",
	},
	{
		id = "chronos_club",
		rarity = "Legendary",
		displayName = "Chronos Club",
		theme = "Une équipe venue de nulle part, aux joueurs aux noms historiques.",
		styles = { "Power", "Technique", "Speed", "Mind" },
		order = 7,
		level = 28,
		levelMin = 26,
		levelMax = 30,
		isBoss = true,
		crest = "crest_chronos_club",
	},
}

local Teams = {}

Teams.ARC_1 = list

Teams.BY_ID = {} :: { [string]: Team }
for _, team in list do
	assert(Teams.BY_ID[team.id] == nil, "Équipe en double : " .. team.id)
	Teams.BY_ID[team.id] = team
end

function Teams.get(id: string): Team?
	return Teams.BY_ID[id]
end

return Teams
