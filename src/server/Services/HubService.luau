--!strict
-- Hub du terrain (place des Tilleuls importée de Blender) : points d'interaction des 4 pôles et des
-- stations hors de la place, lumières douces du hub, et déplacements bureau ↔ terrain ↔ Académie d'élite.
-- Le lieu du joueur est l'attribut « Location » ("Office" | "Field" | "Academy").
-- Les stations ne font qu'ouvrir une fiche côté client (zone d'activation, sans touche) ;
-- toute action reste validée par son service.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Hub = require(Shared:WaitForChild("Config"):WaitForChild("Hub"))
local WorldStyle = require(Shared:WaitForChild("Config"):WaitForChild("WorldStyle"))
local UIImages = require(Shared:WaitForChild("Config"):WaitForChild("UIImages"))
local LobbyLights = require(Shared:WaitForChild("Config"):WaitForChild("LobbyLights"))
local AcademyMap = require(Shared:WaitForChild("Academy"):WaitForChild("AcademyMap"))
local StadiumMap = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumMap"))

local MatchService = require(script.Parent.MatchService)
local NavAccess = require(script.Parent.NavAccess)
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
	-- Décalage voulu dans le monde (au-dessus de la pièce).
	billboard.StudsOffsetWorldSpace = labelOffset
	billboard.MaxDistance = 120
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	-- Charte Arène : Montserrat 900 italique (Config/WorldStyle).
	label.FontFace = WorldStyle.Font.title
	label.TextScaled = true
	label.TextColor3 = WorldStyle.Color.white
	label.TextStrokeColor3 = WorldStyle.Color.night
	label.TextStrokeTransparency = 0.2
	label.Text = if station.soon then station.label .. " · BIENTÔT" else station.label
	label.Parent = billboard
	-- Icône v2 de la station (64 px dans le monde), au-dessus du libellé.
	local stationIcon = UIImages.get(Hub.STATION_ICON[station.id] or "")
	if stationIcon then
		billboard.Size = UDim2.fromOffset(200, 116)
		local icon = Instance.new("ImageLabel")
		icon.Name = "StationIcon"
		icon.BackgroundTransparency = 1
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, 0)
		icon.Size = UDim2.fromOffset(64, 64)
		icon.ScaleType = Enum.ScaleType.Fit
		icon.Image = stationIcon
		icon.Parent = billboard
		label.Position = UDim2.fromOffset(0, 66)
		label.Size = UDim2.new(1, 0, 0, 44)
	end

	-- Zone d'activation (côté client : StationZones) : nom et identifiant de la station.
	part:SetAttribute("StationLabel", station.label)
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
	pointLight(glow, station.color, 14, 0.6) -- discret : teintait tout le décor
	glow.Parent = folder
end

-- Station hors de la place (entraînement, Académie) : disque au sol portant la station.
-- L'anneau doré et le libellé de zone sont dessinés côté client par StationZones (DA Gala).
local function buildRing(folder: Folder, station: Hub.Station, frame: CFrame)
	local base = Hub.toWorld(frame, station.offset or Vector3.zero)
	-- Lobby réimporté : le décalage d'origine tombait DANS un bâtiment (pôle Entraînement inaccessible). Le nouveau
	-- lobby n'a pas de socle pour lui → place libre symétrique du pôle Tactiques (côté Match amical), au sol.
	local tactics = Hub.part(Hub.POLE_TACTICS)
	if station.id == "training" and tactics then
		local mirroredX = 2 * frame.Position.X - tactics.Position.X
		local spot = Vector3.new(mirroredX, frame.Position.Y + 60, tactics.Position.Z)
		local hit = workspace:Raycast(spot, Vector3.new(0, -120, 0))
		base = Vector3.new(mirroredX, if hit then hit.Position.Y else tactics.Position.Y, tactics.Position.Z)
	end
	local flat = CFrame.Angles(0, 0, math.rad(90)) -- cylindre couché = disque au sol

	local pad = Instance.new("Part")
	pad.Name = station.id
	pad.Shape = Enum.PartType.Cylinder
	pad.Size = Vector3.new(0.5, 12, 12)
	pad.CFrame = CFrame.new(base + Vector3.new(0, 0.25, 0)) * flat
	pad.Color = station.color
	pad.Material = Enum.Material.SmoothPlastic
	pad.Transparency = 0.82
	pad.Anchored = true
	pad.CanCollide = true
	pad:SetAttribute("StationId", station.id)
	addPrompt(pad, station, Vector3.new(0, 9, 0), base + Vector3.new(0, 1, 0))
	pad.Parent = folder
