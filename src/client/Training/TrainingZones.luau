--!strict
-- TRAIN-001 : zones des 7 ateliers de la pelouse des Tilleuls. Entrer dans la zone d'un atelier ouvre son panneau
-- (comme les stations du hub), avec un anneau à la couleur de la stat, un disque qui respire et le nom de l'atelier.
-- Actif seulement quand le joueur est au collège (attribut Location = "College") ; il faut ressortir pour redéclencher.
-- Cachées tant que la demi-finale n'est pas passée (attribut AteliersOpen, posé par QuestService ; le serveur refuse aussi).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PlayerStats = require(Shared:WaitForChild("Config"):WaitForChild("PlayerStats"))
local ClubName = require(Shared:WaitForChild("ClubName"))
local TrainingDrills = require(Shared:WaitForChild("Config"):WaitForChild("TrainingDrills"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local player = Players.LocalPlayer
local color = Theme.Color

local CHECK_EVERY = 0.15 -- s
local EXIT_MARGIN = 3 -- studs au-delà du rayon pour « sortir »
local ENTER_DELAY = 0.25 -- s avant le remplissage
local FILL_TIME = 0.25 -- s
local RING_SEGMENTS = 16
local RING_THICKNESS = 0.22
local RING_HEIGHT = 0.06
local LABEL_HEIGHT = 5.2

type Zone = {
	drill: TrainingDrills.Drill,
	center: Vector3,
	radius: number,
	ring: { BasePart },
	disc: BasePart,
	billboard: BillboardGui,
	bar: Frame,
	inside: boolean,
	pendingUntil: number?,
	token: number,
	hidden: boolean, -- ateliers pas encore ouverts : anneau, disque et étiquette invisibles
}

local TrainingZones = {}

local builtFor: Instance? = nil
local zones: { Zone } = {}
local holder: Folder? = nil

local function makeZone(drill: TrainingDrills.Drill, cframe: CFrame, folder: Folder): Zone
	local center = Vector3.new(cframe.Position.X, cframe.Position.Y, cframe.Position.Z)
	local radius = drill.zoneRadius
	local ring: { BasePart } = {}
	local arc = 2 * math.pi * radius / RING_SEGMENTS
	for i = 0, RING_SEGMENTS - 1 do
		local angle = 2 * math.pi * i / RING_SEGMENTS
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
		local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		local segment = Instance.new("Part")
		segment.Name = "TrainRing_" .. drill.id
		segment.Anchored = true
		segment.CanCollide = false
		segment.CanQuery = false
		segment.CanTouch = false
		segment.CastShadow = false
		segment.Material = Enum.Material.Neon
		segment.Color = drill.color
		segment.Transparency = 0.35
		segment.Size = Vector3.new(RING_THICKNESS, RING_HEIGHT, arc + 0.06)
		segment.CFrame = CFrame.lookAt(
			center + offset + Vector3.new(0, RING_HEIGHT / 2, 0),
			center + offset + tangent + Vector3.new(0, RING_HEIGHT / 2, 0)
		)
		segment.Parent = folder
		ring[i] = segment
	end

	local disc = Instance.new("Part")
	disc.Name = "TrainDisc_" .. drill.id
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Material = Enum.Material.Neon
	disc.Color = drill.color
	disc.Transparency = 0.88
	disc.Size = Vector3.new(RING_HEIGHT, radius * 2, radius * 2)
	disc.CFrame = CFrame.new(center + Vector3.new(0, RING_HEIGHT / 2 + 0.01, 0))
		* CFrame.Angles(0, 0, math.rad(90))
	disc.Parent = folder

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "TrainLabel_" .. drill.id
	billboard.Size = UDim2.fromOffset(230, 46)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, LABEL_HEIGHT, 0)
	billboard.AlwaysOnTop = false -- plus visibles à travers les murs du bureau
	billboard.MaxDistance = 70
	billboard.Enabled = false
	billboard.Parent = folder

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 24)
	label.FontFace = Theme.Font.world
	label.TextScaled = true
	label.TextColor3 = drill.color
	label.TextStrokeColor3 = color.night
	label.TextStrokeTransparency = 0.1
	label.Text = "ATELIER · " .. ClubName.upper(PlayerStats.DISPLAY_NAME[drill.stat])
	label.Parent = billboard

	local barBack = Instance.new("Frame")
	barBack.AnchorPoint = Vector2.new(0.5, 0)
	barBack.Position = UDim2.fromOffset(115, 28)
	barBack.Size = UDim2.fromOffset(120, 4)
	barBack.BackgroundColor3 = color.night
	barBack.BackgroundTransparency = 0.35
	barBack.BorderSizePixel = 0
	barBack.ZIndex = 2
	barBack.Parent = billboard
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = barBack
	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromScale(0, 1)
	bar.BackgroundColor3 = drill.color
	bar.BorderSizePixel = 0
	bar.Parent = barBack

	return {
		drill = drill,
		center = center,
		radius = radius,
		ring = ring,
		disc = disc,
		billboard = billboard,
		bar = bar,
		inside = false,
		pendingUntil = nil,
		token = 0,
		hidden = false,
	}
