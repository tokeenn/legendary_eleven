--!strict
-- Packs de recrutement (écran « Recrutement », DA Gala, maquettes assets/blender/ui/renders/Gacha_*.png).
-- Taux affichés en jeu (obligatoire pour un tirage payant) et utilisés tels quels par le serveur.
-- ⚠ PROPOSITIONS À VALIDER avec le créateur : prix en Notoriété, taux et prix Robux des packs Élite et Tournoi,
--   seuils des garanties. Tout est ici, rien en dur ailleurs.

local PlayerCatalog = require(script.Parent.PlayerCatalog)
local Rarities = require(script.Parent.Rarities)

type Rarity = Rarities.Rarity

export type PackId = "tilleuls" | "elite" | "tournoi" | "cible"

export type Pack = {
	id: PackId,
	tab: string, -- nom court de l'onglet
	tag: string, -- étiquette au-dessus du titre
	title: string, -- titre (Merriweather)
	subtitle: string, -- sous-titre (italique doré)
	highlight: string, -- ligne d'avantage au-dessus des étoiles
	description: string,
	accent: string, -- clé de Theme.Accent (un seul accent par écran)
	image: string, -- clé de Config/UIImages (emblème du pack)
	banner: string, -- clé de Config/UIImages (bannière plein cadre)
	pool: { string }, -- ids de Config/PlayerCatalog tirables dans ce pack (chaque rareté à taux > 0 doit y figurer)
	rates: { [Rarity]: number }, -- taux EFFECTIFS (affichés et tirés) : taux de base, raretés vides reportées (voir plus bas)
	baseRates: { [Rarity]: number }?, -- taux nominaux saisis ci-dessous, avant report ; renseigné au chargement
	showcase: { Rarity }, -- raretés mises en avant à gauche (les plus hautes)
	featured: Rarity, -- « Recrue vedette »
	cost: { single: number, multi: number }, -- Notoriété
	robux: { single: string?, multi: string? }, -- clés de Config/Monetization (produits)
	robuxPrice: { single: number, multi: number }?, -- affichage « Aussi en Robux »
	pity: { threshold: number, minRarity: Rarity }, -- garantie, comptée par pack côté serveur
	multiGuarantee: Rarity, -- ×5 : au moins une recrue de cette rareté ou plus
	requiredTier: string?, -- palier de notoriété (Config/Notoriety) pour débloquer le pack
	endsAt: number?, -- événement : date de fin (os.time UTC)
	soon: boolean?, -- « Bientôt » : onglet visible, verrouillé
}

local RecruitPacks = {}

RecruitPacks.MULTI_COUNT = 5
RecruitPacks.CURRENCY = "notoriety" -- les packs se paient en Notoriété (★)

-- Pools d'invocation ([MSG-021-DATA], 2026-12-08) : les porteurs des techniques remplacent les génériques.
-- Les définitions des génériques retirés restent dans PlayerCatalog (anciens profils valides), hors pools.
-- Remplissage provisoire (en attendant la liste complète, DATA-001) : communs et rares sans technique volée,
-- plus un Légendaire (Zéro) pour les Tilleuls et un Mythique (Ayame) pour Élite / Tournoi, sinon ces raretés
-- (taux affichés > 0) seraient vides.
local FILLER_COMMON = { "lucas_perrin", "hugo_lemaire", "jules_caron" }
local FILLER_RARE = { "nina_volkova", "aiko_hoshino", "ren_aiza", "milo_okonkwo" }

local function pool(...: { string }): { string }
	local result = {}
	for _, part in { ... } do
		for _, id in part do
			table.insert(result, id)
		end
	end
	return result
end

