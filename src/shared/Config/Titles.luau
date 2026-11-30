--!strict
-- Titres (docs/design/PROGRESSION.md § 4, DEV-004) : contenu de fin de partie, remplace Config/Equipment.
-- • 1 titre équipé par joueur, un titre sur un seul joueur à la fois.
-- • Bonus en % des stats du joueur (+ % de MP max dès Légendaire) et une aura de la couleur de la rareté.
-- • Doublon : le niveau du titre monte (1 → 5), +1 % par niveau au-dessus de 1 sur chacun de ses bonus.
-- • Tirage en Insignes (gagnées uniquement en jouant) ; taux affichés ; garantie Légendaire+ au 60e tirage.
-- Débloqué après le 3e boss : en attendant le système de boss, ouverture par Features.TITLES_UNLOCKED.

local Rarities = require(script.Parent.Rarities)
local PlayerStats = require(script.Parent.PlayerStats)

type StatId = PlayerStats.StatId

-- Formes d'aura (rendu à venir, DEV-006) ; couleur = Rarities.INFO[rarity].color.
export type Aura = "glow" | "ring" | "column" | "wrap" | "storm" | "unique"

export type Title = {
	id: string,
	displayName: string,
	rarity: Rarities.Rarity,
	stats: { StatId }, -- stats renforcées (1, 2 ou 3 selon la rareté)
	aura: Aura,
	-- Secret seulement : effet unique (fraction ; ex. 0,1 = −10 % de coût de MP).
	mpCostReduction: number?,
}

export type Bonus = {
	stats: { [StatId]: number }, -- fraction par stat (0,05 = +5 %)
	mpMax: number, -- fraction de MP max en plus
	mpCostReduction: number,
}

local Titles = {}

-- Bonus de base par rareté (§ 4.2) : % par stat renforcée et % de MP max.
Titles.RARITY_RULE =
	{
		Common = { statCount = 1, percent = 0.03, mpMax = 0, aura = "glow" },
		Rare = { statCount = 1, percent = 0.05, mpMax = 0, aura = "ring" },
		Epic = { statCount = 2, percent = 0.05, mpMax = 0, aura = "column" },
		Legendary = { statCount = 2, percent = 0.07, mpMax = 0.05, aura = "wrap" },
		Mythic = { statCount = 3, percent = 0.08, mpMax = 0.10, aura = "storm" },
		Secret = { statCount = 3, percent = 0.10, mpMax = 0.10, aura = "unique" },
	} :: { [Rarities.Rarity]: { statCount: number, percent: number, mpMax: number, aura: Aura } }

-- Taux affichés (§ 4.3), en %.
Titles.RATES = {
	Common = 55,
	Rare = 28,
	Epic = 12,
	Legendary = 4,
	Mythic = 0.9,
	Secret = 0.1,
}

Titles.PITY = { threshold = 60, minRarity = "Legendary" :: Rarities.Rarity }

-- Coût en Insignes : ×1 = 100, ×10 = 900.
Titles.COST = { single = 100, multi = 900 }
Titles.MULTI_COUNT = 10

Titles.MAX_LEVEL = 5
Titles.LEVEL_STEP = 0.01 -- +1 % par niveau au-dessus de 1, sur chaque bonus

local function title(
	id: string,
	name: string,
	rarity: Rarities.Rarity,
	stats: { StatId },
	mpCost: number?
): Title
	local rule = Titles.RARITY_RULE[rarity]
	assert(#stats == rule.statCount, ("Titre %s : %d stat(s) attendue(s)"):format(id, rule.statCount))
	return {
		id = id,
		displayName = name,
		rarity = rarity,
		stats = stats,
		aura = rule.aura,
		mpCostReduction = mpCost,
	}
end

-- 24 titres au lancement : 4 par rareté. Noms originaux.
Titles.LIST = {
	-- Commun : +3 % sur 1 stat
	title("frappe_seche", "Frappe sèche", "Common", { "kick" }),
	title("roc_du_terrain", "Roc du terrain", "Common", { "guard" }),
	title("poumons_dacier", "Poumons d'acier", "Common", { "stamina" }),
	title("premier_pas", "Premier pas", "Common", { "speed" }),
	-- Rare : +5 % sur 1 stat
	title("maitre_du_ballon", "Maître du ballon", "Rare", { "control" }),
	title("mur_vivant", "Mur vivant", "Rare", { "body" }),
	title("coeur_vaillant", "Cœur vaillant", "Rare", { "guts" }),
	title("fleche_de_laile", "Flèche de l'aile", "Rare", { "speed" }),
	-- Épique : +5 % sur 2 stats
	title("canon_du_milieu", "Canon du milieu", "Epic", { "kick", "control" }),
	title("rempart_dor", "Rempart d'or", "Epic", { "guard", "body" }),
	title("tempete_verte", "Tempête verte", "Epic", { "speed", "stamina" }),
	title("ame_de_capitaine", "Âme de capitaine", "Epic", { "guts", "control" }),
	-- Légendaire : +7 % sur 2 stats + 5 % de MP max
	title("souffle_du_titan", "Souffle du titan", "Legendary", { "kick", "body" }),
	title("gardien_des_etoiles", "Gardien des étoiles", "Legendary", { "guard", "guts" }),
	title("comete_rouge", "Comète rouge", "Legendary", { "speed", "kick" }),
	title("chef_dorchestre", "Chef d'orchestre", "Legendary", { "control", "stamina" }),
	-- Mythique : +8 % sur 3 stats + 10 % de MP max
	title("roi_du_stade", "Roi du stade", "Mythic", { "kick", "control", "guts" }),
	title("forteresse_celeste", "Forteresse céleste", "Mythic", { "guard", "body", "stamina" }),
	title("eclair_eternel", "Éclair éternel", "Mythic", { "speed", "kick", "stamina" }),
	title("volonte_de_fer", "Volonté de fer", "Mythic", { "guts", "body", "control" }),
	-- Secret : +10 % sur 3 stats + 10 % de MP max + effet unique (−10 % de coût de MP)
	title("legende_oubliee", "Légende oubliée", "Secret", { "kick", "control", "speed" }, 0.1),
	title("dernier_rempart", "Dernier rempart", "Secret", { "guard", "body", "guts" }, 0.1),
	title("onzieme_etoile", "Onzième étoile", "Secret", { "guts", "kick", "stamina" }, 0.1),
	title("vent_des_origines", "Vent des origines", "Secret", { "speed", "control", "stamina" }, 0.1),
} :: { Title }

Titles.BY_ID = {} :: { [string]: Title }
for _, entry in Titles.LIST do
	assert(Titles.BY_ID[entry.id] == nil, "Titre en double : " .. entry.id)
	Titles.BY_ID[entry.id] = entry
end

function Titles.get(id: unknown): Title?
	return if type(id) == "string" then Titles.BY_ID[id] else nil
end

-- Bonus d'un titre à un niveau donné (1 à MAX_LEVEL).
function Titles.bonusOf(id: string, level: number?): Bonus?
	local entry = Titles.BY_ID[id]
	if not entry then
		return nil
	end
	local rule = Titles.RARITY_RULE[entry.rarity]
	local extra = (math.clamp(level or 1, 1, Titles.MAX_LEVEL) - 1) * Titles.LEVEL_STEP
	local stats: { [StatId]: number } = {}
	for _, stat in entry.stats do
		stats[stat] = rule.percent + extra
	end
	return {
		stats = stats,
		mpMax = if rule.mpMax > 0 then rule.mpMax + extra else 0,
		mpCostReduction = entry.mpCostReduction or 0,
	}
end

return Titles
