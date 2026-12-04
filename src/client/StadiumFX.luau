--!strict
-- Effets d'ambiance du Grand Stade National (add_life.py), boucle de 10 s, côté client uniquement,
-- actifs seulement quand le joueur est au stade (attribut « Location » = "Stadium").
-- • Trophée holographique au-dessus du rond central : rotation, flottement, étoiles en orbite, anneaux.
-- • Confettis en particules au-dessus de la cuvette.
-- • Jets de flammes allumés par paires toutes les 1,25 s (rafale 0,75 s).
-- • Panneaux LED qui défilent (couleurs bleu / or / blanc / marine), faisceaux qui balaient le ciel.
-- • Public : petits sauts et « ola » qui fait le tour du stade toutes les 20 s.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Stadium = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Stadium")
local StadiumMap = require(Stadium:WaitForChild("StadiumMap"))
local StadiumData = require(Stadium:WaitForChild("StadiumData"))

local player = Players.LocalPlayer

local LOOP = 10
local GOLD = Color3.fromRGB(255, 199, 77)
local CYAN = Color3.fromRGB(64, 217, 255)
local CONFETTI_COLORS = {
	Color3.fromRGB(255, 199, 77),
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(46, 110, 230),
	Color3.fromRGB(230, 50, 60),
	Color3.fromRGB(60, 210, 110),
	Color3.fromRGB(255, 120, 190),
}
-- Pas de blanc : un anneau néon blanc éblouit au niveau du terrain.
local LED_COLORS = {
	Color3.fromRGB(46, 110, 230),
	Color3.fromRGB(230, 180, 60),
	Color3.fromRGB(26, 54, 140),
	Color3.fromRGB(200, 150, 40),
}
local LED_RATE = 0.8 -- changements de couleur par seconde
local PYRO_PERIOD = 1.25
local PYRO_BURST = 0.75
local CROWD_RATE = 1 / 30 -- mise à jour du public : 30 fois par seconde

local StadiumFX = {}

type Rest = { part: BasePart, rest: CFrame }

local function rotateAround(cf: CFrame, pivot: Vector3, rotation: CFrame): CFrame
	return CFrame.new(pivot) * rotation * CFrame.new(-pivot) * cf
end

local function neon(part: BasePart, color: Color3, transparency: number)
	if part:IsA("MeshPart") then
		part.TextureID = ""
	end
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.CastShadow = false
end

-- ─── Trophée holographique ─────────────────────────────────────────────────

local function makeTrophy(geometry: Instance, frame: StadiumMap.Frame): (t: number) -> ()
	local function get(name: string): Rest?
		local part = geometry:FindFirstChild(name)
		return if part and part:IsA("BasePart") then { part = part, rest = part.CFrame } else nil
	end
	local body: { Rest } = {}
	for _, name in
		{
			"Holo_Trophy_Cup",
			"Holo_Trophy_Cup__Edge",
			"Holo_Trophy_HandleL",
			"Holo_Trophy_HandleR",
			"Holo_Trophy_Star",
		}
	do
		local r = get(name)
		if r then
			neon(r.part, GOLD, if name == "Holo_Trophy_Star" then 0.1 else 0.4)
			table.insert(body, r)
		end
	end
	local orbs: { Rest } = {}
	for i = 0, 10 do
		local r = get(("Holo_Trophy_Orb%02d"):format(i))
		if r then
			neon(r.part, CYAN, 0.1)
			table.insert(orbs, r)
		end
	end
	local rings: { Rest } = {}
	for i = 0, 2 do
		local r = get("Holo_Trophy_Ring" .. i)
		if r then
			neon(r.part, if i == 2 then GOLD else CYAN, 0.15)
			table.insert(rings, r)
		end
	end
	-- Créateur (2026-12-02) : plus de faisceau lumineux sur le milieu de terrain ; le terrain est éclairé en entier.
	local beamPart = get("Holo_Trophy_Beam")
	if beamPart then
		beamPart.part.Transparency = 1
	end
	local beam: any = nil
	local emitter = get("Holo_Trophy_Emitter")
	if emitter then
		neon(emitter.part, CYAN, 0.2)
	end
	local pivot = StadiumMap.toWorld(frame, Vector3.new(0, 0, 16))
	-- (Lumière dorée du trophée retirée : elle faisait une tache sur le rond central.)

	return function(t)
		local turn = 2 * math.pi * (t % LOOP) / LOOP
		local lift = Vector3.new(0, 3 * math.sin(2 * math.pi * t / 5), 0)
		local spin = CFrame.Angles(0, turn, 0)
		for _, r in body do
			r.part.CFrame = rotateAround(r.rest, pivot, spin) + lift
		end
		local counter = CFrame.Angles(0, -turn, 0)
		for _, r in orbs do
			r.part.CFrame = rotateAround(r.rest, pivot, counter) + lift * 0.5
		end
		for i, r in rings do
			local axis = if i == 2
				then Vector3.yAxis
				else Vector3.new(if i == 1 then 0.2 else -0.2, 1, 0).Unit
			local sign = if i % 2 == 0 then 1 else -1
			r.part.CFrame = rotateAround(r.rest, r.rest.Position, CFrame.fromAxisAngle(axis, sign * turn))
		end
		if beam then
			beam.part.CFrame = rotateAround(beam.rest, beam.rest.Position, CFrame.Angles(0, turn * 0.5, 0))
			beam.part.Transparency = 0.9 + 0.04 * math.sin(2 * math.pi * t / 2.5)
		end
	end
