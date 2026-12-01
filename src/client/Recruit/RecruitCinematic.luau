--!strict
-- Cinématique de recrutement (Recrutement_Stade.blend) : la révélation d'une recrue au Grand Stade, de nuit.
-- Blender anime la caméra et le joueur ; le code pilote tout le reste aux repères temporels du plan :
--   Pays → tifo avec le drapeau · Poste → code du poste projeté sur la pelouse (projecteurs éteints)
--   Club → l'écran cube descend avec le nom du club, flammes · Walkout → fumée au tunnel, silhouette
--   Reveal → lumière sur le joueur · Card → la fiche (PackOpening) glisse à l'écran · Fireworks, Impact…
-- Version « Normal » la première fois par rareté et par session, « Fast » ensuite ; toujours passable.
-- Tout est local au joueur ; la scène reste affichée derrière la fiche jusqu'à `finish()`.

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RecruitData = require(Shared:WaitForChild("Recruit"):WaitForChild("RecruitData"))
local StadiumMap = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumMap"))
local StadiumData = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumData"))
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local Countries = require(Config:WaitForChild("Countries"))
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))

local Client = script.Parent.Parent
local ZoneLighting = require(Client:WaitForChild("ZoneLighting"))
local UI = Client:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))

local color = Theme.Color
local font = Theme.Font
local player = Players.LocalPlayer

local RecruitCinematic = {}

-- Code du poste projeté sur la pelouse (comme dans le jeu).
local ROLE_CODE = { GK = "GB", DF = "DÉF", MF = "MIL", FW = "ATT" }

-- Nuit au stade, contraste fort, couleurs peu saturées, brume légère (rendu des vidéos d'aperçu).
local NIGHT = {
	LIGHTING = {
		ClockTime = 0.5,
		Brightness = 0.6,
		Ambient = Color3.fromRGB(34, 38, 54),
		OutdoorAmbient = Color3.fromRGB(40, 44, 62),
		EnvironmentDiffuseScale = 0.3,
		EnvironmentSpecularScale = 0.5,
		ExposureCompensation = 0,
		ColorShift_Top = Color3.new(0, 0, 0),
		ColorShift_Bottom = Color3.new(0, 0, 0),
	},
	ATMOSPHERE = {
		Density = 0.32,
		Haze = 2,
		Color = Color3.fromRGB(90, 100, 130),
		Decay = Color3.fromRGB(30, 34, 48),
		Glare = 0,
		Offset = 0,
	},
	BLOOM = { Intensity = 0.29, Size = 28, Threshold = 1.4 }, -- ART-005 : plafond de bloom 0,35 (× rareté ≤ 1,2)
}

-- Intensité des effets par rareté (comme `apply_rarity` dans recrutement/ambiance.py).
-- door = lueur de la porte du tunnel · sweep = faisceaux mobiles · mist = brume ajoutée ·
-- bloom = multiplicateur du Bloom · phones = densité des téléphones du public.
local RARITY_FX = {
	Common = { door = 0.5, sweep = 0.5, mist = 0.00, bloom = 0.55, phones = 2 },
	Rare = { door = 0.8, sweep = 0.75, mist = 0.02, bloom = 0.65, phones = 3 },
	Epic = { door = 1.1, sweep = 1.0, mist = 0.04, bloom = 0.75, phones = 4 },
	Legendary = { door = 1.5, sweep = 1.3, mist = 0.06, bloom = 0.9, phones = 5 },
	Mythic = { door = 1.9, sweep = 1.6, mist = 0.08, bloom = 1.05, phones = 6 },
	Secret = { door = 2.3, sweep = 1.9, mist = 0.1, bloom = 1.2, phones = 7 },
} :: { [string]: { door: number, sweep: number, mist: number, bloom: number, phones: number } }

-- Bouche du tunnel : 8 m × 4 m, cadre néon à 4,2 m (assets/blender/stade/build_stade.py, l. 314-325).
-- Dimensions en mètres, repère scène ; la pièce est légèrement en retrait dans l'ouverture, face au terrain (+Z).
local TUNNEL_DOOR = {
	width = 7.8,
	height = 3.9,
	depth = 0.3,
	offset = Vector3.new(0, 1.95, -0.3),
}

-- Séquence Secret (docs/design/PROMPTS_BLENDER_RECRUTEMENT.md § 6.6) : fausse piste Mythique (rouge),
-- glitch, coupure, éclair sur le rond central, puis noir et or. Valeurs regroupées pour être retouchées facilement.
local SECRET_FX = {
	gold = Color3.fromHex("FFB81F"),
	fakeMythic = Color3.fromHex("C8312B"),
	glitch = { blackChance = 0.3, jitter = 16, contrast = 1.8, saturation = 2.4 },
	strike = {
		at = Vector3.new(6, 0, 10), -- mètres, repère scène (rond central)
		segments = 8,
		height = 34, -- mètres
		duration = 0.28, -- s
		shake = 1.4,
	},
}

local seen: { [string]: number } = {}

local function setCoreGui(enabled: boolean)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, enabled)
	end)
end

