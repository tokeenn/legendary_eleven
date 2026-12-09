--!strict
-- Zones des stations du hub (DA Gala) : entrer dans la zone d'une station déclenche son action
-- automatiquement (plus de touche E). Il faut ressortir de la zone pour la redéclencher.
-- • Anneau fin doré au sol (segments) + disque intérieur très léger à la couleur du pôle qui « respire ».
-- • Délai d'entrée de 0,25 s (on ne déclenche pas en traversant en courant) puis barre de remplissage 0,25 s.
-- • Aucun déclenchement pendant une fiche ouverte, une cinématique, un voyage, ou si le joueur est assis.
-- Les stations sont les pièces portant l'attribut « StationId » (Workspace.Hub et les bus des cartes).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName"))
local RunService = game:GetService("RunService")

local Hub = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Hub"))
local UIImages =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UIImages"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local player = Players.LocalPlayer

local CHECK_EVERY = 0.1 -- secondes
local EXIT_MARGIN = 3 -- studs au-delà du rayon pour « sortir » (évite les déclenchements en rafale au bord)
local ENTER_DELAY = 0.25 -- s avant de lancer le remplissage
local FILL_TIME = 0.25 -- s de barre de remplissage avant l'action
local RING_SEGMENTS = 16
local GOLD = Color3.fromHex("D9BE86")
local RING_THICKNESS = 0.18
local RING_HEIGHT = 0.06

local StationZones = {}

type Visual = {
	ringParts: { BasePart },
	ringModel: Model,
	disc: BasePart,
	label: BillboardGui,
	barFill: Frame,
}

type Zone = {
	id: string,
	part: BasePart,
	radius: number,
	tint: Color3,
	visual: Visual,
}

-- Sol sous une station (le repère du bus peut être au-dessus du sol ; les pôles non).
local function groundY(part: BasePart): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local filter: { Instance } = { part }
	-- Un repère posé dans le bus : on ignore le modèle TeamBus (et lui seul) pour trouver le sol.
	local model = part:FindFirstAncestorOfClass("Model")
	if model and model.Name == "TeamBus" then
		table.insert(filter, model)
	end
	params.FilterDescendantsInstances = filter
	local origin = part.Position + Vector3.new(0, 10, 0)
	local result = workspace:Raycast(origin, Vector3.new(0, -80, 0), params)
	if result then
		return result.Position.Y
	end
	return part.Position.Y
end

local function makeVisual(part: BasePart, radius: number, tint: Color3): Visual
	local y = groundY(part)
	local center = Vector3.new(part.Position.X, y + RING_HEIGHT / 2, part.Position.Z)

	local ringModel = Instance.new("Model")
	ringModel.Name = "ZoneRing"
	ringModel.Parent = part
	local arc = 2 * math.pi * radius / RING_SEGMENTS
	local ringParts: { BasePart } = {}
	for i = 0, RING_SEGMENTS - 1 do
		local a = 2 * math.pi * i / RING_SEGMENTS
		local offset = Vector3.new(math.cos(a), 0, math.sin(a)) * radius
		local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
		local seg = Instance.new("Part")
		seg.Name = "Ring"
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CanTouch = false
		seg.CastShadow = false
		seg.Material = Enum.Material.Neon
		seg.Color = GOLD
		seg.Transparency = 0.35
		seg.Size = Vector3.new(RING_THICKNESS, RING_HEIGHT, arc + 0.06)
		seg.CFrame = CFrame.lookAt(center + offset, center + offset + tangent)
		seg.Parent = ringModel
		ringParts[i] = seg
	end

	-- Disque intérieur très léger, à la couleur du pôle (respire en taille).
	local disc = Instance.new("Part")
	disc.Name = "ZoneDisc"
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Material = Enum.Material.Neon
	disc.Color = tint
	disc.Transparency = 0.85
	disc.Size = Vector3.new(RING_HEIGHT, radius * 2, radius * 2)
	disc.CFrame = CFrame.new(center.X, y + RING_HEIGHT / 2 + 0.01, center.Z)
		* CFrame.Angles(0, 0, math.rad(90))
	disc.Parent = part

	-- Libellé du pôle (visible dans la zone) + barre de remplissage.
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "ZoneLabel"
	billboard.Size = UDim2.fromOffset(190, 52)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 6, 0)
	billboard.AlwaysOnTop = true
	billboard.Enabled = false
	billboard.Parent = part
	local promptIcon = UIImages.get("prompt_interagir")
	if promptIcon then
		billboard.Size = UDim2.fromOffset(190, 94)
		local icon = Instance.new("ImageLabel")
		icon.Name = "PromptIcon"
		icon.BackgroundTransparency = 1
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, 0)
		icon.Size = UDim2.fromOffset(40, 40)
		icon.ScaleType = Enum.ScaleType.Fit
		icon.Image = promptIcon
		icon.Parent = billboard
	end
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = if promptIcon then UDim2.fromOffset(0, 42) else UDim2.fromOffset(0, 0)
	label.Size = if promptIcon then UDim2.new(1, 0, 0, 26) else UDim2.new(1, 0, 0, 26)
	label.FontFace = Theme.Font.world
	label.TextScaled = true
	label.TextColor3 = GOLD
	label.TextStrokeColor3 = Color3.fromHex("0A0F1C")
	label.TextStrokeTransparency = 0.1
	label.Text = (part:GetAttribute("StationLabel") :: string?) or ClubName.upper(part.Name)
	label.Parent = billboard
	local barBack = Instance.new("Frame")
	barBack.AnchorPoint = Vector2.new(0.5, 0)
	barBack.Position = UDim2.fromScale(0.5, 1)
	barBack.Size = UDim2.fromOffset(120, 4)
	barBack.BackgroundColor3 = Color3.fromHex("0A0F1C")
	barBack.BackgroundTransparency = 0.4
	barBack.BorderSizePixel = 0
	barBack.ZIndex = 2
	barBack.Parent = billboard
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = barBack
	local barFill = Instance.new("Frame")
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = GOLD
	barFill.BorderSizePixel = 0
	barFill.Parent = barBack

	return { ringParts = ringParts, ringModel = ringModel, disc = disc, label = billboard, barFill = barFill }