end

-- ART-005 (audit Claude Desktop) : plus de néons décoratifs à plat sur la place. Les lignes/veines du sol
-- passent en SmoothPlastic, couleur mélangée à 35 % au sable ; les anneaux et panneaux holographiques des pôles
-- restent émissifs, ~30 % moins lumineux.
local PLAZA_SAND = Color3.fromRGB(201, 177, 138)
local function dressPlaza()
	-- Ancienne place des Tilleuls uniquement : le lobby de nuit garde ses enseignes Neon.
	if Hub.MAP_NAME ~= "Tilleuls" then
		return
	end
	local map = workspace:FindFirstChild("Tilleuls")
	local hubMap = map and map:FindFirstChild("Hub")
	if not hubMap then
		return
	end
	-- Sable de la place (référence : renders/hub/Cam_HubTop.png) : la place circulaire est beige, pas grise.
	local plaza = hubMap:FindFirstChild("Hub_Plaza")
	if plaza and plaza:IsA("BasePart") then
		plaza.Color = PLAZA_SAND
		plaza.Material = Enum.Material.SmoothPlastic
	end
	for _, part in hubMap:GetDescendants() do
		if part:IsA("BasePart") and part.Material == Enum.Material.Neon then
			if part.Size.Y < 0.5 and part.Position.Y <= 56 then
				part.Material = Enum.Material.SmoothPlastic
				part.Color = part.Color:Lerp(PLAZA_SAND, 0.35)
			else
				part.Color = part.Color:Lerp(Color3.new(0, 0, 0), 0.3)
			end
		end
	end
end

local function buildHub()
	local frame = Hub.frame()
	if not frame then
		warn(
			("[Hub] place du hub introuvable (Workspace.%s.%s) : pas de stations."):format(
				Hub.MAP_NAME,
				Hub.GEOMETRY
			)
		)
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

	-- Lampadaires (lumière chaude) et lumière cyan sur l'apparition (devant le bus).
	for i, lamp in Hub.LAMPS do
		local holder = anchorPart("Lamp_" .. i, CFrame.new(Hub.toWorld(frame, lamp)))
		pointLight(holder, LAMP_COLOR, 12, 1)
		holder.Parent = folder
	end
	-- Bus d'équipe : entrer dans la zone devant la porte ouvre le menu des destinations (côté client).
	local busPoint = Hub.part(Hub.BUS_POINT)
	if busPoint then
		busPoint.Transparency = 1
		busPoint.CanCollide = false
		busPoint:SetAttribute("StationId", "bus")
		busPoint:SetAttribute("StationLabel", "BUS DE L'ÉQUIPE")
	else
		warn("[Hub] repère du bus introuvable (Hub." .. Hub.BUS_POINT .. ").")
	end

	local spawnMarker = Hub.part(Hub.SPAWN_MARKER)
	local glowAt = if spawnMarker then spawnMarker.Position else frame.Position
	local spawnGlow = anchorPart("Spawn_Glow", CFrame.new(glowAt + Vector3.new(0, 9, 0)))
	-- Pas de lumière : posée sur le personnage, elle le teintait en cyan avec tout le sol (créateur : lobby « bugge »).
	pointLight(spawnGlow, SPAWN_COLOR, 10, 0.25)
	spawnGlow.Parent = folder

	folder.Parent = workspace
end

-- ─── Bus de retour (Académie, Stade) ───────────────────────────────────────

local function hubBusModel(): Model?
	local map = workspace:FindFirstChild(Hub.MAP_NAME)
	local hub = if map then map:FindFirstChild(Hub.GEOMETRY) else nil
	local bus = if hub then hub:FindFirstChild("TeamBus") else nil
	return if bus and bus:IsA("Model") then bus else nil
end