local function sampleCFrame(row: { number }, first: number, origin: Vector3, scale: number): CFrame
	local i = first
	return CFrame.new(origin + Vector3.new(row[i], row[i + 1], row[i + 2]) * scale)
		* CFrame.new(0, 0, 0, row[i + 3], row[i + 4], row[i + 5], row[i + 6])
end

local function localPart(name: string, size: Vector3, cframe: CFrame, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function surfaceText(part: BasePart, face: Enum.NormalId, text: string, tint: Color3): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.LightInfluence = 0
	gui.Brightness = 2
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 12
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = font.display
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = tint
	label.TextStrokeColor3 = color.ink
	label.TextStrokeTransparency = 0.3
	label.Parent = gui
	return label
end

-- Mannequin R6 (proportions du mannequin Blender) : pièces locales recalées sur les os.
type Body = { parts: { BasePart }, offsets: { CFrame } }

local BONE_LENGTH = { 0.4, 0.72, 0.432, 0.684, 0.684, 0.72, 0.72 } -- mètres (os R6 du mannequin)
local BONE_SIZE = { -- studs (largeur, hauteur, profondeur)
	Vector3.new(1, 1, 1),
	Vector3.new(2.6, 2.6, 1.3),
	Vector3.new(1.5, 1.5, 1.5),
	Vector3.new(1.25, 2.45, 1.25),
	Vector3.new(1.25, 2.45, 1.25),
	Vector3.new(1.25, 2.6, 1.25),
	Vector3.new(1.25, 2.6, 1.25),
}

local function buildBody(parent: Instance, origin: Vector3, scale: number, shirt: Color3): Body
	local parts, offsets = {}, {}
	for i in RecruitData.BONES do
		local rest = sampleCFrame(RecruitData.REST[i], 1, origin, scale)
		-- Centre de la pièce : milieu de l'os ; pièce droite, de face vers le terrain (−Y Blender).
		local center = rest.Position + rest.UpVector * (BONE_LENGTH[i] * scale / 2)
		local partRest = CFrame.new(center) * CFrame.Angles(0, math.pi, 0)
		local part = localPart(RecruitData.BONES[i], BONE_SIZE[i], partRest, parent)
		part.Material = Enum.Material.SmoothPlastic
		part.Color = if i == 2
			then shirt
			elseif i >= 6 then Color3.fromRGB(30, 34, 48)
			else Color3.fromRGB(214, 166, 126)
		part.Transparency = if i == 1 then 1 else 0
		part.CastShadow = true
		parts[i] = part
		offsets[i] = rest:Inverse() * partRest
	end
	return { parts = parts, offsets = offsets }
end

local function poseBody(body: Body, row: { number }, origin: Vector3, scale: number)
	for i, part in body.parts do
		part.CFrame = sampleCFrame(row, (i - 1) * 7 + 1, origin, scale) * body.offsets[i]
	end
end

-- Joue la révélation de `playerId`. Renvoie quand la fiche doit apparaître (repère « Card ») ou si le joueur
-- passe : `passed`, puis `finish()` à appeler quand la fiche est fermée (rend la caméra et l'éclairage).
function RecruitCinematic.play(playerGui: PlayerGui, playerId: string): (boolean, () -> ())
	local def = PlayerCatalog.get(playerId)
	local map = StadiumMap.find()
	local frame = if map then StadiumMap.frame(map) else nil
	if not def or not map or not frame then
		return false, function() end
	end
	local rarity: Rarities.Rarity = def.rarity
	local fx = RARITY_FX[rarity] or RARITY_FX.Common
	local version = if (seen[rarity] or 0) >= 1 then "Fast" else "Normal"
	seen[rarity] = (seen[rarity] or 0) + 1
	local key = version .. "_" .. rarity
	local shot = RecruitData.SHOTS[key]
	local samples = RecruitData.CAMERAS[key]
	if not shot or not samples then
		return false, function() end
	end
	local origin, scale = frame.origin, frame.scale
	local ink = Theme.rarityInk(rarity)
	local markers = shot.markers
	-- Secret Normal : fausse piste Mythique (rouge) avant le glitch ; or après l'éclair.
	local secretStory = rarity == "Secret" and version == "Normal"
	local accent: Color3 = if secretStory then SECRET_FX.fakeMythic else ink

	-- ─── Décor local ───────────────────────────────────────────────────────
	local folder = Instance.new("Folder")
	folder.Name = "RecruitScene"
	folder.Parent = map
	local hidden: { { part: BasePart, transparency: number } } = {}
	local geometry = map:FindFirstChild("Geometry")
	if geometry then
		for _, part in geometry:GetChildren() do
			if part:IsA("BasePart") and string.sub(part.Name, 1, 11) == "Holo_Trophy" then
				table.insert(hidden, { part = part, transparency = part.Transparency })
				part.Transparency = 1
			end
		end
	end
	local floods: { { light: SpotLight, color: Color3, brightness: number } } = {}
	local lights = map:FindFirstChild(StadiumMap.LIGHTS_FOLDER)
	if lights then
		for _, light in lights:GetDescendants() do
			if light:IsA("SpotLight") then
				table.insert(floods, { light = light, color = light.Color, brightness = light.Brightness })
			end
		end
	end
	local function setFloods(level: number, tint: Color3?)
		for _, f in floods do
			f.light.Brightness = f.brightness * level
			f.light.Color = tint or f.color
		end
	end

	local toWorld = function(p: Vector3): Vector3
		return origin + p * scale
	end

	-- Tifo (tribune opposée au tunnel) avec le drapeau du pays.
	local tifoWidth, tifoHeight = 70 * scale * 0.5, 10 * scale * 0.5
	local tifoAt = toWorld(Vector3.new(0, 6, 60))
	local tifo = localPart(
		"Tifo",
		Vector3.new(tifoWidth, 0.1, 0.4),
		CFrame.lookAt(tifoAt, tifoAt - Vector3.zAxis),
		folder
	)
	tifo.Transparency = 1
	local tifoGui = Instance.new("SurfaceGui")
	tifoGui.Face = Enum.NormalId.Front
	tifoGui.LightInfluence = 0
	tifoGui.Brightness = 1.6
	tifoGui.Parent = tifo
	local country = Countries.get(def.country)
	if country then
		local flag = C.flag(tifoGui, 700, 100)
		flag.frame.Size = UDim2.fromScale(1, 1)
		flag.set(country.flag)
	end

	-- Code du poste projeté sur la pelouse.
	local decalAt = toWorld(RecruitData.POINTS.PositionDecal)
	local decal = localPart(
		"PositionDecal",
		Vector3.new(36 * scale * 0.5, 0.1, 14 * scale * 0.5),
		CFrame.new(decalAt),
		folder
	)
	decal.Transparency = 1
	local decalLabel = surfaceText(decal, Enum.NormalId.Top, ROLE_CODE[def.role] or "", accent)
	local decalGui = decal:FindFirstChildWhichIsA("SurfaceGui") :: SurfaceGui
	decalGui.Enabled = false

	-- Écran cube au-dessus du rond central, avec le nom du club.
	local cube = 8 * scale
	local screenTop = toWorld(Vector3.new(0, RecruitData.SCREEN_HEIGHT.start + 4, 0))
	local screenLow = toWorld(Vector3.new(0, RecruitData.SCREEN_HEIGHT.finish + 4, 0))
	local screen = localPart("Screen", Vector3.new(cube, cube, cube), CFrame.new(screenTop), folder)
	screen.Material = Enum.Material.SmoothPlastic
	screen.Color = Color3.fromRGB(16, 20, 30)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
		surfaceText(screen, face, def.origin, color.white)
	end
	for _, gui in screen:GetChildren() do
		if gui:IsA("SurfaceGui") then
			gui.Enabled = false
		end
	end

	-- Flammes, fumée, feux d'artifice.
	local function emitterAt(position: Vector3, props: { [string]: any }): ParticleEmitter
		local holder = localPart("FX", Vector3.one, CFrame.new(position), folder)
		holder.Transparency = 1
		local e = Instance.new("ParticleEmitter")
		for k, v in props do
			(e :: any)[k] = v
		end
		e.Enabled = false
		e.Parent = holder
		return e
	end
	local pyro: { ParticleEmitter } = {}
	for _, p in RecruitData.PYRO do
		table.insert(
			pyro,
			emitterAt(toWorld(p), {
				Texture = "rbxasset://textures/particles/fire_main.dds",
				Color = ColorSequence.new(Color3.fromRGB(255, 220, 150), Color3.fromRGB(255, 90, 20)),
				LightEmission = 1,
				Rate = 90,
				Lifetime = NumberRange.new(0.6, 0.9),
				Speed = NumberRange.new(26, 34),
				EmissionDirection = Enum.NormalId.Top,
				SpreadAngle = Vector2.new(6, 6),
				Size = NumberSequence.new(3, 7),
				Transparency = NumberSequence.new(0.1, 1),
			})
		)
	end
	local smoke = emitterAt(toWorld(RecruitData.POINTS.SmokeTunnel), {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(190, 195, 210)),
		Rate = 30,
		Lifetime = NumberRange.new(2.5, 3.5),
		Speed = NumberRange.new(3, 6),
		SpreadAngle = Vector2.new(60, 25),
		Size = NumberSequence.new(6, 16),
		Transparency = NumberSequence.new(0.5, 1),
	})
	local fireworks: { ParticleEmitter } = {}
	for _, p in RecruitData.FIREWORKS do
		table.insert(
			fireworks,
			emitterAt(toWorld(p), {
				Color = ColorSequence.new(accent, color.white),
				LightEmission = 1,
				Lifetime = NumberRange.new(1.2, 1.8),
				Speed = NumberRange.new(30, 45),
				SpreadAngle = Vector2.new(180, 180),
				Drag = 2,
				Size = NumberSequence.new(1.2, 0),
			})
		)
	end

	-- Joueur (marche du tunnel au point de révélation) et ses lumières.
	local body = buildBody(folder, origin, scale, ink)
	for _, part in body.parts do
		part.Parent = nil
	end
	local reveal = toWorld(RecruitData.POINTS.RevealSpot)
	local keyHolder =
		localPart("RevealKey", Vector3.one, CFrame.lookAt(reveal + Vector3.new(0, 30, 40), reveal), folder)
	keyHolder.Transparency = 1
	local keyLight = Instance.new("SpotLight")
	keyLight.Face = Enum.NormalId.Front
	keyLight.Angle = 30
	keyLight.Range = 60
	keyLight.Brightness = 0
	keyLight.Color = Color3.fromRGB(255, 244, 228)
	keyLight.Parent = keyHolder
	local rimHolder = localPart("Rim", Vector3.one, CFrame.new(reveal + Vector3.new(0, 8, -14)), folder)
	rimHolder.Transparency = 1
	local rim = Instance.new("PointLight")
	rim.Color = accent
	rim.Range = 12 -- ART-005 : ÷ 1,5
	rim.Brightness = 0
	rim.Parent = rimHolder

	-- ─── Effets d'ambiance par rareté (Suite § 1.1 à 1.4 et 1.6) ───────────
	local function attach(parent: BasePart, position: Vector3?): Attachment
		local a = Instance.new("Attachment")
		if position then
			a.Position = position
		end
		a.Parent = parent
		return a
	end

	-- 1. Porte du tunnel : pièce Neon + SurfaceLight + Beam de lumière vers la pelouse.
	local doorAt = toWorld(RecruitData.POINTS.TunnelExit + TUNNEL_DOOR.offset)
	local doorPart = localPart(
		"TunnelDoor",
		Vector3.new(TUNNEL_DOOR.width * scale, TUNNEL_DOOR.height * scale, TUNNEL_DOOR.depth * scale),
		CFrame.lookAt(doorAt, doorAt + Vector3.new(0, 0, 1)),
		folder
	)
	-- ART-005 : cadre de porte mat sombre (le halo de rareté vient des lumières, pas de la pièce).
	doorPart.Material = Enum.Material.SmoothPlastic
	doorPart.Reflectance = 0
	doorPart.Color = Color3.fromRGB(55, 60, 70)
	doorPart.Transparency = 1
	local doorLight = Instance.new("SurfaceLight")
	doorLight.Face = Enum.NormalId.Front
	doorLight.Angle = 120
	doorLight.Range = 60
	doorLight.Brightness = 0
	doorLight.Color = accent
	doorLight.Parent = doorPart
	local doorTarget =
		localPart("TunnelBeamTarget", Vector3.one, CFrame.new(reveal + Vector3.new(0, 2, 0)), folder)
	doorTarget.Transparency = 1
	local doorBeam = Instance.new("Beam")
	doorBeam.Attachment0 = attach(doorPart)
	doorBeam.Attachment1 = attach(doorTarget)
	doorBeam.Color = ColorSequence.new(accent)
	doorBeam.LightEmission = 1
	doorBeam.FaceCamera = true
	doorBeam.Width0 = 2
	doorBeam.Width1 = 10 * fx.door
	doorBeam.Transparency = NumberSequence.new(1, 1)
	doorBeam.Enabled = false
	doorBeam.Parent = doorPart

	-- 2. Faisceaux mobiles des projecteurs du toit (Beam + SpotLight qui pivotent).
	type Sweep = {
		target: Part,
		lightPart: Part,
		beam: Beam,
		spot: SpotLight,
		position: Vector3,
		direction: Vector3,
		phase: number,
	}
	local sweeps: { Sweep } = {}
	for i, flood in StadiumData.FLOODS do
		if i > 8 then
			break
		end
		local position = StadiumMap.toWorld(frame, flood.position)
		local direction = StadiumMap.direction(flood.direction)
		local originPart = localPart(("SweepOrigin%d"):format(i), Vector3.one, CFrame.new(position), folder)
		originPart.Transparency = 1
		local targetPart =
			localPart(("SweepTarget%d"):format(i), Vector3.one, CFrame.new(position + direction * 70), folder)
		targetPart.Transparency = 1
		local beam = Instance.new("Beam")
		beam.Attachment0 = attach(originPart)
		beam.Attachment1 = attach(targetPart)
		beam.Color = ColorSequence.new(color.white)
		beam.LightEmission = 1
		beam.FaceCamera = true
		beam.Width0 = 1.5
		beam.Width1 = 6
		beam.Transparency = NumberSequence.new(0.55, 1)
		beam.Parent = originPart
		local lightPart = localPart(
			("SweepLight%d"):format(i),
			Vector3.one,
			CFrame.lookAt(position, position + direction * 40),
			folder
		)
		lightPart.Transparency = 1
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Front
		spot.Angle = 22
		spot.Range = 60
		spot.Brightness = 0
		spot.Color = color.white
		spot.Parent = lightPart
		table.insert(sweeps, {
			target = targetPart,
			lightPart = lightPart,
			beam = beam,
			spot = spot,
			position = position,
			direction = direction,
			phase = i * 0.9,
		})
	end

	-- 3. Rayons de lumière dans la brume, sous les projecteurs.
	type MistRay = { target: Part, beam: Beam }
	local mistRays: { MistRay } = {}
	for i, flood in StadiumData.FLOODS do
		if i > 6 then
			break
		end
		local position = StadiumMap.toWorld(frame, flood.position)
		local aim = reveal + Vector3.new((i - 3.5) * 12 * scale, 0, 40 * scale)
		local originPart = localPart(("MistOrigin%d"):format(i), Vector3.one, CFrame.new(position), folder)
		originPart.Transparency = 1
		local targetPart = localPart(("MistTarget%d"):format(i), Vector3.one, CFrame.new(aim), folder)
		targetPart.Transparency = 1
		local beam = Instance.new("Beam")
		beam.Attachment0 = attach(originPart)
		beam.Attachment1 = attach(targetPart)
		beam.Color = ColorSequence.new(Color3.fromRGB(210, 220, 255))
		beam.LightEmission = 0.7
		beam.FaceCamera = true
		beam.Texture = "rbxasset://textures/particles/smoke_main.dds"
		beam.TextureLength = 8
		beam.TextureSpeed = 0.4
		beam.Width0 = 8
		beam.Width1 = 26
		beam.Transparency = NumberSequence.new(0.85, 1)
		beam.Parent = originPart
		table.insert(mistRays, { target = targetPart, beam = beam })
	end

	-- 4. Faisceaux du poste : deux projecteurs qui éclairent le code sur la pelouse.
	local postSpots: { SpotLight } = {}
	for _, dx in { -6, 6 } do
		local holder = localPart(
			"PostLight",
			Vector3.one,
			CFrame.lookAt(decalAt + Vector3.new(dx * scale, 16 * scale, 0), decalAt),
			folder
		)
		holder.Transparency = 1
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Front
		spot.Angle = 35
		spot.Range = 50
		spot.Brightness = 0
		spot.Color = accent
		spot.Parent = holder
		table.insert(postSpots, spot)
	end

	-- 5. Éclair Secret : zigzag de pièces Neon au-dessus du rond central (affiché au marqueur Strike).
	local boltParts: { Part } = {}
	local strikeAt = toWorld(SECRET_FX.strike.at)
	local boltHolder = localPart("BoltHolder", Vector3.one, CFrame.new(strikeAt), folder)
	boltHolder.Transparency = 1
	local boltLight = Instance.new("PointLight")
	boltLight.Color = SECRET_FX.gold
	boltLight.Range = 60
	boltLight.Brightness = 0
	boltLight.Parent = boltHolder
	if secretStory then
		local rng = Random.new(os.time())
		local previous = strikeAt + Vector3.new(0, SECRET_FX.strike.height * scale, 0)
		for i = 1, SECRET_FX.strike.segments do
			local t = i / SECRET_FX.strike.segments
			local nextPoint = strikeAt
				+ Vector3.new(
					rng:NextNumber(-1, 1) * 3,
					(1 - t) * SECRET_FX.strike.height * scale,
					rng:NextNumber(-1, 1) * 3
				)
			local mid = (previous + nextPoint) / 2
			local bolt = localPart(
				("Bolt%d"):format(i),
				Vector3.new(0.35, 0.35, math.max(0.1, (nextPoint - previous).Magnitude)),
				CFrame.lookAt(mid, nextPoint),
				folder
			)
			bolt.Material = Enum.Material.Neon
			bolt.Color = SECRET_FX.gold
			bolt.Transparency = 1
			table.insert(boltParts, bolt)
			previous = nextPoint
		end
	end

	-- 4 bis. Téléphones du public : petites lueurs blanches qui scintillent.
	local crowdEmitters: { ParticleEmitter } = {}
	local crowd = map:FindFirstChild(StadiumMap.CROWD_FOLDER)
	if crowd then
		local parts: { BasePart } = {}
		for _, descendant in crowd:GetDescendants() do
			if descendant:IsA("BasePart") then
				table.insert(parts, descendant)
			end
		end
		local stride = math.max(1, math.floor(#parts / 10))
		for i = 1, #parts, stride do
			local emitter = Instance.new("ParticleEmitter")
			emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			emitter.Color = ColorSequence.new(Color3.new(1, 1, 1))
			emitter.LightEmission = 1
			emitter.Rate = fx.phones
			emitter.Lifetime = NumberRange.new(0.4, 1.2)
			emitter.Speed = NumberRange.new(0, 0.4)
			emitter.SpreadAngle = Vector2.new(180, 180)
			emitter.Size = NumberSequence.new(0.18)
			emitter.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.2),
				NumberSequenceKeypoint.new(1, 1),
			})
			emitter.Parent = parts[i]
			table.insert(crowdEmitters, emitter)
			if #crowdEmitters >= 10 then
				break
			end
		end
	end

	-- 6. Étalonnage : appliqué juste après ZoneLighting.override (voir plus bas).

	-- ─── Interface : bandes cinéma, légendes, PASSER, flash ────────────────
	local gui = Instance.new("ScreenGui")
	gui.Name = "RecruitCinematic"
	gui.DisplayOrder = 45
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = playerGui
	-- Charte Arène (REC-004) : bandeaux penchés + filet de la rareté, éclat blanc en diagonale, légendes en ruban.
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	C.cinemaBars(gui, accent, 1)
	local flashSweep = C.diagonalFlash(gui, 8)
	local captionHolder = Instance.new("Frame")
	captionHolder.Name = "Caption"
	captionHolder.BackgroundTransparency = 1
	captionHolder.AnchorPoint = Vector2.new(0.5, 1)
	captionHolder.Position = UDim2.new(0.5, 0, 0.88, 0)
	captionHolder.Size = UDim2.fromOffset(660, 60)
	captionHolder.ZIndex = 9
	captionHolder.Parent = gui
	local captionScale = Instance.new("UIScale")
	captionScale.Parent = captionHolder
	local function fitCaption()
		local area = gui.AbsoluteSize
		if area.Y > 0 then
			captionScale.Scale = math.min(math.clamp(area.Y / 720, 0.6, 1.5), area.X * 0.9 / 680)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitCaption)
	fitCaption()
	local captionRibbon = C.ribbon(captionHolder, Vector2.new(640, 60), accent, 34)
	local caption = captionRibbon.label
	local captionFrame = captionRibbon.frame
	captionFrame.Position = UDim2.fromOffset(0, 0)
	local captionBase = captionHolder.Position
	-- Voile de « coupures » du glitch Secret (images noires aléatoires).
	local glitchOverlay = Instance.new("Frame")
	glitchOverlay.BorderSizePixel = 0
	glitchOverlay.BackgroundColor3 = Color3.new(0, 0, 0)
	glitchOverlay.BackgroundTransparency = 1
	glitchOverlay.Size = UDim2.fromScale(1, 1)
	glitchOverlay.ZIndex = 10
	glitchOverlay.Parent = gui
	local skipped = false
	local skipSlot = Instance.new("Frame")
	skipSlot.BackgroundTransparency = 1
	skipSlot.AnchorPoint = Vector2.new(1, 1)
	skipSlot.Position = UDim2.new(1, -20, 1, -20)
	skipSlot.Size = UDim2.fromOffset(130, 0)
	skipSlot.AutomaticSize = Enum.AutomaticSize.Y
	skipSlot.ZIndex = 12
	skipSlot.Parent = gui
	local skipButton = C.secondaryButton(skipSlot, "PASSER", 1)
	skipButton.ZIndex = 13
	skipButton.Activated:Connect(function()
		skipped = true
	end)
	local function flashOnce(strength: number)
		flashSweep(strength)
	end
	local function say(text: string)
		captionRibbon.set(text)
		caption.TextTransparency = 1
		TweenService:Create(caption, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
		-- Le ruban glisse depuis la gauche.
		captionFrame.Position = UDim2.fromOffset(-30, 0)
		Theme.tween(captionFrame, Theme.Tween.open, { Position = UDim2.fromOffset(0, 0) })
	end

	setCoreGui(false)
	local hiddenGuis: { ScreenGui } = {}
	for _, other in playerGui:GetChildren() do
		if other:IsA("ScreenGui") and other ~= gui and other.Enabled and other.Name ~= "PackOpening" then
			other.Enabled = false
			table.insert(hiddenGuis, other)
		end
	end
	local restoreLighting, grade = ZoneLighting.override(NIGHT :: any)
	grade.Contrast = 0.25
	grade.Saturation = -0.2
	grade.TintColor = accent:Lerp(color.white, 0.82)
	-- 6. Étalonnage par rareté : Bloom et brume (restaurés par ZoneLighting en fin de cinématique).
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") :: Atmosphere?
	if atmosphere then
		atmosphere.Density = NIGHT.ATMOSPHERE.Density + fx.mist
	end
	local bloomEffect = Lighting:FindFirstChildOfClass("BloomEffect") :: BloomEffect?
	if bloomEffect then
		bloomEffect.Intensity = math.min(0.35, NIGHT.BLOOM.Intensity * fx.bloom)
	end
	local dof = Instance.new("DepthOfFieldEffect")
	dof.FarIntensity = 0.35
	dof.NearIntensity = 0
	dof.InFocusRadius = 12
	dof.Enabled = false
	dof.Parent = game:GetService("Lighting")
	setFloods(0.6, accent)

	-- ─── Lecture ───────────────────────────────────────────────────────────
	local camera = workspace.CurrentCamera
	local fps = RecruitData.FPS
	local step = RecruitData.STEP
	local celebrateKey = rarity :: string
	local celebration = RecruitData.POSES[celebrateKey]
	local done: { [string]: boolean } = {}
	local cardReached = false
	local started = os.clock()
	local doorOn = false
	local doorFrame = markers.Walkout or markers.Club or 0
	local sweepLevel = 0
	local shakeUntil = 0

	local function at(name: string, frameNow: number): boolean
		local f = markers[name]
		if f == nil or done[name] or frameNow < f then
			return false
		end
		done[name] = true
		return true
	end

	local function setSweeps(level: number)
		sweepLevel = level
	end

	local function tintSweeps(tint: Color3)
		for _, sweep in sweeps do
			sweep.beam.Color = ColorSequence.new(tint)
			sweep.spot.Color = tint
		end
		for _, ray in mistRays do
			ray.beam.Color = ColorSequence.new(tint:Lerp(Color3.new(1, 1, 1), 0.4))
		end
	end

	-- Change la couleur d'accent de toute la scène (Secret : rouge Mythique → or après l'éclair).
	local function applyAccent(tint: Color3)
		accent = tint
		rim.Color = tint
		-- La porte reste un métal sombre, légèrement teinté par la rareté (pas de surface émissive).
		doorPart.Color = Color3.fromRGB(55, 60, 70):Lerp(tint, 0.35)
		doorLight.Color = tint
		doorBeam.Color = ColorSequence.new(tint)
		decalLabel.TextColor3 = tint
		for _, emitter in fireworks do
			emitter.Color = ColorSequence.new(tint, color.white)
		end
		for _, spot in postSpots do
			spot.Color = tint
		end
		tintSweeps(tint)
		grade.TintColor = tint:Lerp(color.white, 0.82)
	end

	RunService:BindToRenderStep("RecruitCinematic", Enum.RenderPriority.Camera.Value + 3, function()
		local frameNow = (os.clock() - started) * fps
		local position = math.min(frameNow / step + 1, #samples)
		local index = math.floor(position)
		local nextIndex = math.min(index + 1, #samples)
		local alpha = position - index
		local a, b = samples[index], samples[nextIndex]
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = sampleCFrame(a, 1, origin, scale):Lerp(sampleCFrame(b, 1, origin, scale), alpha)
		camera.FieldOfView = a[8] + (b[8] - a[8]) * alpha
		-- Secousse (éclair Secret).
		if os.clock() < shakeUntil then
			local amp = SECRET_FX.strike.shake
			camera.CFrame = camera.CFrame
				* CFrame.new(math.random() * amp * 2 - amp, math.random() * amp * 2 - amp, 0)
		end

		-- Faisceaux mobiles : pivot lent, intensité selon la rareté et l'instant.
		local now = os.clock()
		for _, sweep in sweeps do
			local angle = math.sin(now * 0.35 + sweep.phase) * 0.22
			local direction = CFrame.Angles(0, angle, 0):VectorToWorldSpace(sweep.direction)
			sweep.target.CFrame = CFrame.new(sweep.position + direction * 70)
			sweep.lightPart.CFrame = CFrame.lookAt(sweep.position, sweep.position + direction * 40)
			sweep.beam.Transparency = NumberSequence.new(0.55 + (1 - sweepLevel) * 0.45, 1)
			sweep.spot.Brightness = 3 * fx.sweep * sweepLevel
		end
		for _, ray in mistRays do
			ray.beam.Transparency = NumberSequence.new(0.85 + (1 - math.min(1, sweepLevel)) * 0.14, 1)
		end

		-- Porte du tunnel : s'allume à la couleur de la rareté juste avant la sortie.
		if not doorOn and frameNow >= doorFrame - 15 then
			doorOn = true
			TweenService:Create(doorPart, TweenInfo.new(0.7), { Transparency = 0.22 }):Play()
			TweenService:Create(doorLight, TweenInfo.new(0.7), { Brightness = 3 * fx.door }):Play()
			doorBeam.Enabled = true
			-- Beam.Transparency (NumberSequence) ne se tweene pas : valeur appliquée directement.
			doorBeam.Transparency = NumberSequence.new(0.2, 1)
		end

		if at("Blackout", frameNow) then
			setFloods(0)
			setSweeps(0)
			grade.Brightness = -0.5
			-- Fin du glitch Secret : on remet l'image et l'étalonnage au propre.
			glitchOverlay.BackgroundTransparency = 1
			captionHolder.Position = captionBase
			captionHolder.Rotation = 0
			caption.TextTransparency = 0
			grade.Contrast = 0.25
			grade.Saturation = -0.2
		end
		if at("Ambience", frameNow) then
			setFloods(0.8, accent)
			setSweeps(1)
			grade.Brightness = 0
		end
		if at("Country_fake", frameNow) then
			-- Fausse piste Secret : le stade laisse croire à un Mythique (tout en rouge).
			setFloods(0.6, SECRET_FX.fakeMythic)
			tifo.Size = Vector3.new(tifoWidth, 0.1, 0.4)
			TweenService:Create(
				tifo,
				TweenInfo.new(1.2, Enum.EasingStyle.Quad),
				{ Size = Vector3.new(tifoWidth, tifoHeight, 0.4) }
			):Play()
			say(if country then "PAYS · " .. country.displayName else "PAYS")
		end
		if at("Country", frameNow) then
			tifo.Size = Vector3.new(tifoWidth, 0.1, 0.4)
			TweenService:Create(
				tifo,
				TweenInfo.new(1.2, Enum.EasingStyle.Quad),
				{ Size = Vector3.new(tifoWidth, tifoHeight, 0.4) }
			):Play()
			say(if country then "PAYS · " .. country.displayName else "PAYS")
			setSweeps(1)
		end
		if at("Position", frameNow) then
			setFloods(0.15, accent)
			setSweeps(0.15)
			for _, spot in postSpots do
				spot.Brightness = 2.2
			end
			decalGui.Enabled = true
			say("POSTE · " .. (ROLE_CODE[def.role] or ""))
		end
		if at("Club", frameNow) then
			setFloods(0.8, accent)
			setSweeps(1)
			tintSweeps(accent)
			for _, g in screen:GetChildren() do
				if g:IsA("SurfaceGui") then
					g.Enabled = true
				end
			end
			TweenService
				:Create(screen, TweenInfo.new(1, Enum.EasingStyle.Quad), { CFrame = CFrame.new(screenLow) })
				:Play()
			for _, e in pyro do
				e.Enabled = true
			end
			task.delay(1.2, function()
				for _, e in pyro do
					e.Enabled = false
				end
			end)
			say("CLUB · " .. def.origin)
		end
		if at("Impact", frameNow) then
			flashOnce(0.7)
			setSweeps(1.6)
		end
		if at("Strike", frameNow) then
			-- Éclair Secret : flash, zigzag Neon sur le rond central, secousse, puis noir et or.
			flashOnce(0.95)
			for _, bolt in boltParts do
				bolt.Transparency = 0
			end
			boltLight.Brightness = 8
			shakeUntil = os.clock() + SECRET_FX.strike.duration
			applyAccent(SECRET_FX.gold)
			setFloods(0.6, SECRET_FX.gold)
			grade.Brightness = 0
			task.delay(SECRET_FX.strike.duration, function()
				for _, bolt in boltParts do
					bolt.Transparency = 1
				end
				boltLight.Brightness = 0
				flashOnce(0.25)
			end)
		end
		if at("Walkout", frameNow) then
			smoke.Enabled = true
			setFloods(0.25, accent)
			setSweeps(0.35)
			for _, spot in postSpots do
				spot.Brightness = 0
			end
			captionRibbon.set("")
		end
		-- Marche du joueur depuis le début de sa célébration.
		local walkFrame = frameNow - shot.celebrate
		if celebration and walkFrame >= 0 then
			if body.parts[1].Parent == nil then
				for _, part in body.parts do
					part.Parent = folder
				end
				dof.Enabled = true
			end
			local pose = math.min(walkFrame / step + 1, #celebration)
			poseBody(body, celebration[math.floor(pose)], origin, scale)
			dof.FocusDistance = (camera.CFrame.Position - body.parts[2].Position).Magnitude
		end
		if at("Reveal", frameNow) then
			smoke.Enabled = false
			keyLight.Brightness = 4
			rim.Brightness = 1.2 -- ART-005 : ÷ 2,5
			setFloods(0.7)
			setSweeps(0.8)
			for _, spot in postSpots do
				spot.Brightness = 0
			end
			flashOnce(0.35)
			say(def.displayName)
		end
		if at("Fireworks", frameNow) then
			for _, e in fireworks do
				e:Emit(120)
			end
		end
		if at("Card", frameNow) then
			cardReached = true
			dof.Enabled = false
			for _, emitter in crowdEmitters do
				emitter.Enabled = false
			end
		end

		-- Glitch Secret (frames Glitch → Blackout) : coupures noires, décalages, aberration au ColorCorrection.
		local glitchStart = markers.Glitch
		local glitchStop = markers.Blackout
		if
			secretStory
			and glitchStart
			and glitchStop
			and frameNow >= glitchStart
			and frameNow < glitchStop
		then
			glitchOverlay.BackgroundTransparency = if math.random() < SECRET_FX.glitch.blackChance
				then 0
				else 1
			local jitter = SECRET_FX.glitch.jitter
			captionHolder.Position = captionBase
				+ UDim2.fromOffset(math.random(-jitter, jitter), math.random(-jitter, jitter))
			captionHolder.Rotation = math.random(-30, 30) / 10
			caption.TextTransparency = math.random() * 0.5
			grade.Contrast = 0.25 + math.random() * SECRET_FX.glitch.contrast
			grade.Saturation = -0.2 + math.random() * SECRET_FX.glitch.saturation
			grade.Brightness = -0.1 + math.random() * 0.5
			setFloods(math.random() * 0.9, SECRET_FX.fakeMythic)
		end
	end)

	while not cardReached and not skipped do
		task.wait()
	end
	skipSlot.Visible = false
	captionRibbon.set("")
	if skipped then
		-- Passé : on saute directement au plan final (joueur en place, lumière sur lui).
		started = os.clock() - (markers.Card or shot.frames) / fps
		keyLight.Brightness = 4
		rim.Brightness = 1.2 -- ART-005 : ÷ 2,5
		smoke.Enabled = false
		decalGui.Enabled = true
		doorPart.Transparency = 0.22
		doorLight.Brightness = 3 * fx.door
		doorBeam.Enabled = true
		doorBeam.Transparency = NumberSequence.new(0.2, 1)
		setSweeps(0.8)
		if secretStory then
			applyAccent(SECRET_FX.gold) -- passé pendant la fausse piste : on rend directement le noir et or
		end
		tintSweeps(accent)
	end

	local finished = false
	return skipped,
		function()
			if finished then
				return
			end
			finished = true
			RunService:UnbindFromRenderStep("RecruitCinematic")
			restoreLighting()
			dof:Destroy()
			setFloods(1)
			for _, f in floods do
				f.light.Color = f.color
			end
			for _, h in hidden do
				h.part.Transparency = h.transparency
			end
			-- Les émetteurs du public sont posés sur les tribunes (hors du dossier de scène).
			for _, emitter in crowdEmitters do
				if emitter.Parent then
					emitter:Destroy()
				end
			end
			folder:Destroy()
			gui:Destroy()
			setCoreGui(true)
			for _, other in hiddenGuis do
				if other.Parent then
					other.Enabled = true
				end
			end
			camera.CameraType = Enum.CameraType.Custom
			camera.FieldOfView = 70
			local character = player.Character
			local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
			if humanoid then
				camera.CameraSubject = humanoid
			end
		end
end

return RecruitCinematic
