--!strict
-- Routes de match 11v11 du palier 1 (Data : [REP-ROUTES-01] validé par le créateur le 2026-12-06 ;
-- disposition des maquettes de Design : assets/blender/ui/renders/HUD_Routes_Branches*.png).
-- Grille de 11 × 5 cases, cellule { c, r } (colonne 1–11 de gauche à droite, rangée 1–5 de haut en bas).
-- Une branche s'ouvre en gagnant le nœud `unlock` (nil = ouverte dès le départ). `from` = case où son chemin se
-- raccroche (nil = DÉPART). Les coffres se débloquent en gagnant le match qui les précède. Seule source de vérité.

export type Rarity = "common" | "rare" | "epic" | "legendary" | "mythic"
export type Cell = { c: number, r: number }
export type Item = {
	id: string, -- "b1m2" (match) / "b1c1" (coffre)
	kind: "match" | "chest",
	cell: Cell,
	team: string?, -- id Config/Teams (écusson, styles, maillot)
	name: string?, -- nom affiché (« Parapluie FC A »)
	level: number?, -- niveau des adversaires (niveau conseillé)
	rarity: Rarity?, -- coffre
}
export type Branch = {
	index: number,
	title: string?,
	from: Cell?,
	unlock: string?, -- id du match à gagner (même route)
	items: { Item },
	endChest: { id: string, cell: Cell, rarity: Rarity },
}
export type Route = {
	id: string,
	displayName: string,
	start: Cell,
	format: string, -- Config/MatchFormats
	venue: string, -- terrain des matchs de la route (Config/MatchVenues)
	branches: { Branch },
}

local Routes = {}

Routes.FORMAT = "full" -- 11 contre 11

-- Récompenses d'un match de route GAGNÉ (calées sur les maquettes : ≈ 180 / 25 au niv. 2, 320 / 40 au niv. 23),
-- première victoire sur le nœud × 1,5. Nul ou défaite : récompenses du match rapide. À équilibrer (GDD).
Routes.REWARD = {
	prestigeBase = 160,
	prestigePerLevel = 7,
	notorietyBase = 22,
	notorietyPerLevel = 0.8,
	firstClearMultiplier = 1.5,
}

function Routes.winReward(level: number, firstClear: boolean): (number, number)
	local r = Routes.REWARD
	local factor = if firstClear then r.firstClearMultiplier else 1
	local prestige = (r.prestigeBase + r.prestigePerLevel * level) * factor
	local notoriety = (r.notorietyBase + r.notorietyPerLevel * level) * factor
	return math.floor(prestige + 0.5), math.floor(notoriety + 0.5)
end
-- Contenu des coffres (tiré côté serveur) : fourchettes de prestige / notoriété par rareté.
Routes.CHEST = {
	common = { prestige = { 80, 120 }, notoriety = { 8, 12 } },
	rare = { prestige = { 150, 220 }, notoriety = { 15, 25 } },
	epic = { prestige = { 300, 420 }, notoriety = { 30, 45 } },
	legendary = { prestige = { 600, 800 }, notoriety = { 60, 80 } },
	mythic = { prestige = { 1200, 1500 }, notoriety = { 120, 150 } },
} :: { [Rarity]: { prestige: { number }, notoriety: { number } } }

-- Note d'un match gagné (écart de buts) : S ≥ +3, A = +2, B = +1, C sinon.
function Routes.grade(diff: number): string
	return if diff >= 3 then "S" elseif diff == 2 then "A" elseif diff == 1 then "B" else "C"
end

-- Construction compacte : m(c, r, équipe, nom, niveau) / ch(c, r, rareté).
type Raw = { any }
local function m(c: number, r: number, team: string, name: string, level: number): Raw
	return { "match", c, r, team, name, level }
end
local function ch(c: number, r: number, rarity: Rarity): Raw
	return { "chest", c, r, rarity }
end

local function branch(
	index: number,
	title: string?,
	from: Cell?,
	unlock: string?,
	raw: { Raw },
	endCell: Cell,
	endRarity: Rarity
): Branch
	local items: { Item } = {}
	local matches, chests = 0, 0
	for _, e in raw do
		if e[1] == "match" then
			matches += 1
			table.insert(items, {
				id = `b{index}m{matches}`,
				kind = "match",
				cell = { c = e[2], r = e[3] },
				team = e[4],
				name = e[5],
				level = e[6],
			})
		else
			chests += 1
			table.insert(items, {
				id = `b{index}c{chests}`,
				kind = "chest",
				cell = { c = e[2], r = e[3] },
				rarity = e[4],
			})
		end
	end
	return {
		index = index,
		title = title,
		from = from,
		unlock = unlock,
		items = items,
		endChest = { id = `b{index}end`, cell = endCell, rarity = endRarity },
	}