end

-- Le pôle Entraînement fait partie des ateliers : caché (pièce, libellé, anneau) tant que la demi-finale n'est pas passée
-- (attribut AteliersOpen posé par QuestService ; le serveur refuse aussi, StationCheck). Changement local seulement.
local hiddenParts: { [BasePart]: boolean } = {}

local function stationLocked(id: string): boolean
	return id == "training" and player:GetAttribute("AteliersOpen") ~= true
end

local function setPartHidden(part: BasePart, hidden: boolean)
	if (hiddenParts[part] == true) == hidden then
		return
	end
	hiddenParts[part] = if hidden then true else nil
	part.LocalTransparencyModifier = if hidden then 1 else 0
	for _, item in part:GetDescendants() do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = if hidden then 1 else 0
		elseif item:IsA("BillboardGui") then
			if hidden then
				item.Enabled = false
			elseif item.Name ~= "ZoneLabel" then
				item.Enabled = true -- le libellé de zone se rallume seul à l'entrée
			end
		end
	end
end

local function hasStationId(instance: Instance): boolean
	return instance:IsA("BasePart") and type(instance:GetAttribute("StationId")) == "string"
end

-- Toutes les stations : celles de Workspace.Hub et les bus posés sur les cartes (Workspace.Maps).
local function collect(built: { [BasePart]: Visual }): { Zone }
	local candidates: { BasePart } = {}
	local seen: { [BasePart]: boolean } = {}
	local function add(instance: Instance)
		if hasStationId(instance) and not seen[instance :: BasePart] then
			seen[instance :: BasePart] = true
			table.insert(candidates, instance :: BasePart)
		end
	end
	local hubFolder = workspace:FindFirstChild("Hub")
	if hubFolder then
		for _, child in hubFolder:GetChildren() do
			add(child)
		end
	end
	-- Repère du bus du hub (Workspace.Tilleuls.Hub), hors du dossier des stations.
	local busPoint = Hub.part(Hub.BUS_POINT)
	if busPoint then
		add(busPoint)
	end
	-- Bus de retour posés sur les autres cartes + points de match posés dans les cartes (Nova).
	local maps = workspace:FindFirstChild("Maps")
	if maps then
		for _, map in maps:GetChildren() do
			local bus = map:FindFirstChild("TeamBus")
			local point = if bus then bus:FindFirstChild(Hub.BUS_POINT) else nil
			if point then
				add(point)
			end
			for _, child in map:GetChildren() do
				add(child)
			end
		end
	end

	local zones = {}
	for _, part in candidates do
		local id = part:GetAttribute("StationId") :: string
		local locked = stationLocked(id)
		setPartHidden(part, locked)
		if locked then
			continue
		end
		local station = Hub.BY_ID[id :: any]
		local radius = if id == "bus" then Hub.BUS_ZONE_RADIUS else Hub.ZONE_RADIUS
		local tint = if station then station.color else Color3.fromRGB(38, 230, 255)
		local visual = built[part]
		if not visual then
			visual = makeVisual(part, radius, tint)
			built[part] = visual
		end
		table.insert(zones, { id = id, part = part, radius = radius, tint = tint, visual = visual })
	end
	return zones