RecruitPacks.LIST = {
	{
		id = "tilleuls",
		tab = "Tilleuls",
		tag = "PERMANENT",
		title = "Dossier",
		subtitle = "des Tilleuls",
		highlight = "Toutes les raretés jusqu'à Légendaire",
		description = "Le dossier de base du collège : des recrues de tous les postes et de tous les clubs.",
		accent = "tilleuls",
		image = "pack_tilleuls",
		banner = "banner_tilleuls",
		-- Axel Blaze, Jack Wallside, Celia Hills, Erik Eagle, Seymour Hillman (+ remplissage)
		pool = pool(FILLER_COMMON, FILLER_RARE, {
			"jak_wallsade",
			"selia_hilles",
			"seymor_hilmane",
			"axul_braise",
			"axul_braise_rare", -- version Rare (seulement le Cyclone Ardent)
			"eryk_eagel",
			-- axul_braise_mythic : déplacé dans le pack tournoi (créateur, 2026-12-08 : pas de Mythique tirable ici)
		}),
		rates = { Common = 70, Rare = 22, Epic = 6.5, Legendary = 1.5 },
		showcase = { "Legendary" },
		featured = "Legendary",
		cost = { single = 50, multi = 225 },
		robux = { single = "recruit_1", multi = "recruit_5" },
		robuxPrice = { single = 39, multi = 179 },
		pity = { threshold = 20, minRarity = "Epic" },
		multiGuarantee = "Rare",
	},
	{
		id = "elite",
		tab = "Académie d'élite",
		tag = "PALIER NATIONAL",
		title = "Académie",
		subtitle = "d'élite",
		highlight = "Taux Épique et plus doublés",
		description = "Des recrues formées dans la halle royale de l'Académie. Débloqué au palier de notoriété National.",
		accent = "elite",
		image = "pack_elite",
		banner = "banner_elite",
		-- Jude Sharp, David Samford, Daniel Hatch (+ remplissage)
		pool = pool(
			FILLER_COMMON,
			FILLER_RARE,
			{ "davyd_samfort", "danyel_hache", "judd_sharpe", "judd_sharpe_mythic" }
		),
		rates = { Common = 40, Rare = 38, Epic = 15, Legendary = 6, Mythic = 1 },
		showcase = { "Mythic", "Legendary" },
		featured = "Mythic",
		cost = { single = 200, multi = 900 },
		robux = { single = "recruit_elite_1", multi = "recruit_elite_5" },
		robuxPrice = { single = 79, multi = 359 },
		pity = { threshold = 40, minRarity = "Legendary" },
		multiGuarantee = "Epic",
		requiredTier = "national",
	},
	{
		id = "tournoi",
		tab = "Tournoi national",
		tag = "PACK D'ÉVÉNEMENT",
		title = "Grand Stade",
		subtitle = "Tournoi national",
		highlight = "Mythique garanti en 90 tirages au plus",
		description = "Le pack du tournoi, révélé au Grand Stade National de nuit, devant 35 000 supporters.",
		accent = "tournoi",
		image = "pack_tournoi",
		banner = "banner_tournoi",
		-- Shawn Froste, Byron Love, Paul Siddon (+ remplissage ; Silas Corvin sort du pool : recrue de quête plus tard)
		pool = pool(FILLER_COMMON, FILLER_RARE, {
			"pol_siddan",
			"pol_siddan_rare",
			"shaun_frosti",
			"biron_lowe",
			"biron_lowe_mythic", -- remplace Ayame
			"axul_braise_mythic", -- venu de tilleuls (créateur, 2026-12-08)
		}),
		rates = { Common = 50, Rare = 30, Epic = 14, Legendary = 5, Mythic = 0.9, Secret = 0.1 },
		showcase = { "Secret", "Mythic", "Legendary" },
		featured = "Secret",
		cost = { single = 300, multi = 1350 },
		robux = { single = "recruit_tournoi_1", multi = "recruit_tournoi_5" },
		robuxPrice = { single = 99, multi = 449 },
		pity = { threshold = 90, minRarity = "Mythic" },
		multiGuarantee = "Epic",
		endsAt = os.time({ year = 2026, month = 12, day = 31, hour = 23, min = 59, sec = 0 }),
	},
	{
		id = "cible",
		tab = "Ciblé",
		tag = "BIENTÔT",
		title = "Recrutement",
		subtitle = "ciblé",
		highlight = "Choisis le poste et le club",
		description = "Bientôt : recrute un joueur précis contre de la Notoriété.",
		accent = "stadium",
		image = "pack_cible",
		banner = "banner_cible",
		pool = {},
		rates = { Common = 100 },
		showcase = {},
		featured = "Common",
		cost = { single = 0, multi = 0 },
		robux = {},
		pity = { threshold = 1000, minRarity = "Common" },
		multiGuarantee = "Common",
		soon = true,
	},
} :: { Pack }

