--!strict
-- Effets d'ambiance des 4 stades de match du palier 1, côté client uniquement, actifs seulement pendant un match
-- dans le stade (attribut joueur « MatchZone » = id du stade, voir ZoneLighting). Modèle : StadiumFX.
-- Les données viennent de Config/VenueLights.VENUES[id].fx (généré par tools/gen_venue_lights.js) :
-- • Port-Gris : faisceau du phare qui fait 1 tour en 12 s (lumière + faisceau visible) ;
-- • Ranch Tornado : éolienne « Windmill_Fan » qui tourne (pivot et vitesse de ranch_markers.json), paille au vent ;
-- • Ville Néon : pluie fine autour de la caméra ; étoiles du ciel ;
-- • Brumenoire : nappes de brume au ras du sol, corbeaux qui tournent au-dessus du cimetière, lune et étoiles.
-- Le ciel (étoiles, lune, taille du soleil) est appliqué à Lighting.Sky puis rétabli en sortant.
-- « Réduire les animations » : plus rien ne bouge (rotations, paille, brume, corbeaux) ; seule la pluie reste, moins dense.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local VenueLights = require(Config:WaitForChild("VenueLights"))
local MatchVenues = require(Config:WaitForChild("MatchVenues"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local player = Players.LocalPlayer

local RETRY = 1 -- délai entre deux recherches d'une pièce pas encore arrivée chez ce client (s)
local TEX_SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local TEX_SPARKLES = "rbxasset://textures/particles/sparkles_main.dds"

type Effect = {
	update: ((t: number, dt: number, camera: CFrame) -> ())?,
	destroy: () -> (),
}

local VenueFX = {}

local function toColor(v: Vector3): Color3
	return Color3.new(v.X, v.Y, v.Z)
end

local function holder(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = parent
	return part
end

-- ─── Ciel (étoiles, lune, taille du soleil) ────────────────────────────────

local function makeSky(def: { [string]: any }): Effect
	local sky = Lighting:FindFirstChildOfClass("Sky")
	local created = false
	if not sky then
		sky = Instance.new("Sky")
		sky.Name = "VenueSky"
		sky.Parent = Lighting
		created = true
	end
	local target = sky :: any
	local saved: { [string]: any } = {}
	for prop, value in def do
		saved[prop] = target[prop]
		target[prop] = value
	end
	return {
		destroy = function()
			if created then
				(sky :: Instance):Destroy()
			elseif (sky :: Instance).Parent then
				for prop, value in saved do
					target[prop] = value
				end
			end
		end,
	}
end

-- ─── Pièce qui tourne (éolienne) ───────────────────────────────────────────

local function makeRotating(
	def: { part: string, pivot: Vector3, axis: Vector3, rpm: number },
	model: () -> Instance?,
	center: Vector3
): Effect
	local target: Instance? = nil
	local rest = CFrame.identity
	local nextTry = 0
	local pivot = center + def.pivot
	local axis = if def.axis.Magnitude > 0 then def.axis.Unit else Vector3.zAxis
	local speed = def.rpm * 2 * math.pi / 60

	local function place(cframe: CFrame)
		local t = target
		if t and t:IsA("BasePart") then
			t.CFrame = cframe
		elseif t and t:IsA("Model") then
			t:PivotTo(cframe)
		end
	end

	return {
		update = function(t)
			if not target then
				if t < nextTry then
					return
				end
				nextTry = t + RETRY
				local root = model()
				local found = if root then root:FindFirstChild(def.part, true) else nil
				if not found then
					return
				end
				target = found
				rest = if found:IsA("Model")
					then found:GetPivot()
					elseif found:IsA("BasePart") then found.CFrame
					else rest
			end
			place(CFrame.new(pivot) * CFrame.fromAxisAngle(axis, t * speed) * CFrame.new(-pivot) * rest)
		end,
		destroy = function()
			if target and target.Parent then
				place(rest)
			end
		end,
	}
end

-- ─── Faisceau du phare ─────────────────────────────────────────────────────

local function makeLighthouse(
	def: { light: string, period: number, length: number },
	model: () -> Instance?,
	parent: Instance
): Effect
	local attachment: Attachment? = nil
	local rest = CFrame.identity
	local nextTry = 0
	local source: Part? = nil
	local tip: Attachment? = nil
	local beam: Beam? = nil

	local function ensureBeam(lamp: Part)
		local part = holder(parent, "LighthouseBeam", Vector3.one, lamp.CFrame)
		local a0 = Instance.new("Attachment")
		a0.Parent = part
		local a1 = Instance.new("Attachment")
		a1.Parent = part
		local b = Instance.new("Beam")
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.FaceCamera = true
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Color = ColorSequence.new(Color3.fromRGB(255, 238, 190))
		b.Width0 = 3
		b.Width1 = 26
		b.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(0.7, 0.88),
			NumberSequenceKeypoint.new(1, 1),
		})
		b.Segments = 1
		b.Parent = part
		source, tip, beam = part, a1, b
	end

	return {
		update = function(t)
			if not attachment then
				if t < nextTry then
					return
				end
				nextTry = t + RETRY
				local root = model()
				local lights = if root then root:FindFirstChild("Lights") else nil
				local lamp = if lights then lights:FindFirstChild(def.light) else nil
				local found = if lamp then lamp:FindFirstChildOfClass("Attachment") else nil
				if not (lamp and lamp:IsA("BasePart") and found) then
					return
				end
				attachment = found
				rest = found.CFrame
				ensureBeam(lamp)
			end
			local a = attachment :: Attachment
			local turn = CFrame.Angles(0, -2 * math.pi * t / def.period, 0)
			a.CFrame = turn * rest
			if tip and source then
				tip.WorldPosition = source.Position + (turn * rest).LookVector * def.length
			end
		end,
		destroy = function()
			if attachment and attachment.Parent then
				attachment.CFrame = rest
			end
			if beam then
				beam.Enabled = false
			end
		end,
	}
end

-- ─── Pluie ─────────────────────────────────────────────────────────────────

local function makeRain(def: { rate: number, reducedRate: number, color: Vector3 }, parent: Instance): Effect
	local reduced = Theme.reducedMotion
	local part = holder(parent, "Rain", Vector3.new(170, 1, 170), CFrame.new(0, 0, 0))
	local e = Instance.new("ParticleEmitter")
	e.Texture = TEX_SPARKLES
	e.Color = ColorSequence.new(toColor(def.color))
	e.LightEmission = 0.6
	e.LightInfluence = 0.2
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.EmissionDirection = Enum.NormalId.Bottom
	e.SpreadAngle = Vector2.new(2, 2)
	e.Speed = NumberRange.new(95, 115)
	e.Lifetime = NumberRange.new(0.6, 0.7)
	e.Size = NumberSequence.new(if reduced then 0.6 else 0.8)
	e.Squash = NumberSequence.new(-6) -- étire le point de lumière en trait : sans ça, la pluie ressemble à de la neige
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.1, 0.3),
		NumberSequenceKeypoint.new(0.9, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Rate = if reduced then def.reducedRate else def.rate
	e.Parent = part
	return {
		update = function(_, _, camera)
			part.CFrame = CFrame.new(camera.Position + Vector3.new(0, 42, 0))
		end,
		destroy = function()
			part:Destroy()
		end,
	}
end

-- ─── Paille et poussière dorée ─────────────────────────────────────────────

local function makeStraw(def: { wind: Vector3, rate: number }, parent: Instance): Effect
	local part = holder(parent, "Straw", Vector3.new(170, 40, 170), CFrame.new(0, 0, 0))
	local e = Instance.new("ParticleEmitter")
	e.Texture = TEX_SPARKLES
	e.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 220, 130)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(226, 170, 80)),
	})
	e.LightEmission = 0.25
	e.LightInfluence = 0.5
	e.EmissionDirection = Enum.NormalId.Right -- vent vers +X
	e.SpreadAngle = Vector2.new(30, 30)
	e.Speed = NumberRange.new(math.abs(def.wind.X) * 0.5, math.abs(def.wind.X) * 0.9)
	e.Acceleration = Vector3.new(0, def.wind.Y, 0)
	e.Lifetime = NumberRange.new(6, 9)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0.9) })
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-120, 120)
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.2),
		NumberSequenceKeypoint.new(0.85, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Rate = def.rate
	e.Parent = part
	return {
		update = function(_, _, camera)
			part.CFrame = CFrame.new(camera.Position + Vector3.new(0, 8, 0))
		end,
		destroy = function()
			part:Destroy()
		end,
	}
end

-- ─── Brume au ras du sol ───────────────────────────────────────────────────

local function makeFog(
	def: { rate: number, color: Vector3, height: number },
	center: Vector3,
	parent: Instance
): Effect
	local part = holder(
		parent,
		"GroundFog",
		Vector3.new(460, 2, 320),
		CFrame.new(center + Vector3.new(0, def.height, 0))
	)
	local e = Instance.new("ParticleEmitter")
	e.Texture = TEX_SMOKE
	e.Color = ColorSequence.new(toColor(def.color))
	e.LightEmission = 0
	e.LightInfluence = 1
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(180, 180)
	e.Speed = NumberRange.new(0.5, 1.5)
	e.Acceleration = Vector3.new(2, 0, 0.5)
	e.Lifetime = NumberRange.new(16, 20)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 40), NumberSequenceKeypoint.new(1, 70) })
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-4, 4)
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.9),
		NumberSequenceKeypoint.new(0.75, 0.9),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Rate = def.rate
	e.Parent = part
	e:Emit(math.floor(def.rate * 14)) -- nappes déjà en place à l'arrivée
	return {
		destroy = function()
			part:Destroy()
		end,
	}
