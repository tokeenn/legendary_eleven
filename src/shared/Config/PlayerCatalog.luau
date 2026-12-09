--!strict
-- Catalogue des joueurs recrutables. Contenu 100 % original (voir docs/context/PROPRIETE_INTELLECTUELLE.md).

local Rarities = require(script.Parent.Rarities)
local Styles = require(script.Parent.Styles)
local Techniques = require(script.Parent.Techniques)
local PlayerStats = require(script.Parent.PlayerStats)
local Countries = require(script.Parent.Countries)

export type PlayerDef = {
	id: string, -- id de la version (rareté dans l'id des versions ajoutées : axul_braise_rare)
	baseId: string, -- le personnage, commun à toutes ses versions (= id pour une version unique)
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
		baseId = id, -- surchargé par `version` pour une autre rareté d'un même personnage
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

-- Autre version (rareté / kit) d'un personnage existant : même nom affiché, id propre, `baseId` partagé.
local function version(
	baseId: string,
	id: string,
	name: string,
	role: Techniques.Role,
	style: Styles.Style,
	rarity: Rarities.Rarity,
	origin: string,
	learnset: { { level: number, technique: string } }
): PlayerDef
	local def = make(id, name, role, style, rarity, origin, learnset)
	def.baseId = baseId
	return def
end

local L = function(level: number, technique: string)
	return { level = level, technique = technique }
end

local PlayerCatalog = {}

PlayerCatalog.LIST = {
	-- Capitaine seul donné au départ (Kaito) ; Ren et Milo sont tirables (les anciens profils les gardent)
	make(
		"kaito_brasier",
		"Kaito Brasier",
		"GK",
		"Mind",
		"Rare",
		"Underdog FC",
		-- twin_thunder (Foudre Jumelle, duo avec Axul Braise) ne s'apprend pas par niveau : récompense de la quête du
		-- duo, à brancher plus tard.
		{ L(1, "sunrise_wall"), L(12, "titan_palm"), L(35, "titan_palm_v2") },
		true
	),
	make("ren_aiza", "Ren Aiza", "FW", "Technique", "Rare", "Club disparu", { L(1, "winter_blade") }),
	make(
		"milo_okonkwo",
		"Milo « Turbo » Okonkwo",
		"MF",
		"Speed",
		"Rare",
		"Underdog FC",
		{ L(1, "beat_drop") }
	),

	-- Porteurs des techniques ([MSG-021-DATA], 2026-12-08) : doppelgangers de personnages de la base de référence
	-- (règle du créateur, 2026-11-30 : 2 ou 3 détails du nom changés). `sourceId` = fiche de personnages_ie1-3.json.
	-- Élément (base) → style : Feu = Power, Forêt = Technique, Vent = Speed, Montagne = Mind.
	-- Niveau d'apprentissage = round(niveau VR / 43 × maxLevel de la rareté), valeurs calculées par Data.
	-- Stats : formule de rareté ci-dessus ; les valeurs des jeux IE DS restent à intégrer (DATA-002).
	-- Tilleuls (équivalents de Raimon)
	-- sourceId axel-blaze-2 · FW Feu. Foudre Jumelle (niveau 26) : technique à deux joueurs, sans moteur de duo
	-- pour l'instant (jouée en solo, comme un tir) ; la V2 du Cyclone (niveau 30) la remplace ensuite.
	make(
		"axul_braise",
		"Axul Braise",
		"FW",
		"Power",
		"Epic",
		"Collège des Tilleuls",
		{ L(1, "blazing_cyclone"), L(26, "twin_thunder"), L(30, "blazing_cyclone_v2") }
	),
	-- Version Rare d'Axul Braise (idée du créateur, 2026-12-08) : seulement le Cyclone Ardent, niveau 1.
	-- Les autres versions viendront de Data ([MSG-025-DATA]).
	version(
		"axul_braise",
		"axul_braise_rare",
		"Axul Braise",
		"FW",
		"Power",
		"Rare",
		"Collège des Tilleuls",
		{ L(1, "blazing_cyclone") }
	),
	-- Version Mythique (créateur, 2026-12-08 : « cet Axel Braise rentre dans Mythique ») : remplace Zéro dans le pack tilleuls.
	-- Niveaux = round(niveau VR / 43 × 85) : twin_thunder VR 20 -> 40, blazing_cyclone_v2 VR 30 -> 59.
	version(
		"axul_braise",
		"axul_braise_mythic",
		"Axul Braise",
		"FW",
		"Power",
		"Mythic",
		"Collège des Tilleuls",
		{ L(1, "blazing_cyclone"), L(40, "twin_thunder"), L(59, "blazing_cyclone_v2") }
	),
	-- sourceId jack-wallside-5 · DF Montagne
	make(
		"jak_wallsade",
		"Jak Wallsade",
		"DF",
		"Mind",
		"Rare",
		"Collège des Tilleuls",
		{ L(12, "iron_rise") }
	),
	-- sourceId celia-hills-18 · MF Vent
	make(
		"selia_hilles",
		"Sélia Hilles",
		"MF",
		"Speed",
		"Rare",
		"Collège des Tilleuls",
		{ L(12, "beat_drop") }
	),
	-- sourceId erik-eagle-15 · MF Forêt
	make(
		"eryk_eagel",
		"Eryk Eagel",
		"MF",
		"Technique",
		"Epic",
		"Collège des Tilleuls",
		{ L(26, "beat_drop") }
	),
	-- sourceId seymour-hillman-208 · GK Montagne (vétéran, Raimon Veterans)
	make(
		"seymor_hilmane",
		"Seymor Hilmane",
		"GK",
		"Mind",
		"Rare",
		"Les Vétérans du Café",
		{ L(12, "titan_palm"), L(28, "titan_palm_v2") }
	),
	-- Académie d'Élite (équivalents de Royal Academy) : la Triade Impériale se tire à trois (`duoWith = 2`)
	-- sourceId jude-sharp-29 · MF Vent
	make(
		"judd_sharpe",
		"Judd Sharpe",
		"MF",
		"Speed",
		"Legendary",
		"Académie d'Élite",
		{ L(21, "beat_drop"), L(49, "imperial_triad") }
	),
	-- Version Mythique ([MSG-025-DATA]) : remplace Ayame dans le pack elite.
	version(
		"judd_sharpe",
		"judd_sharpe_mythic",
		"Judd Sharpe",
		"MF",
		"Speed",
		"Mythic",
		"Académie d'Élite",
		{ L(26, "beat_drop"), L(59, "imperial_triad") }
	),
	-- sourceId david-samford-30 · FW Forêt
	make(
		"davyd_samfort",
		"Davyd Samfort",
		"FW",
		"Technique",
		"Epic",
		"Académie d'Élite",
		{ L(26, "imperial_triad") }
	),
	-- sourceId daniel-hatch-28 · FW Forêt
	make(
		"danyel_hache",
		"Danyel Hache",
		"FW",
		"Technique",
		"Epic",
		"Académie d'Élite",
		{ L(49, "imperial_triad") }
	),
	-- Pack Tournoi
	-- sourceId shawn-froste-1160 (variante 1163) · FW Vent (Alpine, IE2) : recrue rare de quête plus tard (Palier 2)
	make(
		"shaun_frosti",
		"Shaun Frosti",
		"FW",
		"Speed",
		"Legendary",
		"Lycée des Neiges",
		{ L(21, "winter_blade") }
	),
	-- sourceId byron-love-185 · MF Forêt (capitaine ailé « Elio » d'Olympe). Jugement Céleste (`celestial_judgment`,
	-- niveau 62) : technique pas encore dans Config/Techniques → à ajouter ici quand elle sera intégrée.
	make("biron_lowe", "Biron Lowe", "MF", "Technique", "Legendary", "Institut Olympe", {}),
	-- Version Mythique ([MSG-025-DATA]) : remplace Ayame dans le pack tournoi (celestial_judgment niveau 75 à ajouter
	-- avec la technique).
	version(
		"biron_lowe",
		"biron_lowe_mythic",
		"Biron Lowe",
		"MF",
		"Technique",
		"Mythic",
		"Institut Olympe",
		{}
	),
	-- sourceId paul-siddon-176 · GK Montagne (gardien de Zeus)
	make("pol_siddan", "Pol Siddan", "GK", "Mind", "Epic", "Institut Olympe", { L(17, "sunrise_wall") }),
	version(
		"pol_siddan",
		"pol_siddan_rare",
		"Pol Siddan",
		"GK",
		"Mind",
		"Rare",
		"Institut Olympe",
		{ L(12, "sunrise_wall") }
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
	axul_braise = "jp",
	axul_braise_rare = "jp",
	axul_braise_mythic = "jp",
	judd_sharpe_mythic = "jp",
	biron_lowe_mythic = "jp",
	pol_siddan_rare = "jp",
	jak_wallsade = "jp",
	selia_hilles = "jp",
	eryk_eagel = "jp",
	seymor_hilmane = "jp",
	judd_sharpe = "jp",
	davyd_samfort = "jp",
	danyel_hache = "jp",
	shaun_frosti = "jp",
	biron_lowe = "jp",
	pol_siddan = "jp",
}

PlayerCatalog.BY_ID = {} :: { [string]: PlayerDef }
PlayerCatalog.VERSIONS_BY_BASE = {} :: { [string]: { PlayerDef } }
for _, def in PlayerCatalog.LIST do
	assert(PlayerCatalog.BY_ID[def.id] == nil, "Joueur en double : " .. def.id)
	local country = NATIONALITY[def.id]
	assert(Countries.get(country), ("Nationalité manquante ou inconnue pour %s"):format(def.id))
	def.country = country
	PlayerCatalog.BY_ID[def.id] = def
	local versions = PlayerCatalog.VERSIONS_BY_BASE[def.baseId] or {}
	table.insert(versions, def)
	PlayerCatalog.VERSIONS_BY_BASE[def.baseId] = versions
	for _, entry in def.learnset do
		assert(
			Techniques.get(entry.technique),
			("Technique inconnue %s pour %s"):format(entry.technique, def.id)
		)
	end
end

for baseId in PlayerCatalog.VERSIONS_BY_BASE do
	assert(PlayerCatalog.BY_ID[baseId], "baseId sans version d'origine : " .. baseId)
end

for id in NATIONALITY do
	assert(PlayerCatalog.BY_ID[id], "Nationalité pour un joueur inexistant : " .. id)
end

-- Ids renommés : les anciens profils gardent leur ancien id, résolu vers la fiche actuelle.
local RENAMED: { [string]: string } = {
	axul_braise_legendary = "axul_braise_mythic", -- 2026-12-08 : la version haute d'Axul passe en Mythique
}

function PlayerCatalog.get(id: string?): PlayerDef?
	if id == nil then
		return nil
	end
	return PlayerCatalog.BY_ID[id] or PlayerCatalog.BY_ID[RENAMED[id] or ""]
end

-- Personnage (baseId) d'un id de version ; un id inconnu reste tel quel.
function PlayerCatalog.baseIdOf(id: string): string
	local def = PlayerCatalog.get(id)
	return if def then def.baseId else id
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
