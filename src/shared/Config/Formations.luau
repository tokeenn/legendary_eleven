--!strict
-- Formations au choix du joueur (DATA-001, docs/design/ROSTER_IE.md § 5) : 4 à 4 (gardien + 3) et 8 à 11.
-- Repère : x de 0 (gauche) à 100 (droite), y de 0 (but défendu) à 100 (but adverse) ; la place 1 est le gardien
-- (MatchFormats.KEEPER_SLOT). Les places suivent l'ordre de la composition (lineups[format][i] ↔ slots[i]).
-- La formation sert d'abord au placement dans le moteur de match ; ses bonus tactiques viendront plus tard.

export type Role = "GK" | "DF" | "MF" | "FW"
export type Slot = { role: Role, x: number, y: number }
export type Formation = { id: string, displayName: string, format: "quick" | "full", slots: { Slot } }

local Formations = {}

Formations.LIST = {
	{
		id = "q-diamond",
		displayName = "Losange",
		format = "quick",
		slots = {
			{ role = "GK", x = 50, y = 8 },
			{ role = "DF", x = 50, y = 30 },
			{ role = "MF", x = 50, y = 55 },
			{ role = "FW", x = 50, y = 82 },
		},
	},
	{
		id = "q-wall",
		displayName = "Rempart",
		format = "quick",
		slots = {
			{ role = "GK", x = 50, y = 8 },
			{ role = "DF", x = 30, y = 30 },
			{ role = "DF", x = 70, y = 30 },
			{ role = "FW", x = 50, y = 78 },
		},
	},
	{
		id = "q-twin",
		displayName = "Pointes",
		format = "quick",
		slots = {
			{ role = "GK", x = 50, y = 8 },
			{ role = "DF", x = 50, y = 32 },
			{ role = "FW", x = 30, y = 78 },
			{ role = "FW", x = 70, y = 78 },
		},
	},
	{
		id = "q-engine",
		displayName = "Moteur",
		format = "quick",
		slots = {
			{ role = "GK", x = 50, y = 8 },
			{ role = "MF", x = 30, y = 48 },
			{ role = "MF", x = 70, y = 48 },
			{ role = "FW", x = 50, y = 80 },
		},
	},
	{
		id = "4-4-2-diamond",
		displayName = "4-4-2 Losange",
		format = "full",
		slots = {
			{ role = "GK", x = 50, y = 8 },
			{ role = "DF", x = 20, y = 25 },
			{ role = "DF", x = 40, y = 25 },
			{ role = "DF", x = 60, y = 25 },
			{ role = "DF", x = 80, y = 25 },
			{ role = "MF", x = 50, y = 38 },
			{ role = "MF", x = 30, y = 50 },
			{ role = "MF", x = 70, y = 50 },
			{ role = "MF", x = 50, y = 62 },
			{ role = "FW", x = 35, y = 82 },
			{ role = "FW", x = 65, y = 82 },
		},
	},
	{
		id = "4-4-2-box",
		displayName = "4-4-2 Carré",
		format = "full",
		slots = {
			{ role = "GK", x = 50, y = 8 },
			{ role = "DF", x = 20, y = 25 },
			{ role = "DF", x = 40, y = 25 },
			{ role = "DF", x = 60, y = 25 },
			{ role = "DF", x = 80, y = 25 },
			{ role = "MF", x = 35, y = 42 },
			{ role = "MF", x = 65, y = 42 },
			{ role = "MF", x = 35, y = 58 },
			{ role = "MF", x = 65, y = 58 },
			{ role = "FW", x = 35, y = 82 },
			{ role = "FW", x = 65, y = 82 },
		},
	},
	{
		id = "3-5-2-freedom",
		displayName = "3-5-2 Liberté",
		format = "full",
		slots = {
			{ role = "GK", x = 50, y = 8 },
			{ role = "DF", x = 25, y = 25 },
			{ role = "DF", x = 50, y = 25 },
			{ role = "DF", x = 75, y = 25 },
			{ role = "MF", x = 15, y = 50 },
			{ role = "MF", x = 35, y = 42 },
			{ role = "MF", x = 50, y = 50 },
			{ role = "MF", x = 65, y = 42 },
			{ role = "MF", x = 85, y = 50 },
			{ role = "FW", x = 35, y = 82 },
			{ role = "FW", x = 65, y = 82 },
		},
	},
	{
		id = "4-3-3-triangle",
		displayName = "4-3-3 Triangle",
		format = "full",
		slots = {
			{ role = "GK", x = 50, y = 8 },
			{ role = "DF", x = 20, y = 25 },
			{ role = "DF", x = 40, y = 25 },
			{ role = "DF", x = 60, y = 25 },
			{ role = "DF", x = 80, y = 25 },
			{ role = "MF", x = 35, y = 42 },
			{ role = "MF", x = 65, y = 42 },
			{ role = "MF", x = 50, y = 55 },
			{ role = "FW", x = 25, y = 78 },
			{ role = "FW", x = 50, y = 85 },
			{ role = "FW", x = 75, y = 78 },
		},
	},
	{
		id = "4-3-3-delta",
		displayName = "4-3-3 Delta",
		format = "full",
		slots = {
			{ role = "GK", x = 50, y = 8 },
			{ role = "DF", x = 20, y = 25 },
			{ role = "DF", x = 40, y = 25 },
			{ role = "DF", x = 60, y = 25 },
			{ role = "DF", x = 80, y = 25 },
			{ role = "MF", x = 50, y = 40 },
			{ role = "MF", x = 35, y = 55 },
			{ role = "MF", x = 65, y = 55 },
			{ role = "FW", x = 25, y = 78 },
			{ role = "FW", x = 50, y = 85 },
			{ role = "FW", x = 75, y = 78 },
		},
	},
	{
		id = "4-5-1-balanced",
		displayName = "4-5-1 Équilibre",
		format = "full",
		slots = {
			{ role = "GK", x = 50, y = 8 },
			{ role = "DF", x = 20, y = 25 },
			{ role = "DF", x = 40, y = 25 },
			{ role = "DF", x = 60, y = 25 },
			{ role = "DF", x = 80, y = 25 },
			{ role = "MF", x = 20, y = 45 },
			{ role = "MF", x = 35, y = 55 },
			{ role = "MF", x = 50, y = 45 },
			{ role = "MF", x = 65, y = 55 },
			{ role = "MF", x = 80, y = 45 },
			{ role = "FW", x = 50, y = 82 },
		},
	},
	{
		id = "3-6-1-hexa",
		displayName = "3-6-1 Hexa",
		format = "full",
		slots = {
			{ role = "GK", x = 50, y = 8 },
			{ role = "DF", x = 25, y = 22 },
			{ role = "DF", x = 50, y = 22 },
			{ role = "DF", x = 75, y = 22 },
			{ role = "MF", x = 20, y = 40 },
			{ role = "MF", x = 50, y = 38 },
			{ role = "MF", x = 80, y = 40 },
			{ role = "MF", x = 30, y = 55 },
			{ role = "MF", x = 50, y = 60 },
			{ role = "MF", x = 70, y = 55 },
			{ role = "FW", x = 50, y = 82 },
		},
	},
	{
		id = "5-4-1-double-volante",
		displayName = "5-4-1 Double pivot",
		format = "full",
		slots = {
			{ role = "GK", x = 50, y = 8 },
			{ role = "DF", x = 15, y = 25 },
			{ role = "DF", x = 32, y = 25 },
			{ role = "DF", x = 50, y = 25 },
			{ role = "DF", x = 68, y = 25 },
			{ role = "DF", x = 85, y = 25 },
			{ role = "MF", x = 35, y = 45 },
			{ role = "MF", x = 65, y = 45 },
			{ role = "MF", x = 35, y = 60 },
			{ role = "MF", x = 65, y = 60 },
			{ role = "FW", x = 50, y = 82 },
		},
	},
} :: { Formation }

-- Formation par défaut de chaque format (nouveaux profils et ids invalides).
Formations.DEFAULT = { quick = "q-diamond", full = "4-4-2-diamond" }

Formations.BY_ID = {} :: { [string]: Formation }
for _, formation in Formations.LIST do
	Formations.BY_ID[formation.id] = formation
end

-- Formation valide pour ce format, sinon nil (validation des choix envoyés par le client).
function Formations.get(id: unknown, format: string): Formation?
	if type(id) ~= "string" then
		return nil
	end
	local formation = Formations.BY_ID[id]
	if formation and formation.format == format then
		return formation
	end
	return nil
end

-- Formations proposées pour un format, dans l'ordre d'affichage.
function Formations.forFormat(format: string): { Formation }
	local list = {}
	for _, formation in Formations.LIST do
		if formation.format == format then
			table.insert(list, formation)
		end
	end
	return list
end

return Formations
