--!strict
-- Chemin de guide au sol (TUTO-001) : tirets orange arrondis qui suivent PathfindingService,
-- lissés en Catmull-Rom et animés vers la cible. Purement local au client (aucune réplication,
-- aucune collision). Réutilisable par le tutoriel, les quêtes et la carte.
--
-- Usage :
--   local guide = GuidePath.new({ color = Theme.Color.orange })
--   guide:setTarget(stationPart)  -- ou un Vector3
--   guide:clear()                 -- masque le chemin
--   guide:destroy()               -- libère le dossier et la boucle

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local UIImages =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UIImages"))

local player = Players.LocalPlayer

export type Options = {
	color: Color3?,
	width: number?,
	length: number?,
	gap: number?,
	height: number?,
	speed: number?,
	recalcDistance: number?,
	arriveRadius: number?,
	maxDashes: number?,
	updateHz: number?,
}

export type Guide = {
	setTarget: (self: Guide, target: BasePart | Vector3) -> (),
	clear: (self: Guide) -> (),
	destroy: (self: Guide) -> (),
	isActive: (self: Guide) -> boolean,
}

type Sample = {
	position: Vector3,
	tangent: Vector3,
	length: number,
}

local DEFAULTS = {
	color = Theme.Color.orange,
	width = 0.6,
	length = 1.4, -- Parts plats 0,6 × 0,05 × 1,4 (TUTO-001 v2), un tiret tous les 2 studs
	gap = 0.6,
	height = 0.08,
	speed = 3.5,
	recalcDistance = 4,
	arriveRadius = 6,
	maxDashes = 64,
	updateHz = 30,
}
local DASH_THICKNESS = 0.05
local ARROW_DASHES = 2 -- les 2 derniers tirets avant la cible : tiret-flèche
local ARRIVAL_DIAMETER = 12 -- studs (rayon d'arrivée 6)
local ARRIVAL_SPIN = 22.5 -- degrés par seconde (8 s par demi-tour)

local GuidePath = {}

-- Catmull-Rom uniforme : p1 → p2, avec p0 et p3 comme tangentes.
local function catmullRom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local t2 = t * t
	local t3 = t2 * t
	return 0.5
		* (
			(2 * p1)
			+ (-p0 + p2) * t
			+ (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
			+ (-p0 + 3 * p1 - 3 * p2 + p3) * t3
		)
end

local function groundPosition(position: Vector3, ignore: { Instance }, height: number): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local result = workspace:Raycast(position + Vector3.new(0, 8, 0), Vector3.new(0, -24, 0), params)
	if result then
		return Vector3.new(position.X, result.Position.Y + height, position.Z)
	end
	return position
end

local function buildCurve(points: { Vector3 }, ignore: { Instance }, height: number): { Sample }
	if #points < 2 then
		return {}
	end
	local curve: { Sample } = {}
	for i = 1, #points - 1 do
		local p0 = points[math.max(i - 1, 1)]
		local p1 = points[i]
		local p2 = points[i + 1]
		local p3 = points[math.min(i + 2, #points)]
		local steps = 6
		for s = 0, steps - 1 do
			local t = s / steps
			local position = catmullRom(p0, p1, p2, p3, t)
			local nextPosition = catmullRom(p0, p1, p2, p3, math.min(t + 1 / steps, 1))
			local tangent = nextPosition - position
			if tangent.Magnitude < 0.001 then
				tangent = p2 - p1
			end
			table.insert(curve, {
				position = groundPosition(position, ignore, height),
				tangent = tangent.Unit,
				length = 0,
			})
		end
	end
	local last = points[#points]
	local previous = points[#points - 1]
	table.insert(curve, {
		position = groundPosition(last, ignore, height),
		tangent = (last - previous).Unit,
		length = 0,
	})
	local total = 0
	for i, sample in ipairs(curve) do
		if i > 1 then
			total += (sample.position - curve[i - 1].position).Magnitude
		end
		sample.length = total
	end
	return curve
end

-- Point et tangente à une distance donnée le long de la courbe.
local function sampleAt(curve: { Sample }, distance: number): (Vector3, Vector3)
	local first = curve[1]
	local last = curve[#curve]
	if distance <= 0 then
		return first.position, first.tangent
	end
	if distance >= last.length then
		return last.position, last.tangent
	end
	local low, high = 1, #curve
	while low < high do
		local middle = (low + high) // 2
		if curve[middle].length < distance then
			low = middle + 1
		else
			high = middle
		end
	end
	local before = curve[math.max(low - 1, 1)]
	local after = curve[low]
	local span = after.length - before.length
	local t = if span > 0.0001 then (distance - before.length) / span else 0
	local tangent = before.tangent:Lerp(after.tangent, t)
	return before.position:Lerp(after.position, t), tangent.Unit
end

function GuidePath.new(options: Options?): Guide
	local config = {
		color = if options and options.color then options.color else DEFAULTS.color,
		width = if options and options.width then options.width else DEFAULTS.width,
		length = if options and options.length then options.length else DEFAULTS.length,
		gap = if options and options.gap then options.gap else DEFAULTS.gap,
		height = if options and options.height then options.height else DEFAULTS.height,
		speed = if options and options.speed then options.speed else DEFAULTS.speed,
		recalcDistance = if options and options.recalcDistance
			then options.recalcDistance
			else DEFAULTS.recalcDistance,
		arriveRadius = if options and options.arriveRadius
			then options.arriveRadius
			else DEFAULTS.arriveRadius,
		maxDashes = if options and options.maxDashes then options.maxDashes else DEFAULTS.maxDashes,
		updateHz = if options and options.updateHz then options.updateHz else DEFAULTS.updateHz,
	}

	local folder = Instance.new("Folder")
	folder.Name = "GuidePath"
	folder.Parent = workspace

	-- Tirets : Parts plats transparents portant un Decal (face Top) ; le grand axe de l'image suit le sens de la marche.
	local dashImage = UIImages.get("guide_tiret")
	local arrowImage = UIImages.get("guide_tiret_fleche")
	local dashes: { Part } = {}
	local dashDecals: { Decal } = {}
	for i = 1, config.maxDashes do
		local dash = Instance.new("Part")
		dash.Name = "Dash"
		dash.Anchored = true
		dash.CanCollide = false
		dash.CanTouch = false
		dash.CanQuery = false
		dash.CastShadow = false
		dash.Material = Enum.Material.SmoothPlastic
		dash.Color = config.color
		dash.Size = Vector3.new(config.width, DASH_THICKNESS, config.length)
		dash.Transparency = 1
		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.Texture = dashImage or ""
		decal.Transparency = 1
		decal.Parent = dash
		dash.Parent = folder
		dashes[i] = dash
		dashDecals[i] = decal
	end

	-- Zone d'arrivée : Decal au sol sous la cible, qui tourne lentement.
	local arrival = Instance.new("Part")
	arrival.Name = "Arrival"
	arrival.Anchored = true
	arrival.CanCollide = false
	arrival.CanTouch = false
	arrival.CanQuery = false
	arrival.CastShadow = false
	arrival.Material = Enum.Material.SmoothPlastic
	arrival.Transparency = 1
	arrival.Size = Vector3.new(ARRIVAL_DIAMETER, DASH_THICKNESS, ARRIVAL_DIAMETER)
	local arrivalDecal = Instance.new("Decal")
	arrivalDecal.Face = Enum.NormalId.Top
	arrivalDecal.Texture = UIImages.get("guide_arrivee") or ""
	arrivalDecal.Transparency = 1
	arrivalDecal.Parent = arrival
	arrival.Parent = folder
	local arrivalAngle = 0
	local arrivalGoal: Vector3? = nil
	local arrivalGround = Vector3.zero

	local active = false
	local targetPart: BasePart? = nil
	local targetPosition: Vector3? = nil
	local curve: { Sample }? = nil
	local totalLength = 0
	local phase = 0
	local lastStart: Vector3? = nil
	local lastGoal: Vector3? = nil
	local lastCompute = 0
	local lastUpdate = 0

	local function hideDashes()
		for _, decal in dashDecals do
			decal.Transparency = 1
		end
		arrivalDecal.Transparency = 1
	end

	local function currentGoal(): Vector3?
		if targetPart then
			if not targetPart.Parent then
				return nil
			end
			local guide = targetPart:FindFirstChild("Guide")
			if guide and guide:IsA("Attachment") then
				return guide.WorldPosition
			end
			return targetPart.Position
		end
		return targetPosition
	end

	local function ignoreList(): { Instance }
		local ignore: { Instance } = { folder }
		local character = player.Character
		if character then
			table.insert(ignore, character)
		end
		return ignore
	end

	local function recompute(startPosition: Vector3, goalPosition: Vector3)
		local points: { Vector3 } = {}
		local ok = pcall(function()
			local path = PathfindingService:CreatePath({
				AgentRadius = 2,
				AgentHeight = 5,
				AgentCanJump = true,
				WaypointSpacing = 4,
			})
			path:ComputeAsync(startPosition, goalPosition)
			if path.Status == Enum.PathStatus.Success then
				for _, waypoint in ipairs(path:GetWaypoints()) do
					table.insert(points, waypoint.Position)
				end
			end
		end)
		if not ok or #points < 2 then
			points = { startPosition, goalPosition }
		end
		curve = buildCurve(points, ignoreList(), config.height)
		totalLength = if #curve > 0 then curve[#curve].length else 0
		lastStart = startPosition
		lastGoal = goalPosition
		lastCompute = os.clock()
	end

	local function updateDashes()
		local current = curve
		if not current or totalLength <= 0 then
			hideDashes()
			return
		end
		local spacing = config.length + config.gap
		local count = math.clamp(math.floor(totalLength / spacing), 1, config.maxDashes)
		for i, dash in dashes do
			if i <= count then
				local arc = ((i - 1) * spacing + phase) % totalLength
				local position, tangent = sampleAt(current, arc)
				local flat = Vector3.new(tangent.X, 0, tangent.Z)
				if flat.Magnitude < 0.001 then
					flat = Vector3.new(0, 0, -1)
				end
				local decal = dashDecals[i]
				-- Les 2 derniers tirets avant la cible deviennent des tirets-flèches (Part 1,2 × 0,05 × 1,2).
				local isArrow = arrowImage ~= nil and arc > totalLength - ARROW_DASHES * spacing
				-- Le haut de l'image d'un Decal Top regarde vers l'arrière de la Part (vérifié en Play) : demi-tour de la flèche.
				dash.CFrame = CFrame.lookAt(position, position + flat.Unit)
					* (if isArrow then CFrame.Angles(0, math.pi, 0) else CFrame.identity)
				dash.Size = if isArrow
					then Vector3.new(1.2, DASH_THICKNESS, 1.2)
					else Vector3.new(config.width, DASH_THICKNESS, config.length)
				decal.Texture = if isArrow then arrowImage :: string else (dashImage or "")
				decal.Transparency = 0.05
			else
				dashDecals[i].Transparency = 1
			end
		end
	end

	local heartbeat = RunService.Heartbeat:Connect(function(delta)
		if not active then
			return
		end
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		if not root then
			hideDashes()
			return
		end
		local goal = currentGoal()
		if not goal then
			hideDashes()
			return
		end
		-- Zone d'arrivée : posée au sol sous la cible (le sol est mesuré quand la cible change), elle reste visible.
		if arrivalGoal == nil or (goal - arrivalGoal).Magnitude > 1 then
			arrivalGoal = goal
			arrivalGround = groundPosition(goal, ignoreList(), 0.06)
		end
		arrivalAngle = (arrivalAngle + delta * ARRIVAL_SPIN) % 360
		arrival.CFrame = CFrame.new(arrivalGround) * CFrame.Angles(0, math.rad(arrivalAngle), 0)
		arrivalDecal.Transparency = 0.1
		if (root.Position - goal).Magnitude <= config.arriveRadius then
			for _, decal in dashDecals do
				decal.Transparency = 1
			end
			return
		end
		local now = os.clock()
		local startMoved = lastStart == nil
			or (root.Position - lastStart :: Vector3).Magnitude > config.recalcDistance
		local goalMoved = lastGoal ~= nil and (goal - (lastGoal :: Vector3)).Magnitude > 1
		if (startMoved or goalMoved) and now - lastCompute > 0.5 then
			recompute(root.Position, goal)
		end
		if not curve then
			return
		end
		phase = (phase + delta * config.speed) % math.max(totalLength, 0.001)
		if now - lastUpdate >= 1 / config.updateHz then
			lastUpdate = now
			updateDashes()
		end
	end)

	local function stop()
		active = false
		targetPart = nil
		targetPosition = nil
		curve = nil
		totalLength = 0
		hideDashes()
	end

	local guide: Guide
	guide = {
		setTarget = function(_self: Guide, target: BasePart | Vector3)
			if typeof(target) == "Vector3" then
				if targetPosition == target and targetPart == nil then
					return
				end
				targetPart = nil
				targetPosition = target
			else
				local part = target :: BasePart
				if targetPart == part then
					return
				end
				targetPart = part
				targetPosition = nil
			end
			active = true
			lastStart = nil
			lastGoal = nil
			lastCompute = 0
		end,
		clear = function(_self: Guide)
			stop()
		end,
		destroy = function(_self: Guide)
			heartbeat:Disconnect()
			stop()
			folder:Destroy()
		end,
		isActive = function(_self: Guide)
			return active and curve ~= nil
		end,
	}
	return guide
end

return GuidePath
