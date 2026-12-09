--!strict
-- PNJ interactifs (créateur, 2026-12-06 / 12-07) : la manager (quêtes) et le PNJ des routes (trois exemplaires).
-- `location` = attribut « Location » du joueur ; `position` = pied du PNJ ; le serveur revalide la distance avant
-- de faire avancer une quête « talk » (remote TalkToNpc). `dialogue` = clé de Config/NpcDialogues.DIALOGUES.
-- Les PNJ des routes reprennent les positions et les routes (`routeIds`) de Routes.KEEPERS.

local Routes = require(script.Parent.Routes)

export type Npc = {
	id: string,
	dialogue: string,
	location: string,
	position: Vector3?,
	facing: Vector3?,
	routeId: string?, -- route que ce PNJ ouvre ("college" | "grand_stade") ; nil = plusieurs (lobby) ou aucune
	routeIds: { string }?, -- routes proposées par ce PNJ (Routes.KEEPERS.routes) ; nil = PNJ sans routes
	routes: boolean, -- PNJ des routes
}

local Npcs = {}

-- Distance max (studs) pour parler à un PNJ.
Npcs.RANGE = 14

local function keeper(keeperId: string): Routes.Keeper
	for _, k in Routes.KEEPERS do
		if k.id == keeperId then
			return k
		end
	end
	error("PNJ des routes inconnu : " .. keeperId)
end

local college = keeper("keeper_college")
local lobby = keeper("keeper_lobby")
local stade = keeper("keeper_stade")

Npcs.LIST = {
	{
		id = "manager",
		dialogue = "manager",
		location = "College",
		-- Terrain d'entraînement du Collège des Tilleuls (sol vérifié par raycast dans Studio).
		position = Vector3.new(-80, 54.45, 722),
		facing = Vector3.new(-1, 0, 0),
		routes = false,
	},
	{
		id = "routes_college",
		dialogue = "routes",
		location = college.location,
		position = college.position,
		facing = college.facing,
		routeId = "college",
		routeIds = college.routes,
		routes = true,
	},
	{
		id = "routes_stade",
		dialogue = "routes",
		location = stade.location,
		position = stade.position,
		facing = stade.facing,
		routeId = "grand_stade",
		routeIds = stade.routes,
		routes = true,
	},
	{
		id = "routes_lobby",
		dialogue = "routes",
		location = lobby.location,
		position = lobby.position,
		facing = lobby.facing,
		routeId = nil,
		routeIds = lobby.routes,
		routes = true,
	},
} :: { Npc }

Npcs.BY_ID = {} :: { [string]: Npc }
for _, npc in Npcs.LIST do
	Npcs.BY_ID[npc.id] = npc
end

function Npcs.get(id: unknown): Npc?
	return if type(id) == "string" then Npcs.BY_ID[id] else nil
end

-- Le coach est-il assez près de ce PNJ (lieu et distance) ?
function Npcs.near(npc: Npc, location: unknown, position: Vector3): boolean
	local at = npc.position
	return at ~= nil and npc.location == location and (position - at).Magnitude <= Npcs.RANGE + 6
end

return Npcs
