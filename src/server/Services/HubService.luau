--!strict
-- Hub du terrain : construit les stations autour du terrain des Tilleuls et gère les déplacements
-- bureau ↔ terrain. Le lieu du joueur est l'attribut « Location » ("Office" | "Field").
-- Les stations ne font qu'ouvrir une fiche côté client ; toute action reste validée par son service.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hub = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Hub"))

local OfficeService = require(script.Parent.OfficeService)
local Remotes = require(script.Parent.Remotes)

local COOLDOWN = 1

local HubService = {}

local lastMove: { [Player]: number } = {}

local function pitch(): BasePart?
	local map = workspace:FindFirstChild(Hub.MAP_NAME)
	local part = if map then map:FindFirstChild(Hub.PITCH_PART, true) else nil
	return if part and part:IsA("BasePart") then part else nil
end

local function groundY(pitchPart: BasePart): number
	return pitchPart.Position.Y + pitchPart.Size.Y / 2
end

local function arrivalCFrame(): CFrame?
	local p = pitch()
	if not p then
		return nil
	end
	local position = Vector3.new(p.Position.X, groundY(p), p.Position.Z) + Hub.ARRIVAL_OFFSET
	return CFrame.lookAt(position, position + Vector3.new(0, 0, 1)) -- face au terrain
end

-- ─── Stations ──────────────────────────────────────────────────────────────

local function buildStation(folder: Folder, station: Hub.Station, center: Vector3)
	local base = center + station.offset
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
	pad.Parent = folder

	-- Point visé par le faisceau du tutoriel.
	local guide = Instance.new("Attachment")
	guide.Name = "Guide"
	guide.WorldPosition = base + Vector3.new(0, 1, 0)
	guide.Parent = pad

	-- Titre flottant au-dessus de la station.
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(240, 56)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 9, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 260
	billboard.Parent = pad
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
	prompt.Parent = pad
end

local function buildStations()
	local p = pitch()
	if not p then
		warn("[Hub] carte « Tilleuls » ou pelouse introuvable : pas de stations.")
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Hub"
	local center = Vector3.new(p.Position.X, groundY(p), p.Position.Z)
	for _, station in Hub.STATIONS do
		buildStation(folder, station, center)
	end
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

local function placeOnField(player: Player)
	local character = player.Character
	local target = arrivalCFrame()
	if not character or not target then
		return
	end
	local spread = Vector3.new(math.random(-6, 6), 0, math.random(-3, 3))
	local destination = target + spread
	-- Streaming : la zone d'arrivée est chargée chez le joueur avant le déplacement (pas de retard ni de chute).
	pcall(function()
		player:RequestStreamAroundAsync(destination.Position, 5)
	end)
	leaveSeat(character)
	task.wait() -- le personnage quitte le fauteuil avant d'être déplacé
	character:PivotTo(destination)
end

function HubService.start()
	buildStations()

	Remotes.GoTo.OnServerInvoke = function(player: Player, location: unknown)
		if location ~= "Field" and location ~= "Office" then
			return { ok = false, error = "invalid" }
		end
		local now = os.clock()
		if now - (lastMove[player] or 0) < COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastMove[player] = now
		if location == "Field" then
			if not arrivalCFrame() then
				return { ok = false, error = "no_field" }
			end
			player:SetAttribute("Location", "Field")
			task.spawn(placeOnField, player)
		else
			player:SetAttribute("Location", "Office")
			OfficeService.seatPlayer(player)
		end
		return { ok = true }
	end

	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			if player:GetAttribute("Location") == "Field" then
				task.defer(placeOnField, player)
			end
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastMove[player] = nil
	end)
end

return HubService