end

local LIST: { Route } = {
	{
		id = "college",
		displayName = "Route du Collège",
		start = { c = 6, r = 3 },
		format = "full",
		venue = "Tilleuls",
		branches = {
			-- Branche 1 « Le quartier » : vers la droite, puis vers le haut.
			branch(1, "Le quartier", nil, nil, {
				m(7, 3, "gamins_quartier", "Les Gamins du Quartier", 1),
				ch(8, 3, "common"),
				m(9, 3, "veterans_cafe", "Les Vétérans du Café", 2),
				m(10, 3, "parapluie_fc", "Parapluie FC", 2),
				ch(10, 2, "rare"),
				m(11, 2, "port_gris", "Mouettes de Port-Gris (réserve)", 3),
			}, { c = 11, r = 1 }, "epic"),
			-- Branche 2 « Les rivaux du coin » : vers la gauche, puis vers le bas.
			branch(2, "Les rivaux du coin", nil, "b1m2", {
				m(5, 3, "dockers", "Les Dockers", 3),
				ch(4, 3, "common"),
				m(3, 3, "sakura", "Collège Sakura (réserve)", 4),
				m(2, 3, "parapluie_fc", "Parapluie FC A", 5),
				ch(2, 4, "rare"),
				m(1, 4, "lassos", "Les Lassos", 6),
				m(1, 5, "port_gris", "Mouettes de Port-Gris A", 6),
			}, { c = 2, r = 5 }, "epic"),
			-- Branche 3 « La route du tournoi » : vers le haut, à gauche, en boucle.
			branch(3, "La route du tournoi", nil, "b2m5", {
				m(6, 2, "lassos", "Les Lassos A", 7),
				ch(5, 2, "rare"),
				m(4, 2, "ranch_tornado", "Ranch Tornado (réserve)", 8),
				m(3, 2, "hackers", "Les Hackers", 9),
				ch(3, 1, "epic"),
				m(2, 1, "bucherons", "Les Bûcherons", 9),
				m(1, 1, "sakura", "Collège Sakura A", 10),
				m(1, 2, "neon_academy", "Académie Néon (réserve)", 11),
			}, { c = 2, r = 2 }, "legendary"),
			-- Branche 4 « Les anciens du club » : vers le bas, à droite, en boucle.
			branch(4, "Les anciens du club", nil, "b3m6", {
				m(6, 4, "hackers", "Les Hackers A", 11),
				ch(7, 4, "rare"),
				m(8, 4, "cercle_occulte", "Le Cercle Occulte", 12),
				m(9, 4, "dockers", "Les Dockers A", 12),
				m(10, 4, "ranch_tornado", "Ranch Tornado A", 13),
				m(11, 4, "neon_academy", "Académie Néon A", 13),
				ch(11, 5, "epic"),
				m(10, 5, "brumenoire", "Corbeaux de Brumenoire (réserve)", 14),
				m(9, 5, "anciens_tilleuls", "Les Anciens des Tilleuls", 14),
			}, { c = 8, r = 5 }, "mythic"),
		},
	},
	{
		id = "grand_stade",
		displayName = "Route du Grand Stade",
		start = { c = 6, r = 5 },
		format = "full",
		venue = "NationalStadium",
		branches = {
			-- Branche 1 : vers le haut, puis à droite.
			branch(1, nil, nil, nil, {
				m(6, 4, "rues_centre", "Les Rues du Centre", 22),
				ch(6, 3, "rare"),
				m(6, 2, "brumenoire", "Corbeaux de Brumenoire A", 23),
				m(6, 1, "academie_elite", "Élite B", 23),
				ch(7, 1, "epic"),
				m(8, 1, "cercle_occulte", "Le Cercle Occulte A", 24),
			}, { c = 9, r = 1 }, "epic"),
			-- Branche 2 : vers la gauche, puis vers le haut.
			branch(2, nil, nil, "b1m1", {
				m(5, 5, "faucons_bleus", "Les Faucons Bleus", 24),
				m(4, 5, "academie_elite", "Élite A", 25),
				ch(3, 5, "rare"),
				m(2, 5, "brigade_fer", "La Brigade de Fer", 25),
				m(1, 5, "olympe", "Institut Olympe (réserve)", 26),
				m(1, 4, "rues_centre", "Les Rues du Centre A", 26),
			}, { c = 1, r = 3 }, "legendary"),
			-- Branche 3 : vers la droite, puis vers le haut.
			branch(3, nil, nil, "b2m5", {
				m(7, 5, "empire_or", "L'Empire d'Or", 27),
				m(8, 5, "brigade_fer", "La Brigade de Fer A", 27),
				ch(9, 5, "epic"),
				m(10, 5, "faucons_bleus", "Les Faucons Bleus A", 28),
				m(11, 5, "academie_elite", "La Garde du Directeur", 28),
				m(11, 4, "brumenoire", "Corbeaux de Brumenoire (élite)", 29),
				m(11, 3, "olympe", "Institut Olympe B", 29),
			}, { c = 11, r = 2 }, "legendary"),
			-- Branche 4 « Tournoi éclair des champions » : se détache des Corbeaux A (branche 1), vers la gauche.
			branch(4, "Tournoi éclair des champions", { c = 6, r = 2 }, "b1m2", {
				m(5, 2, "ranch_tornado", "Ranch Tornado (élite)", 30),
				m(4, 2, "neon_academy", "Académie Néon (élite)", 30),
				ch(3, 2, "epic"),
				m(2, 2, "port_gris", "Mouettes de Port-Gris (élite)", 31),
				m(2, 1, "sakura", "Collège Sakura (élite)", 31),
				m(3, 1, "empire_or", "L'Empire d'Or A", 31),
				m(4, 1, "olympe", "Institut Olympe A", 32),
			}, { c = 5, r = 1 }, "mythic"),
		},
	},
}