-- Copie du bus du hub garée à l'arrivée d'une autre carte : même porte, même zone, même menu.
-- Le repère de montée est une pièce séparée (le Hub du Tilleuls la range à côté du modèle, pas dedans) :
-- on en crée un à `travel` et on pose le bus derrière, roues sur le sol de la carte.
local function groundAt(position: Vector3, rise: number): number?
	local params = RaycastParams.new()
	local origin = position + Vector3.new(0, rise, 0)
	local result = workspace:Raycast(origin, Vector3.new(0, -200, 0), params)
	return result and result.Position.Y or nil
end

-- Pose le bus à plat sur le sol, centré sur `center` en X/Z. Le modèle source de la place est désormais debout
-- (redressé à la source, pivot au centre de Bus_Body) : on ne redresse donc que par garde-fou, si le « haut »
-- (Bus_Body.CFrame.UpVector) s'écarte de plus de 1° de +Y. Les roues touchent ensuite le sol
-- (raycast vers le bas, repli `fallbackY`).
local function parkBus(bus: Model, center: Vector3, fallbackY: number, rise: number)
	local body = bus:FindFirstChild("Bus_Body")
	if body and body:IsA("BasePart") then
		local bodyUp = body.CFrame.UpVector
		local tilt = math.acos(math.clamp(bodyUp:Dot(Vector3.yAxis), -1, 1))
		if tilt > math.rad(1) then
			local axis = bodyUp:Cross(Vector3.yAxis)
			if axis.Magnitude < 1e-3 then
				axis = body.CFrame.LookVector -- à l'envers : demi-tour autour de l'axe longitudinal
			end
			local pivot = body.Position
			local upright = CFrame.fromAxisAngle(axis.Unit, tilt)
			bus:PivotTo(CFrame.new(pivot) * upright * CFrame.new(-pivot) * bus:GetPivot())
		end
	end
	-- Bas réel du bus en repère monde (le GetBoundingBox du modèle est dans le repère de son pivot, tourné).
	local lowest = math.huge
	for _, part in bus:GetDescendants() do
		if part:IsA("BasePart") then
			local half = part.Size / 2
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local corner =
							part.CFrame:PointToWorldSpace(Vector3.new(sx * half.X, sy * half.Y, sz * half.Z))
						lowest = math.min(lowest, corner.Y)
					end
				end
			end
		end
	end
	local box = bus:GetBoundingBox()
	local groundY = groundAt(center, rise) or fallbackY
	bus:PivotTo(
		bus:GetPivot() + Vector3.new(center.X - box.Position.X, groundY - lowest, center.Z - box.Position.Z)
	)
end

-- Bus du lobby : mêmes défauts à l'import (couché, 589 studs au-dessus de son repère). Redressé et posé au sol,
-- porte (côté +Z) tournée vers le repère de montée `Bus_TravelPoint` et vers l'apparition (au sud, +Z).
local LOBBY_BUS_BACK = 8 -- studs entre le repère de montée et le centre du bus (porte à ~3,5 studs du repère)

local function placeHubBus()
	local bus = hubBusModel()
	local point = Hub.part(Hub.BUS_POINT)
	if not bus or not point then
		warn("[Hub] TeamBus ou Bus_TravelPoint introuvable : bus du lobby non posé.")
		return
	end
	local center = point.Position - Vector3.new(0, 0, LOBBY_BUS_BACK)
	parkBus(bus, center, point.Position.Y, 4) -- départ du rayon sous les toits du lobby
end

