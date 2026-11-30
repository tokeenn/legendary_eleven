--!strict
-- Objets d'XP (consommables), utilisés sur un joueur précis depuis l'effectif (docs/design/PROGRESSION.md § 1.3).
-- Le niveau ne monte que par les matchs et par ces objets. Au plafond de la rareté, l'XP en trop est perdue :
-- le serveur ne consomme que le nombre d'objets utile.

export type XpItem = {
	id: string,
	displayName: string,
	description: string,
	xp: number,
	order: number, -- tri dans l'inventaire
}

local XpItems = {}

XpItems.LIST = {
	{
		id = "spark",
		displayName = "Étincelle",
		description = "+1 000 XP à un joueur.",
		xp = 1000,
		order = 1,
	},
	{ id = "star", displayName = "Étoile", description = "+10 000 XP à un joueur.", xp = 10000, order = 2 },
	{
		id = "comet",
		displayName = "Comète",
		description = "+100 000 XP à un joueur.",
		xp = 100000,
		order = 3,
	},
} :: { XpItem }

XpItems.BY_ID = {} :: { [string]: XpItem }
for _, item in XpItems.LIST do
	XpItems.BY_ID[item.id] = item
end

-- Conversion des anciens points d'entraînement (retirés par GD-001) : 1 point = 1 Étincelle.
XpItems.TRAINING_POINT_ITEM = "spark"

-- Nombre maximum d'objets utilisés en une fois (garde-fou contre une requête abusive).
XpItems.MAX_USE = 999

function XpItems.get(id: unknown): XpItem?
	return if type(id) == "string" then XpItems.BY_ID[id] else nil
end

return XpItems