end

-- Construit les zones quand la carte des Tilleuls est là (elle peut arriver après le client).
local function ensureZones()
	local map = workspace:FindFirstChild(TrainingDrills.MAP_NAME)
	if map == builtFor then
		return
	end
	if not map then
		return
	end
	local previous = holder
	if previous then
		previous:Destroy()
	end
	table.clear(zones)
	local folder = Instance.new("Folder")
	folder.Name = "TrainingZones_Client"
	folder.Parent = workspace
	holder = folder
	builtFor = map

	for _, drill in TrainingDrills.LIST do
		local cframe = TrainingDrills.worldCFrame(drill)
		if cframe then
			table.insert(zones, makeZone(drill, cframe, folder))
		end
	end
end

local function setRing(zone: Zone, transparency: number)
	for _, segment in zone.ring do
		segment.Transparency = transparency
	end
end

local function fillBar(zone: Zone, stillValid: () -> boolean, done: () -> ())
	zone.bar.Size = UDim2.fromScale(0, 1)
	local steps = 10
	for i = 1, steps do
		task.wait(FILL_TIME / steps)
		if not stillValid() then
			zone.bar.Size = UDim2.fromScale(0, 1)
			return
		end
		zone.bar.Size = UDim2.fromScale(i / steps, 1)
	end
	zone.bar.Size = UDim2.fromScale(0, 1)
	if stillValid() then
		done()
	end
end

-- `onEnter(drillId)` ouvre le panneau de l'atelier ; `isBlocked()` empêche le déclenchement.
function TrainingZones.start(onEnter: (drillId: string) -> (), isBlocked: (() -> boolean)?)
	task.spawn(function()
		local elapsed = 0
		RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed < CHECK_EVERY then
				return
			end
			elapsed = 0

			ensureZones()
			if #zones == 0 then
				return
			end

			local active = player:GetAttribute("Location") == "College"
			local character = player.Character
			local found = if character then character:FindFirstChild("HumanoidRootPart") else nil
			local root: BasePart? = if found and found:IsA("BasePart") then found :: BasePart else nil
			local blocked = isBlocked ~= nil and isBlocked()
			local now = os.clock()
			local breathe = 1 + 0.04 * math.sin(now * 2 * math.pi / 2.5)
			local open = player:GetAttribute("AteliersOpen") == true

			for _, zone in zones do
				if not open then
					if not zone.hidden then
						zone.hidden = true
						zone.inside = false
						zone.pendingUntil = nil
						zone.token += 1
						zone.billboard.Enabled = false
						zone.bar.Size = UDim2.fromScale(0, 1)
						setRing(zone, 1)
						zone.disc.Transparency = 1
					end
					continue
				elseif zone.hidden then
					zone.hidden = false
					setRing(zone, 0.35)
					zone.disc.Transparency = 0.88
				end
				if not active or not root then
					zone.inside = false
					zone.pendingUntil = nil
					zone.token += 1
					zone.billboard.Enabled = false
					zone.bar.Size = UDim2.fromScale(0, 1)
					setRing(zone, 0.35)
					continue
				end

				zone.disc.Size =
					Vector3.new(RING_HEIGHT, zone.radius * 2 * breathe, zone.radius * 2 * breathe)
				local offset = root.Position - zone.center
				local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude

				if not zone.inside and distance <= zone.radius then
					zone.inside = true
					zone.billboard.Enabled = true
					setRing(zone, 0)
					zone.pendingUntil = if blocked then nil else now + ENTER_DELAY
				elseif zone.inside and distance > zone.radius + EXIT_MARGIN then
					zone.inside = false
					zone.pendingUntil = nil
					zone.token += 1
					zone.bar.Size = UDim2.fromScale(0, 1)
					zone.billboard.Enabled = false
					setRing(zone, 0.35)
				end

				local due = zone.pendingUntil
				if due and now >= due then
					zone.pendingUntil = nil
					if blocked then
						continue
					end
					local token = zone.token + 1
					zone.token = token
					local drillId = zone.drill.id
					task.spawn(function()
						fillBar(zone, function()
							return zone.token == token and zone.inside
						end, function()
							if zone.inside and (isBlocked == nil or not isBlocked()) then
								onEnter(drillId)
							end
						end)
					end)
				end
			end
		end)
	end)
end

return TrainingZones