end

-- ─── Confettis ─────────────────────────────────────────────────────────────

local function makeConfetti(map: Model, frame: StadiumMap.Frame, parent: Instance): { ParticleEmitter }
	local texture = map:GetAttribute("ConfettiTexture")
	local area = Instance.new("Part")
	area.Name = "ConfettiArea"
	area.Size = Vector3.new(273 * frame.scale, 1, 189 * frame.scale)
	area.CFrame = CFrame.new(frame.origin + Vector3.new(0, 150, 0))
	area.Transparency = 1
	area.Anchored = true
	area.CanCollide = false
	area.CanQuery = false
	area.CanTouch = false
	area.Parent = parent
	local emitters = {}
	for _, c in CONFETTI_COLORS do
		local e = Instance.new("ParticleEmitter")
		if type(texture) == "string" then
			e.Texture = texture
		end
		e.Color = ColorSequence.new(c)
		e.LightEmission = 0.3
		e.Rate = 30 -- ART-005 : densité des confettis −40 %
		e.Lifetime = NumberRange.new(11, 13)
		e.Speed = NumberRange.new(9, 13)
		e.EmissionDirection = Enum.NormalId.Bottom
		e.SpreadAngle = Vector2.new(25, 25)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-360, 360)
		e.Size = NumberSequence.new(1.3)
		e.Drag = 0.4
		e.Enabled = false
		e.Parent = area
		table.insert(emitters, e)
	end
	return emitters
end

-- ─── Flammes ───────────────────────────────────────────────────────────────

type Jet = { emitter: ParticleEmitter, fire: Fire, light: PointLight }

local function makePyro(frame: StadiumMap.Frame, parent: Instance): { Jet }
	local jets = {}
	for i, p in StadiumData.PYRO do
		local base = Instance.new("Part")
		base.Name = "Pyro_" .. i
		base.Size = Vector3.new(1, 1, 1)
		base.CFrame = CFrame.new(StadiumMap.toWorld(frame, p + Vector3.new(0, 0, 0.6)))
		base.Transparency = 1
		base.Anchored = true
		base.CanCollide = false
		base.CanQuery = false
		base.CanTouch = false
		base.Parent = parent
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/fire_main.dds"
		e.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 180)),
			ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 140, 30)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 40, 10)),
		})
		e.LightEmission = 1
		e.Rate = 120
		e.Lifetime = NumberRange.new(0.6, 0.9)
		e.Speed = NumberRange.new(28, 36)
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(6, 6)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 7) })
		e.Transparency =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		e.Enabled = false
		e.Parent = base
		local fire = Instance.new("Fire")
		fire.Size = 8
		fire.Heat = 20
		fire.Enabled = false
		fire.Parent = base
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 150, 60)
		light.Range = 30
		light.Brightness = 3
		light.Enabled = false
		light.Parent = base
		table.insert(jets, { emitter = e, fire = fire, light = light })
	end
	return jets
end

-- ─── Faisceaux dans le ciel ────────────────────────────────────────────────

type SkyBeam = { tip: Attachment, base: Vector3, top: Vector3, phase: number }