end

-- ─── Corbeaux (petites pièces simples qui tournent en cercle) ──────────────

type Crow = { body: Part, left: Part, right: Part, radius: number, phase: number, flap: number }

local function makeCrows(
	def: { center: Vector3, radius: number, count: number, period: number },
	center: Vector3,
	parent: Instance
): Effect
	local folder = Instance.new("Folder")
	folder.Name = "Crows"
	folder.Parent = parent
	local scale = 2.2
	local black = Color3.fromRGB(14, 12, 20)
	local crows: { Crow } = {}
	local function piece(name: string, size: Vector3): Part
		local p = holder(folder, name, size, CFrame.identity)
		p.Color = black
		p.Material = Enum.Material.SmoothPlastic
		p.Transparency = 0
		return p
	end
	for i = 1, def.count do
		table.insert(crows, {
			body = piece("Body", Vector3.new(0.7, 0.55, 1.9) * scale),
			left = piece("WingL", Vector3.new(2.3, 0.1, 1.0) * scale),
			right = piece("WingR", Vector3.new(2.3, 0.1, 1.0) * scale),
			radius = def.radius * (0.65 + 0.35 * math.abs(math.sin(i * 1.7))),
			phase = (i - 1) / def.count * 2 * math.pi,
			flap = 7 + (i % 3),
		})
	end
	local origin = center + def.center
	return {
		update = function(t)
			for i, c in crows do
				local angle = 2 * math.pi * t / def.period + c.phase
				local height = 7 * math.sin(t * 0.4 + i * 2.1)
				local pos = origin
					+ Vector3.new(math.cos(angle) * c.radius, height, math.sin(angle) * c.radius)
				local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
				local body = CFrame.lookAt(pos, pos + tangent) * CFrame.Angles(0, 0, 0.25) -- légère inclinaison dans le virage
				-- Battements par séries, puis plané.
				local beat = math.sin(t * 0.8 + c.phase)
				local flap = if beat > -0.2 then 0.7 * math.sin(t * c.flap + c.phase) else 0.15
				c.body.CFrame = body
				c.left.CFrame = body
					* CFrame.new(-0.4 * scale, 0, 0)
					* CFrame.Angles(0, 0, -flap)
					* CFrame.new(-1.15 * scale, 0, 0)
				c.right.CFrame = body
					* CFrame.new(0.4 * scale, 0, 0)
					* CFrame.Angles(0, 0, flap)
					* CFrame.new(1.15 * scale, 0, 0)
			end
		end,
		destroy = function()
			folder:Destroy()
		end,
	}
