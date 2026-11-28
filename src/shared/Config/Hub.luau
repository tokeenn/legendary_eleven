--!strict
-- Hub des joueurs (place ronde au centre du terrain des Tilleuls, importée de Blender : build_hub.py).
-- Le bureau est le point d'apparition (gestion) ; le terrain est le hub partagé (invocation, matchs…).
-- Géométrie dans Workspace.Tilleuls.Hub, hologrammes dans Workspace.Tilleuls.HubHolo.
-- Positions « hub » = mètres Blender relatifs au centre de la place (x est, y nord vers l'école, z haut),
-- converties en monde par Hub.toWorld à partir du repère calculé sur les pôles importés.

export type Location = "Office" | "Field" | "Academy" | "Stadium"
export type StationId = "invocation" | "tactics" | "cosmetics" | "match" | "training" | "academy" | "stadium"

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

Hub.MAP_NAME = "Tilleuls"
Hub.GEOMETRY = "Hub"
Hub.HOLO = "HubHolo"
Hub.SPAWN_MARKER = "HubSpawn"
Hub.PLAZA = "Hub_Plaza"
Hub.METER = 3.571 -- studs par mètre Blender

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
	{
		id = "academy",
		label = "ACADÉMIE D'ÉLITE",
		action = "Visiter",
		offset = Vector3.new(-36, -26, 0),
		color = Color3.fromHex("2E4A7D"),
	},
	{
		id = "stadium",
		label = "STADE NATIONAL",
		action = "Visiter",
		offset = Vector3.new(-36, 26, 0),
		color = Color3.fromRGB(212, 163, 59),
	},
} :: { Station }

Hub.BY_ID = {} :: { [StationId]: Station }
for _, station in Hub.STATIONS do
	Hub.BY_ID[station.id] = station
end

Hub.PROMPT_DISTANCE = 16 -- studs

-- Lampadaires de la place (build_hub.py : un emplacement sur deux du pourtour, hors allée d'entrée).
Hub.LAMPS = {} :: { Vector3 }
for i = 0, 11 do
	local a = 2 * math.pi * (i + 0.5) / 12
	if i % 2 == 1 and math.sin(a) >= -0.9 then
		table.insert(Hub.LAMPS, Vector3.new(22.6 * math.cos(a), 22.6 * math.sin(a), 4.35))
	end
end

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
	if not plaza or not north or not cosmetics or not match then
		return nil
	end
	local origin = plaza.Position + Vector3.new(0, plaza.Size.Y / 2, 0)
	local eastVector = match.Position - cosmetics.Position
	local east = Vector3.new(eastVector.X, 0, eastVector.Z).Unit
	return CFrame.fromMatrix(origin, east, Vector3.yAxis)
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

Hub.ARRIVAL_BACK = 14 -- studs au sud du socle d'apparition (hors du cristal), face au nord

-- Arrivée au terrain : devant le socle d'apparition au centre de la place, face au nord (Invocation).
function Hub.arrivalCFrame(): CFrame?
	local frame = Hub.frame()
	local marker = Hub.part(Hub.SPAWN_MARKER)
	if not frame or not marker then
		return nil
	end
	local position = marker.Position + frame.ZVector * Hub.ARRIVAL_BACK + Vector3.new(0, 3, 0)
	return CFrame.lookAt(position, position - frame.ZVector)
end

return Hub
