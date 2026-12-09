--!strict
-- Validation de proximité d'une station du terrain, côté serveur (ne jamais faire confiance au client).
-- Les stations sont les pièces portant l'attribut « StationId », rangées dans Workspace.Hub (HubService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Hub = require(Config:WaitForChild("Hub"))
local TrainingDrills = require(Config:WaitForChild("TrainingDrills"))

local PlayerData = require(script.Parent.PlayerData)

local StationCheck = {}

-- Le joueur est-il au terrain et à portée de la station `id` ?
-- `margin` = studs de tolérance au-delà du rayon de la zone (latence, déplacement autorisé).
function StationCheck.at(player: Player, id: string, margin: number?): boolean
	-- Le pôle Entraînement fait partie des ateliers : caché (et refusé) tant que la demi-finale n'est pas passée.
	if id == "training" then
		local data = PlayerData.get(player)
		if not data or not TrainingDrills.ateliersOpen(data.questLog.done) then
			return false
		end
	end
	local location = player:GetAttribute("Location")
	if location ~= "Field" and location ~= "Academy" and location ~= "Stadium" and location ~= "Nova" then
		return false
	end
	local station: BasePart?
	if location == "Nova" then
		-- Stade Invasion Nova : point de match posé dans la carte (StationId = "match").
		local maps = workspace:FindFirstChild("Maps")
		local map = if maps then maps:FindFirstChild("InvasionNova") else nil
		local found = if map then map:FindFirstChild("Nova_MatchPoint") else nil
		if found and found:IsA("BasePart") then
			station = found :: BasePart
		end
	elseif id == "bus" then
		-- Le repère du bus vit à côté du modèle TeamBus, pas dans le dossier des stations.
		station = Hub.part(Hub.BUS_POINT)
	else
		local folder = workspace:FindFirstChild("Hub")
		local found = if folder then folder:FindFirstChild(id) else nil
		if found and found:IsA("BasePart") then
			station = found :: BasePart
		end
	end
	local character = player.Character
	local foundRoot = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local root: BasePart? = if foundRoot and foundRoot:IsA("BasePart") then foundRoot :: BasePart else nil
	if not station or not root then
		return false
	end
	local radius = if id == "bus" then Hub.BUS_ZONE_RADIUS else Hub.ZONE_RADIUS
	local offset = root.Position - station.Position
	return Vector3.new(offset.X, 0, offset.Z).Magnitude <= radius + (margin or 0)
end

return StationCheck