local function placeReturnBus(mapName: string, travel: CFrame?)
	if not travel then
		return
	end
	local maps = workspace:FindFirstChild("Maps")
	local map = if maps then maps:FindFirstChild(mapName) else nil
	if not map then
		warn(("[Hub] carte « %s » introuvable : pas de bus de retour."):format(mapName))
		return
	end
	if map:FindFirstChild("TeamBus") then
		return
	end
	local source = hubBusModel()
	if not source then
		warn("[Hub] TeamBus introuvable dans le hub : pas de bus de retour.")
		return
	end
	local body = source:FindFirstChild("Bus_Body")
	if not body or not body:IsA("BasePart") then
		warn("[Hub] Bus_Body introuvable : pas de bus de retour.")
		return
	end

	local clone = source:Clone()
	clone.Name = "TeamBus"
	-- Le bus est garé 18 studs derrière le repère de montée (le joueur apparaît dos au bus).
	parkBus(clone, travel.Position - travel.LookVector * 18, travel.Position.Y - 4, 40)

	-- Repère de montée (zone automatique du menu des destinations).
	local point = Instance.new("Part")
	point.Name = Hub.BUS_POINT
	point.Size = Vector3.new(2, 2, 2)
	point.CFrame = CFrame.new(travel.Position)
	point.Transparency = 1
	point.Anchored = true
	point.CanCollide = false
	point.CanQuery = false
	point.CanTouch = false
	point:SetAttribute("StationId", "bus")
	point:SetAttribute("StationLabel", "BUS DE L'ÉQUIPE")
	point.Parent = clone

	clone.Parent = map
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

-- Lumières du lobby de nuit (lobby_lights.json, positions en studs relatifs à l'origine du lobby).
local function buildLights()
	local map = workspace:FindFirstChild(Hub.MAP_NAME)
	if not map then
		warn("[Hub] carte du lobby introuvable : pas de lumières.")
		return
	end
	local old = map:FindFirstChild("Lights")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Lights"
	folder.Parent = map
	for _, def in LobbyLights.LIGHTS do
		-- lobby_lights.json est exprimé dans le repère de l'ancien import (tourné de 180°) ; le lobby réimporté
		-- (pivots LobbyPivot_*) ne l'est pas → demi-tour autour de l'origine : (x, z) → (−x, −z). Vérifié sur les
		-- socles des stations (Coeur_PadHolo_*), 2026-12-03.
		local offset = Vector3.new(-def.pos.X, def.pos.Y, -def.pos.Z)
		local direction = Vector3.new(-def.dir.X, def.dir.Y, -def.dir.Z)
		local position = Hub.LOBBY_ORIGIN + offset
		local holder = anchorPart("Light_" .. def.name, CFrame.new(position))
		if def.kind == "SpotLight" then
			holder.CFrame = CFrame.lookAt(position, position + direction)
		end
		holder.Parent = folder
		local light = Instance.new(def.kind)
		light.Color = def.color
		-- Valeurs Blender trop fortes en Roblox (murs blancs brûlés, sol saturé) : atténuées et portée bornée.
		light.Range = math.min(def.range, 34)
		light.Brightness = math.min(def.brightness * 0.4, 1.8)
		light.Shadows = false
		if light:IsA("SpotLight") then
			light.Face = Enum.NormalId.Front
			light.Angle = 90
		end
		light.Parent = holder
	end
end

function HubService.start()
	dressPlaza()
	buildHub()
	buildLights()
	placeHubBus()
	placeReturnBus(AcademyMap.MAP_NAME, AcademyMap.busTravelCFrame())
	placeReturnBus(StadiumMap.MAP_NAME, StadiumMap.busTravelCFrame())

	Remotes.GoTo.OnServerInvoke = function(player: Player, location: unknown)
		if
			location ~= "Field"
			and location ~= "Office"
			and location ~= "Academy"
			and location ~= "Stadium"
			and location ~= "College"
		then
			return { ok = false, error = "invalid" }
		end
		local now = os.clock()
		if now - (lastMove[player] or 0) < COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastMove[player] = now
		if MatchService.inMatch(player) then
			return { ok = false, error = "in_match" }
		end
		local access = NavAccess.checkLocation(player, location)
		if not access.ok then
			return access
		end
		if location == "College" then
			-- Terrain d'entraînement du Collège des Tilleuls (bus + bouton du bureau), face à la pelouse.
			local tilleuls = workspace:FindFirstChild("Tilleuls")
			local marker = tilleuls and tilleuls:FindFirstChild("CollegeSpawn")
			if not (marker and marker:IsA("BasePart")) then
				return { ok = false, error = "no_college" }
			end
			local position = marker.Position + Vector3.new(0, 3, 0)
			local destination =
				CFrame.lookAt(position, position + marker.CFrame.LookVector * Vector3.new(1, 0, 1))
			if player.Character then
				leaveSeat(player.Character)
			end
			player:SetAttribute("Location", "College")
			return { ok = true, destination = destination }
		end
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
