--!strict
-- Catalogue des joueurs recrutables. Contenu 100 % original (voir docs/context/PROPRIETE_INTELLECTUELLE.md).

local Rarities = require(script.Parent.Rarities)
local Styles = require(script.Parent.Styles)
local Techniques = require(script.Parent.Techniques)
local PlayerStats = require(script.Parent.PlayerStats)
local Countries = require(script.Parent.Countries)

export type PlayerDef = {
	id: string,
	country: string, -- id dans Countries (1re étape de la révélation)
	displayName: string,
	role: Techniques.Role,
	style: Styles.Style,
	rarity: Rarities.Rarity,
	origin: string, -- école / club d'origine (indice de la révélation)
	base: PlayerStats.StatBlock, -- stats au niveau 1
	learnset: { { level: number, technique: string } },
	starter: boolean?, -- donné au premier lancement
}

-- Stats de base au niveau 1 : plancher par rareté + profil du poste.
local RARITY_FLOOR: { [Rarities.Rarity]: number } = {
	Common = 12,
	Rare = 18,
	Epic = 24,
	Legendary = 30,
	Mythic = 36,
	Secret = 42,
}

local ROLE_PROFILE: { [Techniques.Role]: PlayerStats.StatBlock } = {
	GK = { kick = 1, body = 6, control = 2, guard = 9, speed = 2, stamina = 4, guts = 6 },
	DF = { kick = 2, body = 7, control = 3, guard = 8, speed = 4, stamina = 5, guts = 4 },
	MF = { kick = 4, body = 3, control = 8, guard = 3, speed = 6, stamina = 7, guts = 3 },
	FW = { kick = 9, body = 4, control = 5, guard = 1, speed = 6, stamina = 3, guts = 5 },
}

local function make(
	id: string,
	name: string,
	role: Techniques.Role,
	style: Styles.Style,
	rarity: Rarities.Rarity,
	origin: string,
	learnset: { { level: number, technique: string } },
	starter: boolean?
): PlayerDef
	local floor = RARITY_FLOOR[rarity]
	local profile = ROLE_PROFILE[role]
	local base = {} :: PlayerStats.StatBlock
	for _, stat in PlayerStats.ORDER do
		base[stat] = floor + profile[stat]
	end
	return {
		id = id,
		country = "", -- renseigné depuis NATIONALITY ci-dessous
		displayName = name,
		role = role,
		style = style,
		rarity = rarity,
		origin = origin,
		base = base,
		learnset = learnset,
		starter = starter,
	}
end

local L = function(level: number, technique: string)
	return { level = level, technique = technique }
end

local PlayerCatalog = {}