Routes.LIST = LIST

-- PNJ des routes : un PNJ à qui on parle pour ouvrir l'arbre des matchs (créateur, 2026-12-07 : « un dans le collège, un dans le lobby pour le moment »).
-- `location` = attribut « Location » du joueur ; `position` = pied du PNJ ; le serveur revalide la distance.
export type Keeper = { id: string, location: string, position: Vector3, facing: Vector3 }
Routes.KEEPER_RANGE = 14
Routes.KEEPERS = {
	{
		id = "keeper_college",
		location = "College",
		position = Vector3.new(-90, 54.45, 722),
		facing = Vector3.zAxis,
	},
	{
		id = "keeper_lobby",
		location = "Field",
		position = Vector3.new(3905, 55.03, 4005),
		facing = Vector3.new(0.8, 0, 0.6).Unit,
	},
} :: { Keeper }

-- Le coach est-il près d'un PNJ des routes (lieu et distance) ?
function Routes.nearKeeper(location: unknown, position: Vector3): boolean
	for _, k in Routes.KEEPERS do
		if k.location == location and (position - k.position).Magnitude <= Routes.KEEPER_RANGE + 6 then
			return true
		end
	end
	return false
end
Routes.BY_ID = {} :: { [string]: Route }
for _, route in LIST do
	Routes.BY_ID[route.id] = route
end

function Routes.get(id: string): Route?
	return Routes.BY_ID[id]
end

-- Élément (match ou coffre, coffre de fin compris) d'une route : item, branche.
function Routes.find(route: Route, id: string): (Item?, Branch?)
	for _, b in route.branches do
		if b.endChest.id == id then
			return { id = id, kind = "chest", cell = b.endChest.cell, rarity = b.endChest.rarity }, b
		end
		for _, item in b.items do
			if item.id == id then
				return item, b
			end
		end
	end
	return nil, nil
end

-- Progression d'un coach sur une route (PlayerData.routes[id]) : notes des matchs gagnés, coffres réclamés.
export type Progress = { won: { [string]: string }, claimed: { [string]: boolean } }

-- États : match = "done" | "open" | "next" | "locked" | "unknown" ; coffre = "claimed" | "ready" | "closed".
function Routes.branchOpen(b: Branch, progress: Progress): boolean
	return b.unlock == nil or progress.won[b.unlock] ~= nil
end

function Routes.states(route: Route, progress: Progress): { [string]: string }
	local states: { [string]: string } = {}
	for _, b in route.branches do
		local open = Routes.branchOpen(b, progress)
		local allWon = true -- tous les matchs précédents gagnés
		local lastWon = true -- le match juste avant (pour les coffres)
		local first = true
		for _, item in b.items do
			if item.kind == "match" then
				local won = progress.won[item.id] ~= nil
				states[item.id] = if won
					then "done"
					elseif not open then (if first then "locked" else "unknown")
					elseif allWon then "open"
					else "next"
				allWon = allWon and won
				lastWon = won
				first = false
			else
				states[item.id] = if progress.claimed[item.id]
					then "claimed"
					elseif open and lastWon then "ready"
					else "closed"
			end
		end
		local endId = b.endChest.id
		states[endId] = if progress.claimed[endId]
			then "claimed"
			elseif open and allWon then "ready"
			else "closed"
	end
	return states
end

-- Force des adversaires (multiplicateur de stats) : croît avec le niveau ; « A » et « élite » plus forts.
function Routes.strength(item: Item): number
	local name = item.name or ""
	local bonus = if string.find(name, "élite", 1, true)
		then 0.1
		elseif string.match(name, " A$") then 0.05
		else 0
	return 0.85 + 0.01 * (item.level or 1) + bonus
end

return Routes
