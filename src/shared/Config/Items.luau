--!strict
-- Objets de récupération (Forme / MP), utilisables pendant le match.

export type Target = "player" | "team"

export type Item = {
	id: string,
	displayName: string,
	description: string,
	target: Target,
	restoreFP: number, -- valeur absolue ; math.huge = tout
	restoreMP: number,
	pricePrestige: number?, -- prix en boutique (nil = non vendu en boutique)
}

local list: { Item } = {
	{
		id = "isotonic",
		displayName = "Boisson Isotonique",
		description = "Rend 40 MP à un joueur.",
		target = "player",
		restoreFP = 0,
		restoreMP = 40,
		pricePrestige = 150,
	},
	{
		id = "isotonic_max",
		displayName = "Isotonique Max",
		description = "Rend 100 MP à un joueur.",
		target = "player",
		restoreFP = 0,
		restoreMP = 100,
		pricePrestige = 400,
	},
	{
		id = "energy_bar",
		displayName = "Barre Énergétique",
		description = "Rend 50 de Forme à un joueur.",
		target = "player",
		restoreFP = 50,
		restoreMP = 0,
		pricePrestige = 120,
	},
	{
		id = "captain_bento",
		displayName = "Bento du Capitaine",
		description = "Rend toute la Forme et tous les MP à un joueur.",
		target = "player",
		restoreFP = math.huge,
		restoreMP = math.huge,
		pricePrestige = 900,
	},
	{
		id = "team_cooler",
		displayName = "Glacière d'Équipe",
		description = "Rend 30 MP à toute l'équipe sur le terrain.",
		target = "team",
		restoreFP = 0,
		restoreMP = 30,
		pricePrestige = 1500,
	},
	{
		id = "physio_kit",
		displayName = "Trousse du Kiné",
		description = "Rend 40 de Forme à toute l'équipe sur le terrain.",
		target = "team",
		restoreFP = 40,
		restoreMP = 0,
		pricePrestige = 1200,
	},
}

local Items = {}

Items.LIST = list
-- Nombre maximum d'objets utilisables par match (+1 avec le VIP).
Items.MAX_USES_PER_MATCH = 3

Items.BY_ID = {} :: { [string]: Item }
for _, item in list do
	assert(Items.BY_ID[item.id] == nil, "Objet en double : " .. item.id)
	Items.BY_ID[item.id] = item
end

function Items.get(id: string): Item?
	return Items.BY_ID[id]
end

return Items
