--!strict
-- Hub du terrain (campus des Tilleuls) : lieux du joueur et stations autour du terrain.
-- Le bureau est le point d'apparition (gestion) ; le terrain est le hub partagé (invocation, matchs…).
-- Positions en studs, relatives au centre de la pelouse « Pitch_Grass » (école vers +Z),
-- sur la bordure pavée autour de la pelouse (zones dégagées, sans arbres ni haies).

export type Location = "Office" | "Field"
export type StationId = "invocation" | "match" | "training" | "cosmetics"

export type Station = {
	id: StationId,
	label: string, -- titre affiché au-dessus de la station
	action: string, -- texte du bouton d'interaction
	offset: Vector3, -- par rapport au centre de la pelouse
	color: Color3, -- couleur de l'anneau (palette « Campus »)
	soon: boolean?, -- pas encore disponible
}

local Hub = {}

Hub.MAP_NAME = "Tilleuls"
Hub.PITCH_PART = "Pitch_Grass"

-- Arrivée au terrain : au bout de l'allée, face au terrain.
Hub.ARRIVAL_OFFSET = Vector3.new(0, 3, -160)

Hub.STATIONS = {
	{
		id = "invocation",
		label = "INVOCATION",
		action = "Recruter",
		offset = Vector3.new(-62, 0, -136),
		color = Color3.fromHex("E86A92"),
	},
	{
		id = "cosmetics",
		label = "COSMÉTIQUES",
		action = "Voir",
		offset = Vector3.new(62, 0, -136),
		color = Color3.fromHex("9CC3DB"),
		soon = true,
	},
	{
		id = "match",
		label = "MATCH",
		action = "Jouer",
		offset = Vector3.new(0, 0, 0),
		color = Color3.fromHex("4FA34A"),
	},
	{
		id = "training",
		label = "ENTRAÎNEMENT",
		action = "S'entraîner",
		offset = Vector3.new(214, 0, -90),
		color = Color3.fromHex("5FA394"),
	},
} :: { Station }

Hub.BY_ID = {} :: { [StationId]: Station }
for _, station in Hub.STATIONS do
	Hub.BY_ID[station.id] = station
end

Hub.PROMPT_DISTANCE = 16 -- studs

-- Pelouse du terrain dans la carte (sert de repère à tout le hub).
function Hub.pitch(): BasePart?
	local map = workspace:FindFirstChild(Hub.MAP_NAME)
	local part = if map then map:FindFirstChild(Hub.PITCH_PART, true) else nil
	return if part and part:IsA("BasePart") then part else nil
end

-- Centre du terrain, au niveau du sol.
function Hub.center(): Vector3?
	local p = Hub.pitch()
	return if p then Vector3.new(p.Position.X, p.Position.Y + p.Size.Y / 2, p.Position.Z) else nil
end

-- Point d'arrivée au terrain (au bout de l'allée, face au terrain).
function Hub.arrivalCFrame(): CFrame?
	local center = Hub.center()
	if not center then
		return nil
	end
	local position = center + Hub.ARRIVAL_OFFSET
	return CFrame.lookAt(position, position + Vector3.new(0, 0, 1))
end

return Hub
