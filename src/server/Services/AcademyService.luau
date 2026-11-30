--!strict
-- Académie d'élite : prépare la carte importée (Workspace.Maps.EliteAcademy) au démarrage.
-- • matières lumineuses : pièces « <nom>__Neon / __NeonRed / __Warm / __Glow / __Glass / __Floor » ;
-- • lumières de Blender recréées (projecteurs, ponctuelles) dans le dossier « Lights », allumées ;
-- • faisceaux visibles (Beam) pour les projecteurs de recherche et les faisceaux croisés.
-- L'intro (côté client) rallume ensuite ces lumières une à une, pour ce joueur seulement.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Academy = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Academy")
local AcademyData = require(Academy:WaitForChild("AcademyData"))
local AcademyMap = require(Academy:WaitForChild("AcademyMap"))

local AcademyService = {}

local function prepareParts(map: Model)
	for _, part in map:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		part.Anchored = true
		local suffix = string.match(part.Name, "__(%w+)$")
		local glow = if suffix then AcademyMap.GLOW_PARTS[suffix] else nil
		if glow then
			if part:IsA("MeshPart") then
				part.TextureID = ""
			end
			part.Material = glow.material
			part.Color = glow.color
			part.Transparency = glow.transparency or 0
			part.Reflectance = glow.reflectance or 0
			part.CastShadow = glow.material ~= Enum.Material.Neon
			part:SetAttribute("GlowKind", suffix)
		end
		-- Reflet de l'allée sous le sol en verre (effet glace, ART-005) : purement visuel.
		if string.find(part.Name, "^Avenue_Reflet") then
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.CastShadow = false
		end
		if AcademyData.MARKERS[part.Name] then
			part.Transparency = 1
			part.CanCollide = false
			part.CanQuery = false
			part.CastShadow = false
		end
	end
end

local function geometryFilter(map: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	return params
end

local function buildLight(
	folder: Folder,
	light: AcademyData.Light,
	cal: AcademyMap.Calibration,
	params: RaycastParams
)
	local source = AcademyMap.point(cal, light.position)
	local direction = AcademyMap.direction(cal, light.direction)

	-- Distance jusqu'à la surface éclairée : une lumière Roblox porte au plus 60 studs,
	-- on rapproche donc la source de sa cible en gardant la direction.
	local hit = workspace:Raycast(source, direction * 1500, params)
	local distance = if hit then hit.Distance else 120
	local range = AcademyMap.MAX_RANGE
	local anchor = source
	if light.kind == "Spot" then
		-- La lumière traverse le premier obstacle (gardien, bannière) pour atteindre le sol derrière.
		local reach = distance + AcademyMap.SPOT_OVERSHOOT
		if reach > AcademyMap.MAX_RANGE then
			anchor = source + direction * (reach - AcademyMap.MAX_RANGE)
		else
			range = reach
		end
	else
		-- Lumière d'ambiance : descendue au-dessus de la surface qu'elle éclaire.
		local below = workspace:Raycast(source, Vector3.new(0, -1500, 0), params)
		if below and below.Distance > AcademyMap.POINT_HEIGHT then
			anchor = below.Position + Vector3.new(0, AcademyMap.POINT_HEIGHT, 0)
		end
	end

	local holder = Instance.new("Part")
	holder.Name = light.name
	holder.Size = Vector3.new(0.4, 0.4, 0.4)
	holder.CFrame = CFrame.lookAt(anchor, anchor + direction)
	holder.Transparency = 1
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder:SetAttribute("OnFrame", light.onFrame)
	holder:SetAttribute("Peak", light.peak)

	local instance: Light
	if light.kind == "Spot" then
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Front
		-- Cône Blender adouci (Roblox n'a pas de pénombre) ; les grands projecteurs (rampes, lavages)
		-- sont élargis pour compenser la portée limitée à 60 studs.
		local widen = if light.angle >= AcademyMap.FLOOD_ANGLE then AcademyMap.FLOOD_WIDEN else 1.4
		spot.Angle = math.clamp(light.angle * widen, 6, 120)
		instance = spot
	else
		local point = Instance.new("PointLight")
		instance = point
	end
	instance.Name = "Light"
	instance.Color = light.color
	instance.Brightness = AcademyMap.brightness(light)
	instance.Shadows = false;
	(instance :: any).Range = range
	instance:SetAttribute("Brightness", instance.Brightness)
	instance.Parent = holder

	-- Faisceau visible depuis la vraie source jusqu'à la surface (rayon doux, face caméra).
	if light.kind == "Spot" and AcademyMap.hasBeam(light.name) then
		local length = math.min(distance, 700)
		local a0 = Instance.new("Attachment")
		a0.Name = "BeamStart"
		a0.WorldPosition = source
		a0.Parent = holder
		local a1 = Instance.new("Attachment")
		a1.Name = "BeamEnd"
		a1.WorldPosition = source + direction * length
		a1.Parent = holder
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Color = ColorSequence.new(light.color)
		beam.Width0 = 1.2
		beam.Width1 = math.clamp(2 * length * math.tan(math.rad(light.angle) / 2), 3, 60)
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(0.6, 0.85),
			NumberSequenceKeypoint.new(1, 1),
		})
		beam.Segments = 1
		beam.Parent = holder
	end

	holder.Parent = folder
end

function AcademyService.start()
	local map = AcademyMap.find()
	if not map then
		warn("[Académie] carte Workspace.Maps.EliteAcademy introuvable.")
		return
	end
	local cal = AcademyMap.calibrate(map)
	if not cal then
		warn("[Académie] repères ArrivalStart / PitchView introuvables : lumières non créées.")
		return
	end
	-- Carte toujours chargée chez tous les joueurs (caméra de l'intro, lumières, faisceaux).
	map.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	prepareParts(map)

	local old = map:FindFirstChild(AcademyMap.LIGHTS_FOLDER)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = AcademyMap.LIGHTS_FOLDER
	local params = geometryFilter(map)
	for _, light in AcademyData.LIGHTS do
		buildLight(folder, light, cal, params)
	end
	folder.Parent = map
end

return AcademyService