RecruitPacks.BY_ID = {} :: { [string]: Pack }

-- Rareté la plus proche de `rarity` (vers le bas d'abord, puis vers le haut) qui vérifie `ok`.
local function nearest(rarity: Rarity, ok: (Rarity) -> boolean): Rarity?
	local index = table.find(Rarities.ORDER, rarity) :: number
	for i = index, 1, -1 do
		if ok(Rarities.ORDER[i]) then
			return Rarities.ORDER[i]
		end
	end
	for i = index + 1, #Rarities.ORDER do
		if ok(Rarities.ORDER[i]) then
			return Rarities.ORDER[i]
		end
	end
	return nil
end

-- Report des raretés vides ([ROSTER_IE.md]) : le taux d'une rareté sans fiche dans le pool du pack passe à la rareté
-- inférieure non vide (à défaut, la supérieure). Remplace `rates` par les taux effectifs et recale garanties, vedette et
-- vitrine sur des raretés réellement tirables. Le taux affiché d'une rareté vide vaut donc 0 % et le total reste 100 %.
local function applyEmptyRarityCarry(pack: Pack)
	local present: { [Rarity]: boolean } = {}
	for _, playerId in pack.pool do
		local def = PlayerCatalog.get(playerId)
		assert(def, ("Pack %s : joueur inconnu %s"):format(pack.id, playerId))
		present[def.rarity] = true
	end
	local function inPool(rarity: Rarity): boolean
		return present[rarity] == true
	end

	local effective: { [Rarity]: number } = {}
	for _, rarity in Rarities.ORDER do
		local rate = pack.rates[rarity] or 0
		if rate > 0 then
			local target = nearest(rarity, inPool)
			assert(target, ("Pack %s : aucune rareté non vide dans le pool"):format(pack.id))
			effective[target] = (effective[target] or 0) + rate
		end
	end
	pack.baseRates = pack.rates
	pack.rates = effective

	local function drawable(rarity: Rarity): boolean
		return (effective[rarity] or 0) > 0
	end
	pack.pity = {
		threshold = pack.pity.threshold,
		minRarity = nearest(pack.pity.minRarity, drawable) :: Rarity,
	}
	pack.multiGuarantee = nearest(pack.multiGuarantee, drawable) :: Rarity
	pack.featured = nearest(pack.featured, drawable) :: Rarity
	local showcase: { Rarity } = {}
	for _, rarity in pack.showcase do
		if drawable(rarity) then
			table.insert(showcase, rarity)
		end
	end
	pack.showcase = showcase
end

for _, pack in RecruitPacks.LIST do
	RecruitPacks.BY_ID[pack.id] = pack
	if not pack.soon then
		applyEmptyRarityCarry(pack)
		local total = 0
		for _, rarity in Rarities.ORDER do
			total += pack.rates[rarity] or 0
		end
		assert(math.abs(total - 100) < 1e-6, ("Pack %s : les taux totalisent %.2f %%"):format(pack.id, total))
	end
end

function RecruitPacks.get(id: unknown): Pack?
	return if type(id) == "string" then RecruitPacks.BY_ID[id] else nil
end

-- Le pack est-il ouvert à la vente maintenant (hors « Bientôt » et événement terminé) ?
function RecruitPacks.isOpen(pack: Pack, now: number): boolean
	if pack.soon then
		return false
	end
	return pack.endsAt == nil or now < pack.endsAt
end

return RecruitPacks
