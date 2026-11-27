--!strict
-- Super tactiques : activables à tout moment du match par le coach.
-- Coût en MP prélevé à parts égales sur les joueurs concernés, puis temps de recharge.

local Techniques = require(script.Parent.Techniques)

export type Effects = {
	shot: number?, -- % de puissance des tirs
	dribble: number?, -- % des dribbles
	block: number?, -- % des blocages
	catch: number?, -- % des arrêts
	speed: number?, -- % de vitesse
	fpDrain: number?, -- % de perte de Forme (positif = fatigue plus vite)
}

export type Tactic = {
	id: string,
	displayName: string,
	description: string,
	roles: { Techniques.Role }, -- postes qui paient et reçoivent l'effet
	mpCost: number, -- coût total, réparti entre les joueurs concernés
	duration: number, -- secondes (temps de match)
	cooldown: number, -- secondes après la fin de l'effet
	effects: Effects,
}

local list: { Tactic } = {
	{
		id = "fortress",
		displayName = "Bloc Forteresse",
		description = "Toute la défense se resserre devant le but.",
		roles = { "GK", "DF" },
		mpCost = 50,
		duration = 20,
		cooldown = 60,
		effects = { block = 25, catch = 15 },
	},
	{
		id = "flash_counter",
		displayName = "Contre Éclair",
		description = "Milieux et attaquants partent à toute vitesse à la récupération.",
		roles = { "MF", "FW" },
		mpCost = 45,
		duration = 15,
		cooldown = 60,
		effects = { speed = 20, dribble = 15 },
	},
	{
		id = "assault_triangle",
		displayName = "Triangle d'Assaut",
		description = "Trois joueurs combinent pour une frappe surpuissante.",
		roles = { "FW", "MF" },
		mpCost = 60,
		duration = 12,
		cooldown = 75,
		effects = { shot = 25 },
	},
	{
		id = "total_press",
		displayName = "Pressing Total",
		description = "Toute l'équipe harcèle le porteur, au prix d'une grosse fatigue.",
		roles = { "GK", "DF", "MF", "FW" },
		mpCost = 55,
		duration = 18,
		cooldown = 70,
		effects = { block = 20, speed = 10, fpDrain = 50 },
	},
}

local Tactics = {}

Tactics.LIST = list
Tactics.BY_ID = {} :: { [string]: Tactic }
for _, tactic in list do
	assert(Tactics.BY_ID[tactic.id] == nil, "Tactique en double : " .. tactic.id)
	Tactics.BY_ID[tactic.id] = tactic
end

-- Nombre de super tactiques équipables par match.
Tactics.SLOTS = 3

function Tactics.get(id: string): Tactic?
	return Tactics.BY_ID[id]
end

-- Coût par joueur concerné, après bonus du coach.
function Tactics.costPerPlayer(tactic: Tactic, payers: number, costMultiplier: number): number
	if payers <= 0 then
		return math.huge
	end
	return math.ceil(tactic.mpCost * costMultiplier / payers)
end

return Tactics
