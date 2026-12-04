--!strict
-- Hub des joueurs (place ronde au centre du terrain des Tilleuls, importée de Blender : build_hub.py).
-- Le bureau est le point d'apparition (gestion) ; le terrain est le hub partagé (invocation, matchs…).
-- Géométrie dans Workspace.Tilleuls.Hub, hologrammes dans Workspace.Tilleuls.HubHolo.
-- Positions « hub » = mètres Blender relatifs au centre de la place (x est, y nord vers l'école, z haut),
-- converties en monde par Hub.toWorld à partir du repère calculé sur les pôles importés.

export type Location = "Office" | "Field" | "Academy" | "Stadium"
export type StationId = "invocation" | "tactics" | "cosmetics" | "match" | "training" | "bus"

export type Station = {
	id: StationId,
	label: string, -- titre affiché au-dessus de la station
	action: string, -- texte du bouton d'interaction
	pole: string?, -- pièce du hub importé qui porte la station (sinon : anneau construit au sol)
	offset: Vector3?, -- stations hors de la place : position hub (mètres)
	color: Color3, -- couleur du pôle
	soon: boolean?, -- pas encore disponible
}

local Hub = {}

Hub.MAP_NAME = "Lobby"
Hub.GEOMETRY = "Hub"
Hub.HOLO = "HubHolo"
Hub.SPAWN_MARKER = "HubSpawn"
Hub.PLAZA = "Hub_Plaza"
Hub.METER = 3.571 -- studs par mètre Blender
-- Origine du lobby de nuit « Place des Légendes » (place 60 × 40 m, loin du collège des Tilleuls).
Hub.LOBBY_ORIGIN = Vector3.new(4000, 54.582, 4000)

-- Pôles de build_hub.py : les pièces importées servent de repère (nord = côté Invocation / Tactiques).
Hub.POLE_INVOCATION = "Hub_Invocation"
Hub.POLE_TACTICS = "Hub_Tactiques"
Hub.POLE_COSMETICS = "Hub_Cosmetiques"
Hub.POLE_MATCH = "Hub_MatchAmical"

Hub.STATIONS = {
	{
		id = "invocation",
		label = "INVOCATION",
		action = "Ouvrir",
		pole = Hub.POLE_INVOCATION,
		color = Color3.fromRGB(255, 41, 51),
	},
	{
		id = "tactics",
		label = "TACTIQUES",
		action = "Ouvrir",
		pole = Hub.POLE_TACTICS,
		color = Color3.fromRGB(38, 255, 115),
	},
	{
		id = "cosmetics",
		label = "COSMÉTIQUES",
		action = "Ouvrir",
		pole = Hub.POLE_COSMETICS,
		color = Color3.fromRGB(158, 77, 255),
		soon = true,
	},
	{
		id = "match",
		label = "MATCH AMICAL",
		action = "Ouvrir",
		pole = Hub.POLE_MATCH,
		color = Color3.fromRGB(255, 184, 46),
	},
	{
		id = "training",
		label = "ENTRAÎNEMENT",
		action = "S'entraîner",
		offset = Vector3.new(36, -26, 0),
		color = Color3.fromHex("5FA394"),
	},
} :: { Station }

Hub.BY_ID = {} :: { [StationId]: Station }
for _, station in Hub.STATIONS do
	Hub.BY_ID[station.id] = station
end

-- Icônes v2 des stations (Config/UIImages, clés station_*) ; le bus n'est pas une Station.
Hub.STATION_ICON = {
	invocation = "station_invocation",
	tactics = "station_tactiques",
	cosmetics = "station_cosmetiques",
	match = "station_match_amical",
	training = "station_entrainement",
	bus = "station_bus",
} :: { [string]: string }

-- Zones des stations : y entrer déclenche l'action (plus de touche E).
Hub.ZONE_RADIUS = 8 -- studs
Hub.BUS_ZONE_RADIUS = 6 -- studs, devant la porte du bus

-- Plus de lampadaires générés : le lobby de nuit a ses 96 lumières (Config/LobbyLights).
Hub.LAMPS = {} :: { Vector3 }

local function geometry(): Instance?
	local map = workspace:FindFirstChild(Hub.MAP_NAME)
	return if map then map:FindFirstChild(Hub.GEOMETRY) else nil
end

function Hub.part(name: string): BasePart?
	local folder = geometry()
	local part = if folder then folder:FindFirstChild(name) else nil
	return if part and part:IsA("BasePart") then part else nil
end

-- Repère du hub : origine au centre du dessus de la place, X = est, Y = haut, Z = sud.
function Hub.frame(): CFrame?
	local plaza = Hub.part(Hub.PLAZA)
	local north, cosmetics, match =
		Hub.part(Hub.POLE_INVOCATION), Hub.part(Hub.POLE_COSMETICS), Hub.part(Hub.POLE_MATCH)
	if plaza and north and cosmetics and match then
		local origin = plaza.Position + Vector3.new(0, plaza.Size.Y / 2, 0)
		local eastVector = match.Position - cosmetics.Position
		local east = Vector3.new(eastVector.X, 0, eastVector.Z).Unit
		return CFrame.fromMatrix(origin, east, Vector3.yAxis)
	end
	-- Nouveau lobby (import Coeur/Ville/Fond) : les repères d'origine ne sont plus dans la map,
	-- on retombe sur l'origine connue pour que HubService construise les stations.
	-- Repli = centre de la place (repère Hub_Plaza du lobby réimporté, 71 studs au nord de l'origine), pour que
	-- l'arrivée regarde la place même si les repères ne sont pas encore streamés chez le client.
	if Hub.MAP_NAME == "Lobby" and workspace:FindFirstChild("Lobby") then
		return CFrame.new(Hub.LOBBY_ORIGIN + Vector3.new(0, 0, 71))
	end
	return nil
end

-- Position hub (mètres Blender relatifs au centre : x est, y nord, z haut) → monde.
function Hub.toWorld(frame: CFrame, hubMeters: Vector3): Vector3
	return frame:PointToWorldSpace(Vector3.new(hubMeters.X, hubMeters.Z, -hubMeters.Y) * Hub.METER)
end

-- Centre de la place, au niveau du sol.
function Hub.center(): Vector3?
	local frame = Hub.frame()
	return if frame then frame.Position else nil
end

Hub.BUS_POINT = "Bus_TravelPoint" -- repère devant la porte du bus (bouton « Monter dans le bus »)

-- Arrivée au terrain : devant la porte du bus garé au centre de la place, dos au bus (face à l'allée).
function Hub.arrivalCFrame(): CFrame?
	local frame = Hub.frame()
	if not frame then
		return nil
	end
	local marker = Hub.part(Hub.SPAWN_MARKER)
	local position = if marker
		then marker.Position + Vector3.new(0, 3, 0)
		else frame.Position + Vector3.new(14, 3, 3)
	-- Face à la place (le spawn est au bord sud, la place au nord) : le joueur voit le lobby en arrivant.
	return CFrame.lookAt(position, Vector3.new(frame.Position.X, position.Y, frame.Position.Z))
end

return Hub
