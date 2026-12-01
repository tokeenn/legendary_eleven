--!strict
-- Grand Stade National : prépare la carte importée (Workspace.Maps.NationalStadium) au démarrage.
-- • 16 projecteurs sous le bord du toit, visant le terrain (sources rapprochées à 60 studs de leur cible) ;
-- • public : 34 753 places → panneaux de foule (un par tronçon de rangée) + supporters 3D aux premiers rangs
--   et autour du tunnel (≈ 1 500) ; jamais 35 000 modèles.
-- Les animations (sauts, ola) et effets (trophée, confettis, flammes, LED, faisceaux) sont côté client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Stadium = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Stadium")
local StadiumMap = require(Stadium:WaitForChild("StadiumMap"))
local StadiumData = require(Stadium:WaitForChild("StadiumData"))
local CrowdData = require(Stadium:WaitForChild("CrowdData"))

local StadiumService = {}

local FAN_LIFT = 0.45 -- m : centre du supporter au-dessus du point de la place
local TEXTURE_SEATS = 8 -- supporters par tuile de la texture de foule

local function holder(name: string, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.new(0.4, 0.4, 0.4)
	part.CFrame = cframe
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

local function buildFloods(map: Model, frame: StadiumMap.Frame)
	local folder = Instance.new("Folder")
	folder.Name = StadiumMap.LIGHTS_FOLDER
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map:FindFirstChild("Geometry") :: Instance }
	for i, flood in StadiumData.FLOODS do
		local source = StadiumMap.toWorld(frame, flood.position)
		local direction = StadiumMap.direction(flood.direction)
		local hit = workspace:Raycast(source + direction * 6, direction * 2000, params)
		local distance = if hit then hit.Distance + 6 else 300
		-- Portée Roblox limitée : la source est rapprochée de sa cible en gardant la direction.
		local anchor = source + direction * math.max(0, distance - (StadiumMap.FLOOD.range - 8))
		local part = holder(("Flood_%02d"):format(i - 1), CFrame.lookAt(anchor, anchor + direction))
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Front
		light.Angle = StadiumMap.FLOOD.angle
		light.Brightness = StadiumMap.FLOOD.brightness
		light.Range = StadiumMap.FLOOD.range
		light.Color = StadiumMap.FLOOD.color
		light.Shadows = false
		light.Parent = part
		part.Parent = folder
	end
	folder.Parent = map
end

local function buildCrowd(map: Model, frame: StadiumMap.Frame)
	local folder = Instance.new("Folder")
	folder.Name = StadiumMap.CROWD_FOLDER
	local panels = Instance.new("Folder")
	panels.Name = "Panels"
	panels.Parent = folder
	local fans = Instance.new("Folder")
	fans.Name = "Fans"
	fans.Parent = folder

	local texture = map:GetAttribute("CrowdTexture")
	local s = frame.scale
	local height = StadiumMap.PANEL_HEIGHT * s
	local rng = Random.new(11)
	for i, p in CrowdData.PANELS do
		local x, y, z, facing, length = p[1], p[2], p[3], p[4], p[5]
		local position = StadiumMap.toWorld(frame, Vector3.new(x, y, z + StadiumMap.PANEL_HEIGHT / 2 - 0.05))
		local normal = StadiumMap.direction(Vector3.new(math.cos(facing), math.sin(facing), 0))
		local panel = Instance.new("Part")
		panel.Name = "Panel_" .. i
		panel.Size = Vector3.new(length * s, height, 0.2)
		panel.CFrame = CFrame.lookAt(position, position + normal)
		panel.Transparency = 1
		panel.Anchored = true
		panel.CanCollide = false
		panel.CanQuery = false
		panel.CanTouch = false
		panel.CastShadow = false
		if type(texture) == "string" then
			local t = Instance.new("Texture")
			t.Texture = texture
			t.Face = Enum.NormalId.Front
			t.StudsPerTileU = TEXTURE_SEATS * CrowdData.SEAT_SPACING * s
			t.StudsPerTileV = height
			t.OffsetStudsU = rng:NextInteger(0, TEXTURE_SEATS - 1) * CrowdData.SEAT_SPACING * s
			t.Parent = panel
		end
		panel.Parent = panels
	end

	local templates = ServerStorage:FindFirstChild(StadiumMap.FAN_TEMPLATES)
	if templates then
		for i, f in CrowdData.FANS do
			local template = templates:FindFirstChild(("Fan_%02d"):format(f[5]))
			if template and template:IsA("BasePart") then
				local fan = template:Clone()
				fan.Name = "Fan_" .. i
				local position = StadiumMap.toWorld(frame, Vector3.new(f[1], f[2], f[3] + FAN_LIFT))
				fan.CFrame = CFrame.new(position) * StadiumMap.yaw(f[4])
				fan.Parent = fans
			end
		end
	else
		warn(
			"[Stade] modèles de supporters introuvables (ServerStorage." .. StadiumMap.FAN_TEMPLATES .. ")."
		)
	end
	folder.Parent = map
end

-- ART-005 (audit Claude Desktop) : plus d'émission décorative.
-- · panneaux publicitaires du bord du terrain en SmoothPlastic mat (couleurs de la texture du render) ;
-- · liseré cyan des tribunes et cadre cyan de la porte du tunnel en SmoothPlastic gris métal (90, 96, 110).
local STADIUM_METAL = Color3.fromRGB(90, 96, 110)
local function dressMap(map: Model)
	for _, part in map:GetDescendants() do
		if part:IsA("BasePart") then
			if part.Name == "LED_Boards" then
				part.Material = Enum.Material.SmoothPlastic
				part.Reflectance = 0
			elseif
				part.Material == Enum.Material.Neon
				and (
					string.find(part.Name, "^Stand_Up_")
					or part.Name == "Concourse__Neon"
					or part.Name == "Tunnel_Benches__Neon"
				)
			then
				part.Material = Enum.Material.SmoothPlastic
				part.Color = STADIUM_METAL
				part.Reflectance = 0
			end
		end
	end
end

function StadiumService.start()
	local map = StadiumMap.find()
	if not map then
		warn("[Stade] carte Workspace.Maps.NationalStadium introuvable.")
		return
	end
	local frame = StadiumMap.frame(map)
	if not frame then
		warn("[Stade] attributs Origin / Scale manquants sur la carte.")
		return
	end
	map.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	for _, name in { StadiumMap.LIGHTS_FOLDER, StadiumMap.CROWD_FOLDER } do
		local old = map:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	dressMap(map)
	buildFloods(map, frame)
	buildCrowd(map, frame)
end

return StadiumService
