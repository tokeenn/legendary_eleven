--!strict
-- Hub du terrain (place des Tilleuls importée de Blender) : points d'interaction des 4 pôles et des
-- stations hors de la place, lumières douces du hub, et déplacements bureau ↔ terrain ↔ Académie d'élite.
-- Le lieu du joueur est l'attribut « Location » ("Office" | "Field" | "Academy").
-- Les stations ne font qu'ouvrir une fiche côté client ; toute action reste validée par son service.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Hub = require(Shared:WaitForChild("Config"):WaitForChild("Hub"))
local AcademyMap = require(Shared:WaitForChild("Academy"):WaitForChild("AcademyMap"))
local StadiumMap = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumMap"))

local OfficeService = require(script.Parent.OfficeService)
local Remotes = require(script.Parent.Remotes)

local COOLDOWN = 1
local LAMP_COLOR = Color3.fromRGB(255, 233, 176)
local SPAWN_COLOR = Color3.fromRGB(38, 230, 255)

local HubService = {}

local lastMove: { [Player]: number } = {}

local function anchorPart(name: string, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.new(1, 1, 1)
	part.CFrame = cframe
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

local function pointLight(parent: Instance, color: Color3, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
end

-- ─── Stations ──────────────────────────────────────────────────────────────

local function addPrompt(part: BasePart, station: Hub.Station, labelOffset: Vector3, guidePosition: Vector3)
	-- Point visé par le faisceau du tutoriel.
	local guide = Instance.new("Attachment")
	guide.Name = "Guide"
	guide.Parent = part
	guide.WorldPosition = guidePosition

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(200, 44)
	-- Le décalage s'applique dans le repère de la pièce : on convertit le décalage voulu (monde).
	billboard.StudsOffsetWorldSpace = part.CFrame:VectorToObjectSpace(labelOffset)
	billboard.MaxDistance = 110
	billboard.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = Font.new(Font.fromEnum(Enum.Font.Oswald).Family, Enum.FontWeight.Bold)
	label.TextScaled = true
	label.TextColor3 = Color3.fromHex("FFFFFF")
	label.TextStrokeColor3 = Color3.fromHex("26324A")
	label.TextStrokeTransparency = 0
	label.Text = if station.soon then station.label .. " · BIENTÔT" else station.label
	label.Parent = billboard

	-- Bouton d'interaction (codes des jeux Roblox : approcher, appuyer).
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = station.action
	prompt.ObjectText = station.label
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Hub.PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt:SetAttribute("StationId", station.id)
	prompt.Parent = part
end

-- Pôle de la place : point d'interaction au bord du pôle, côté centre de la place.
local function buildPole(folder: Folder, station: Hub.Station, frame: CFrame)
	local pole = Hub.part(station.pole :: string)
	if not pole then
		warn(("[Hub] pôle « %s » introuvable."):format(station.pole :: string))
		return
	end
	local ground = frame.Position.Y
	local center = Vector3.new(pole.Position.X, ground, pole.Position.Z)
	local towardCenter = Vector3.new(frame.Position.X - center.X, 0, frame.Position.Z - center.Z).Unit
	local position = center + towardCenter * (pole.Size.X * 0.5 + 2) + Vector3.new(0, 0.5, 0)
	local part = anchorPart(station.id, CFrame.lookAt(position, center))
	part:SetAttribute("StationId", station.id)
	-- Titre au-dessus du centre du pôle (pas au-dessus du point d'interaction, au bord).
	addPrompt(
		part,
		station,
		(center - position) + Vector3.new(0, pole.Size.Y + 2, 0),
		position + Vector3.new(0, 0.5, 0)
	)
	part.Parent = folder

	-- Lumière colorée douce du pôle (10 studs de haut).
	local glow = anchorPart(station.id .. "_Glow", CFrame.new(center + Vector3.new(0, 10, 0)))
	pointLight(glow, station.color, 18, 1.2)
	glow.Parent = folder
end

-- Station hors de la place (entraînement, Académie) : anneau lumineux au sol.
local function buildRing(folder: Folder, station: Hub.Station, frame: CFrame)
	local base = Hub.toWorld(frame, station.offset or Vector3.zero)
	local flat = CFrame.Angles(0, 0, math.rad(90)) -- cylindre couché = disque au sol

	local ring = Instance.new("Part")
	ring.Name = station.id .. "_Ring"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.3, 14, 14)
	ring.CFrame = CFrame.new(base + Vector3.new(0, 0.15, 0)) * flat
	ring.Color = station.color
	ring.Material = Enum.Material.Neon
	ring.Anchored = true
	ring.CanCollide = false
	ring.CastShadow = false
	ring.Parent = folder

	local pad = Instance.new("Part")
	pad.Name = station.id
	pad.Shape = Enum.PartType.Cylinder
	pad.Size = Vector3.new(0.5, 12, 12)
	pad.CFrame = CFrame.new(base + Vector3.new(0, 0.25, 0)) * flat
	pad.Color = Color3.fromHex("FFFFFF")
	pad.Material = Enum.Material.SmoothPlastic
	pad.Anchored = true
	pad.CanCollide = true
	pad:SetAttribute("StationId", station.id)
	addPrompt(pad, station, Vector3.new(0, 9, 0), base + Vector3.new(0, 1, 0))
	pad.Parent = folder
end

local function buildHub()
	local frame = Hub.frame()
	if not frame then
		warn("[Hub] place du hub introuvable (Workspace.Tilleuls.Hub) : pas de stations.")
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Hub"
	for _, station in Hub.STATIONS do
		if station.pole then
			buildPole(folder, station, frame)
		else
			buildRing(folder, station, frame)
		end
	end

	-- Lampadaires (lumière chaude) et cristal d'apparition (cyan).
	for i, lamp in Hub.LAMPS do
		local holder = anchorPart("Lamp_" .. i, CFrame.new(Hub.toWorld(frame, lamp)))
		pointLight(holder, LAMP_COLOR, 12, 1)
		holder.Parent = folder
	end
	local spawnGlow = anchorPart("Spawn_Glow", CFrame.new(frame.Position + Vector3.new(0, 9, 0)))
	pointLight(spawnGlow, SPAWN_COLOR, 18, 1.2)
	spawnGlow.Parent = folder

	folder.Parent = workspace
end

-- ─── Déplacements ──────────────────────────────────────────────────────────

local function leaveSeat(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local seatPart = humanoid.SeatPart
		if seatPart then
			local weld = seatPart:FindFirstChild("SeatWeld")
			if weld then
				weld:Destroy()
			end
		end
		humanoid.Sit = false
		humanoid.UseJumpPower = true
		humanoid.JumpPower = 50
	end
end

-- Le client possède physiquement son personnage : c'est lui qui le déplace (le serveur écrasé sinon).
-- Le serveur valide, libère le fauteuil, précharge la zone d'arrivée, puis renvoie la destination.
local function fieldDestination(player: Player): CFrame?
	local target = Hub.arrivalCFrame()
	if not target then
		return nil
	end
	local destination = target + Vector3.new(math.random(-4, 4), 0, math.random(-4, 4))
	pcall(function()
		player:RequestStreamAroundAsync(destination.Position, 4)
	end)
	return destination
end

function HubService.start()
	buildHub()

	Remotes.GoTo.OnServerInvoke = function(player: Player, location: unknown)
		if
			location ~= "Field"
			and location ~= "Office"
			and location ~= "Academy"
			and location ~= "Stadium"
		then
			return { ok = false, error = "invalid" }
		end
		local now = os.clock()
		if now - (lastMove[player] or 0) < COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastMove[player] = now
		if location == "Academy" or location == "Stadium" then
			local destination = if location == "Academy"
				then AcademyMap.spawnCFrame()
				else StadiumMap.spawnCFrame()
			if not destination then
				return { ok = false, error = if location == "Academy" then "no_academy" else "no_stadium" }
			end
			pcall(function()
				player:RequestStreamAroundAsync(destination.Position, 4)
			end)
			if player.Character then
				leaveSeat(player.Character)
			end
			player:SetAttribute("Location", location)
			return { ok = true, destination = destination }
		end
		if location == "Field" then
			local destination = fieldDestination(player)
			if not destination then
				return { ok = false, error = "no_field" }
			end
			if player.Character then
				leaveSeat(player.Character)
			end
			player:SetAttribute("Location", "Field")
			return { ok = true, destination = destination }
		end
		player:SetAttribute("Location", "Office")
		OfficeService.seatPlayer(player)
		return { ok = true }
	end

	Players.PlayerRemoving:Connect(function(player)
		lastMove[player] = nil
	end)
end

return HubService