local function makeSkyBeams(frame: StadiumMap.Frame, parent: Instance): { SkyBeam }
	local beams = {}
	for i, b in StadiumData.SKY_BEAMS do
		local base = StadiumMap.toWorld(frame, b.base)
		local top = StadiumMap.toWorld(frame, b.top)
		local holder = Instance.new("Part")
		holder.Name = "SkyBeam_" .. i
		holder.Size = Vector3.new(1, 1, 1)
		holder.CFrame = CFrame.new(base)
		holder.Transparency = 1
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.CanTouch = false
		holder.Parent = parent
		local a0 = Instance.new("Attachment")
		a0.Parent = holder
		local a1 = Instance.new("Attachment")
		a1.WorldPosition = top
		a1.Parent = holder
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Color = ColorSequence.new(Color3.fromRGB(200, 225, 255))
		beam.Width0 = 6
		beam.Width1 = 50
		beam.Transparency =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.85), NumberSequenceKeypoint.new(1, 1) })
		beam.Segments = 1
		beam.Parent = holder
		table.insert(beams, { tip = a1, base = base, top = top, phase = (i - 1) / #StadiumData.SKY_BEAMS })
	end
	return beams
end

-- ─── Public ────────────────────────────────────────────────────────────────

type CrowdPart = { part: BasePart, rest: CFrame, angle: number, jump: number }

local function collectCrowd(map: Model, center: Vector3): { CrowdPart }
	local list = {}
	local crowd = map:FindFirstChild(StadiumMap.CROWD_FOLDER)
	if not crowd then
		return list
	end
	local rng = Random.new(3)
	for _, part in crowd:GetDescendants() do
		if part:IsA("BasePart") then
			local offset = part.Position - center
			table.insert(list, {
				part = part,
				rest = part.CFrame,
				angle = math.atan2(offset.Z, offset.X),
				jump = rng:NextNumber(0, 2 * math.pi),
			})
		end
	end
	return list
end

-- ─── Démarrage ─────────────────────────────────────────────────────────────

function StadiumFX.start()
	task.spawn(function()
		local maps = workspace:WaitForChild("Maps", 60)
		local map = if maps then maps:WaitForChild(StadiumMap.MAP_NAME, 60) else nil
		if not map or not map:IsA("Model") then
			return
		end
		local frame = StadiumMap.frame(map)
		local geometry = map:WaitForChild("Geometry", 30)
		if not frame or not geometry then
			return
		end
		local fxFolder = Instance.new("Folder")
		fxFolder.Name = "LocalFX"
		fxFolder.Parent = map

		local trophy = makeTrophy(geometry, frame)
		local confetti = makeConfetti(map, frame, fxFolder)
		local jets = makePyro(frame, fxFolder)
		local skyBeams = makeSkyBeams(frame, fxFolder)
		local led = geometry:FindFirstChild("LED_Boards")
		if led and led:IsA("BasePart") then
			neon(led, LED_COLORS[1], 0)
			-- Mat, pas néon : le bloom les rendait aveuglants au niveau du terrain (créateur : « pas de lumière aveuglante »).
			led.Material = Enum.Material.SmoothPlastic
		end
		-- Le public est créé par le serveur : on le relève quand il est arrivé chez ce client.
		local crowd: { CrowdPart }? = nil
		local crowdParts: { BasePart } = {}
		local crowdFrames: { CFrame } = {}

		local active = false
		local started = os.clock()
		local crowdClock = 0

		local function setActive(value: boolean)
			if value == active then
				return
			end
			active = value
			for _, e in confetti do
				e.Enabled = value
			end
			if not value then
				for _, jet in jets do
					jet.emitter.Enabled = false
					jet.fire.Enabled = false
					jet.light.Enabled = false
				end
			end
		end
		local function onLocation()
			setActive(player:GetAttribute("Location") == "Stadium")
		end
		player:GetAttributeChangedSignal("Location"):Connect(onLocation)
		onLocation()

		RunService.Heartbeat:Connect(function(dt)
			if not active then
				return
			end
			local t = os.clock() - started
			trophy(t)

			-- Flammes : paires (0,4), (1,5), (2,6), (3,7) toutes les 1,25 s, rafale de 0,75 s.
			local pairs = math.max(1, #jets // 2)
			local slot = math.floor(t / PYRO_PERIOD) % pairs
			local burning = (t % PYRO_PERIOD) < PYRO_BURST
			for i, jet in jets do
				local on = burning and ((i - 1) % pairs) == slot
				if jet.emitter.Enabled ~= on then
					jet.emitter.Enabled = on
					jet.fire.Enabled = on
					jet.light.Enabled = on
				end
			end

			-- LED : défilement des couleurs.
			if led and led:IsA("BasePart") then
				led.Color = LED_COLORS[math.floor(t * LED_RATE) % #LED_COLORS + 1]
			end

			-- Faisceaux : balayage ±20° sur 10 s, décalé par faisceau.
			for _, b in skyBeams do
				local swing = math.rad(20) * math.sin(2 * math.pi * (t / LOOP + b.phase))
				local axis = (b.base - frame.origin) * Vector3.new(1, 0, 1)
				local tangent = if axis.Magnitude > 1 then axis.Unit:Cross(Vector3.yAxis) else Vector3.xAxis
				b.tip.WorldPosition = b.base
					+ CFrame.fromAxisAngle(tangent, swing):VectorToWorldSpace(b.top - b.base)
			end

			-- Public : sauts aléatoires + ola (30 fois par seconde, déplacement groupé).
			crowdClock += dt
			if crowdClock < CROWD_RATE then
				return
			end
			crowdClock = 0
			if crowd == nil then
				local found = collectCrowd(map :: Model, frame.origin)
				if #found == 0 then
					return
				end
				crowd = found
				for i, c in found do
					crowdParts[i] = c.part
				end
			end
			local front = 2 * math.pi * ((t % StadiumMap.WAVE_PERIOD) / StadiumMap.WAVE_PERIOD) - math.pi
			for i, c in crowd :: { CrowdPart } do
				local d = c.angle - front
				d = (d + math.pi) % (2 * math.pi) - math.pi
				local wave = StadiumMap.WAVE_HEIGHT * math.exp(-(d * d) / 0.06)
				local jump = StadiumMap.JUMP_HEIGHT * math.max(0, math.sin(t * 3 + c.jump)) ^ 4
				crowdFrames[i] = c.rest + Vector3.new(0, wave + jump, 0)
			end
			workspace:BulkMoveTo(crowdParts, crowdFrames, Enum.BulkMoveMode.FireCFrameChanged)
		end)
	end)
end

return StadiumFX