end

-- ─── Zone ──────────────────────────────────────────────────────────────────

local effects: { Effect } = {}
local folder: Folder? = nil
local connection: RBXScriptConnection? = nil
local currentZone: string? = nil

local function leave()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	for _, effect in effects do
		effect.destroy()
	end
	effects = {}
	if folder then
		folder:Destroy()
		folder = nil
	end
	currentZone = nil
end

local function enter(id: string)
	local venue = VenueLights.VENUES[id]
	local data = MatchVenues.LIST[id]
	if not venue or not data then
		return
	end
	currentZone = id
	local fx = venue.fx
	local center = data.center
	local reduced = Theme.reducedMotion
	local root = Instance.new("Folder")
	root.Name = "VenueFX"
	root.Parent = Workspace
	folder = root

	local cache: Instance? = nil
	local function model(): Instance?
		if cache and cache.Parent then
			return cache
		end
		local maps = Workspace:FindFirstChild("Maps")
		cache = if maps then maps:FindFirstChild(id) else nil
		return cache
	end

	if fx.sky then
		table.insert(effects, makeSky(fx.sky :: any))
	end
	if fx.rain then
		table.insert(effects, makeRain(fx.rain, root))
	end
	if not reduced then
		for _, def in fx.rotating or {} do
			table.insert(effects, makeRotating(def, model, center))
		end
		if fx.lighthouse then
			table.insert(effects, makeLighthouse(fx.lighthouse, model, root))
		end
		if fx.straw then
			table.insert(effects, makeStraw(fx.straw, root))
		end
		if fx.fog then
			table.insert(effects, makeFog(fx.fog, center, root))
		end
		if fx.crows then
			table.insert(effects, makeCrows(fx.crows, center, root))
		end
	end

	local updaters: { (t: number, dt: number, camera: CFrame) -> () } = {}
	for _, effect in effects do
		if effect.update then
			table.insert(updaters, effect.update)
		end
	end
	if #updaters == 0 then
		return
	end
	local started = os.clock()
	connection = RunService.RenderStepped:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local t = os.clock() - started
		local cframe = camera.CFrame
		for _, update in updaters do
			update(t, dt, cframe)
		end
	end)
end

function VenueFX.start()
	local function apply()
		local zone = player:GetAttribute("MatchZone")
		local wanted = if type(zone) == "string" and VenueLights.VENUES[zone] then zone else nil
		if wanted == currentZone then
			return
		end
		leave()
		if wanted then
			enter(wanted)
		end
	end
	player:GetAttributeChangedSignal("MatchZone"):Connect(apply)
	Theme.onReducedMotion(function()
		-- Le réglage change en cours de match : on reconstruit les effets avec la bonne densité.
		local zone = currentZone
		if zone then
			leave()
			enter(zone)
		end
	end)
	apply()
end

return VenueFX