PlayerCatalog.LIST = {
	-- Fondateurs d'Underdog FC (donnés au départ)
	make(
		"kaito_brasier",
		"Kaito Brasier",
		"GK",
		"Mind",
		"Rare",
		"Underdog FC",
		{ L(1, "sunrise_wall"), L(12, "titan_palm") },
		true
	),
	make("ren_aiza", "Ren Aiza", "FW", "Technique", "Rare", "Club disparu", { L(1, "winter_blade") }, true),
	make(
		"milo_okonkwo",
		"Milo « Turbo » Okonkwo",
		"MF",
		"Speed",
		"Rare",
		"Underdog FC",
		{ L(1, "beat_drop") },
		true
	),

	-- Commun
	make(
		"theo_marchal",
		"Théo Marchal",
		"GK",
		"Power",
		"Common",
		"Collège des Docks",
		{ L(15, "titan_palm") }
	),
	make(
		"yanis_ferreira",
		"Yanis Ferreira",
		"DF",
		"Power",
		"Common",
		"Les Mouettes de Port-Gris",
		{ L(10, "iron_rise") }
	),
	make("lucas_perrin", "Lucas Perrin", "DF", "Mind", "Common", "Lycée du Quartier Nord", {}),
	make("kenta_mori", "Kenta Mori", "MF", "Technique", "Common", "Collège Sakura", { L(14, "beat_drop") }),
	make("hugo_lemaire", "Hugo Lemaire", "MF", "Speed", "Common", "Lycée Agricole des Plaines", {}),
	make(
		"rayan_benali",
		"Rayan Benali",
		"FW",
		"Speed",
		"Common",
		"Lycée du Quartier Nord",
		{ L(12, "blazing_cyclone") }
	),
	make(
		"sam_okoro",
		"Sam Okoro",
		"FW",
		"Power",
		"Common",
		"Collège des Docks",
		{ L(10, "blazing_cyclone") }
	),
	make("jules_caron", "Jules Caron", "DF", "Speed", "Common", "Collège Riverside", {}),

	-- Rare
	make("dakota_reyes", "Dakota Reyes", "FW", "Speed", "Rare", "Ranch Tornado", { L(1, "blazing_cyclone") }),
	make("aiko_hoshino", "Aiko Hoshino", "MF", "Technique", "Rare", "Collège Sakura", { L(1, "beat_drop") }),
	make("elias_brandt", "Elias Brandt", "DF", "Power", "Rare", "Institut Olympe", { L(1, "iron_rise") }),
	make("nina_volkova", "Nina Volkova", "MF", "Mind", "Rare", "Académie Néon", {}),

	-- Épique
	make(
		"silas_corvin",
		"Silas Corvin",
		"FW",
		"Mind",
		"Epic",
		"Les Corbeaux de Brumenoire",
		{ L(1, "winter_blade") }
	),
	make(
		"mateo_duval",
		"Mateo Duval",
		"DF",
		"Power",
		"Epic",
		"Les Mouettes de Port-Gris",
		{ L(1, "iron_rise") }
	),
	make(
		"lena_kurosawa",
		"Lena Kurosawa",
		"GK",
		"Technique",
		"Epic",
		"Collège Sakura",
		{ L(1, "titan_palm") }
	),
	make("jax_calloway", "Jax Calloway", "FW", "Speed", "Epic", "Ranch Tornado", { L(1, "blazing_cyclone") }),

	-- Légendaire
	make(
		"aurelien_saint_clair",
		"Aurélien de Saint-Clair",
		"MF",
		"Technique",
		"Legendary",
		"Institut Olympe",
		{ L(1, "beat_drop") }
	),
	make("zero", "Zéro", "MF", "Mind", "Legendary", "Académie Néon", { L(1, "beat_drop") }),
	make(
		"raven_ashford",
		"Raven Ashford",
		"GK",
		"Mind",
		"Legendary",
		"Les Corbeaux de Brumenoire",
		{ L(1, "sunrise_wall") }
	),

	-- Mythique (packs Académie d'élite et Tournoi)
	make(
		"orion_valmont",
		"Orion Valmont",
		"FW",
		"Power",
		"Mythic",
		"Institut Olympe",
		{ L(1, "blazing_cyclone"), L(1, "winter_blade") }
	),
	make(
		"ayame_tsukishiro",
		"Ayame Tsukishiro",
		"MF",
		"Technique",
		"Mythic",
		"Académie Néon",
		{ L(1, "beat_drop") }
	),

	-- Secret (pack du Tournoi uniquement)
	make(
		"nox",
		"Nox",
		"FW",
		"Mind",
		"Secret",
		"Club disparu",
		{ L(1, "winter_blade"), L(1, "blazing_cyclone") }
	),
	make(
		"aria_solenne",
		"Aria Solenne",
		"GK",
		"Mind",
		"Secret",
		"Les Corbeaux de Brumenoire",
		{ L(1, "sunrise_wall"), L(1, "titan_palm") }
	),
} :: { PlayerDef }

-- Nationalité de chaque joueur (obligatoire).
local NATIONALITY: { [string]: string } = {
	kaito_brasier = "jp",
	ren_aiza = "jp",
	milo_okonkwo = "ng",
	theo_marchal = "fr",
	yanis_ferreira = "pt",
	lucas_perrin = "fr",
	kenta_mori = "jp",
	hugo_lemaire = "fr",
	rayan_benali = "fr",
	sam_okoro = "ng",
	jules_caron = "fr",
	dakota_reyes = "mx",
	aiko_hoshino = "jp",
	elias_brandt = "de",
	nina_volkova = "ua",
	silas_corvin = "ro",
	mateo_duval = "es",
	lena_kurosawa = "jp",
	jax_calloway = "ie",
	aurelien_saint_clair = "fr",
	zero = "unknown",
	raven_ashford = "gb_eng",
	orion_valmont = "fr",
	ayame_tsukishiro = "jp",
	nox = "unknown",
	aria_solenne = "fr",
}

PlayerCatalog.BY_ID = {} :: { [string]: PlayerDef }
for _, def in PlayerCatalog.LIST do
	assert(PlayerCatalog.BY_ID[def.id] == nil, "Joueur en double : " .. def.id)
	local country = NATIONALITY[def.id]
	assert(Countries.get(country), ("Nationalité manquante ou inconnue pour %s"):format(def.id))
	def.country = country
	PlayerCatalog.BY_ID[def.id] = def
	for _, entry in def.learnset do
		assert(
			Techniques.get(entry.technique),
			("Technique inconnue %s pour %s"):format(entry.technique, def.id)
		)
	end
end

for id in NATIONALITY do
	assert(PlayerCatalog.BY_ID[id], "Nationalité pour un joueur inexistant : " .. id)
end

function PlayerCatalog.get(id: string?): PlayerDef?
	return if id then PlayerCatalog.BY_ID[id] else nil
end

-- Joueurs tirables dans le dossier standard (hors fondateurs).
function PlayerCatalog.recruitable(): { PlayerDef }
	local result = {}
	for _, def in PlayerCatalog.LIST do
		if not def.starter then
			table.insert(result, def)
		end
	end
	return result
end

return PlayerCatalog