end

local function dimRing(zone: Zone)
	for _, seg in zone.visual.ringParts do
		seg.Transparency = 0.35
	end
end

local function brightRing(zone: Zone)
	for _, seg in zone.visual.ringParts do
		seg.Transparency = 0
	end
end

-- Avance la barre de remplissage puis appelle `done` si le déclenchement est toujours valable.
local function fillBar(zone: Zone, stillValid: () -> boolean, done: () -> ())
	zone.visual.barFill.Size = UDim2.fromScale(0, 1)
	local steps = 10
	for i = 1, steps do
		task.wait(FILL_TIME / steps)
		if not stillValid() then
			zone.visual.barFill.Size = UDim2.fromScale(0, 1)
			return
		end
		zone.visual.barFill.Size = UDim2.fromScale(i / steps, 1)
	end
	zone.visual.barFill.Size = UDim2.fromScale(0, 1)
	if stillValid() then
		done()
	end
end

-- `onEnter(stationId)` est appelé à l'entrée dans une zone ; `isBlocked()` empêche tout déclenchement.
function StationZones.start(onEnter: (stationId: string) -> (), isBlocked: (() -> boolean)?)
	task.spawn(function()
		local built: { [BasePart]: Visual } = {}
		local zones: { Zone } = {}
		local inside: { [BasePart]: boolean } = {}
		local pending: { [BasePart]: number } = {}
		local tokens: { [BasePart]: number } = {}
		local elapsed = 0
		local sinceCollect = math.huge

		RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed < CHECK_EVERY then
				return
			end
			elapsed = 0
			sinceCollect += CHECK_EVERY
			-- Les bus des cartes sont créés par le serveur : on relit la liste régulièrement (peu de stations).
			if sinceCollect >= 2 then
				sinceCollect = 0
				zones = collect(built)
			end

			local location = player:GetAttribute("Location")
			local atStation = location == "Field"
				or location == "Academy"
				or location == "Stadium"
				or location == "Nova"
			if not atStation then
				local leaving = {}
				for part in inside do
					table.insert(leaving, part)
				end
				for _, part in leaving do
					inside[part] = nil
					pending[part] = nil
					tokens[part] = (tokens[part] or 0) + 1
				end
				for _, zone in zones do
					zone.visual.label.Enabled = false
					dimRing(zone)
				end
				return
			end

			local character = player.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
			if not root then
				return
			end
			local blocked = if isBlocked then isBlocked() else false
			local now = os.clock()
			-- Respiration du disque (±4 %, 2,5 s).
			local breathe = 1 + 0.04 * math.sin(now * 2 * math.pi / 2.5)

			for _, zone in zones do
				local offset = root.Position - zone.part.Position
				local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
				zone.visual.disc.Size =
					Vector3.new(RING_HEIGHT, zone.radius * 2 * breathe, zone.radius * 2 * breathe)

				if not inside[zone.part] and distance <= zone.radius then
					inside[zone.part] = true
					zone.visual.label.Enabled = true
					brightRing(zone)
					pending[zone.part] = if blocked then nil else now + ENTER_DELAY
				elseif inside[zone.part] and distance > zone.radius + EXIT_MARGIN then
					inside[zone.part] = nil
					pending[zone.part] = nil
					tokens[zone.part] = (tokens[zone.part] or 0) + 1
					zone.visual.barFill.Size = UDim2.fromScale(0, 1)
					zone.visual.label.Enabled = false
					dimRing(zone)
				end

				local due = pending[zone.part]
				if due and now >= due then
					pending[zone.part] = nil
					if blocked then
						-- Fiche ouverte : il faudra ressortir puis rentrer pour redéclencher.
						continue
					end
					local token = (tokens[zone.part] or 0) + 1
					tokens[zone.part] = token
					local id = zone.id
					task.spawn(function()
						fillBar(zone, function()
							return tokens[zone.part] == token and inside[zone.part] == true
						end, function()
							local stillThere = inside[zone.part] == true
								and (isBlocked == nil or not isBlocked())
							if stillThere then
								onEnter(id)
							end
						end)
					end)
				end
			end
		end)
	end)
end

return StationZones
