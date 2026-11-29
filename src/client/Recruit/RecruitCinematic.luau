--!strict
-- Cinématique de recrutement (Recrutement_Stade.blend) : la révélation d'une recrue au Grand Stade, de nuit.
-- Blender anime la caméra et le joueur ; le code pilote tout le reste aux repères temporels du plan :
--   Pays → tifo avec le drapeau · Poste → code du poste projeté sur la pelouse (projecteurs éteints)
--   Club → l'écran cube descend avec le nom du club, flammes · Walkout → fumée au tunnel, silhouette
--   Reveal → lumière sur le joueur · Card → la fiche (PackOpening) glisse à l'écran · Fireworks, Impact…
-- Version « Normal » la première fois par rareté et par session, « Fast » ensuite ; toujours passable.
-- Tout est local au joueur ; la scène reste affichée derrière la fiche jusqu'à `finish()`.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RecruitData = require(Shared:WaitForChild("Recruit"):WaitForChild("RecruitData"))
local StadiumMap = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumMap"))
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
	BLOOM = { Intensity = 0.6, Size = 28, Threshold = 1.4 },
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

local function surfaceText(part: BasePart, face: Enum.NormalId, text: string, tint: Color3)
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
	surfaceText(decal, Enum.NormalId.Top, ROLE_CODE[def.role] or "", ink)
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
				Color = ColorSequence.new(ink, color.white),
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
	rim.Color = ink
	rim.Range = 18
	rim.Brightness = 0
	rim.Parent = rimHolder

	-- ─── Interface : bandes cinéma, légendes, PASSER, flash ────────────────
	local gui = Instance.new("ScreenGui")
	gui.Name = "RecruitCinematic"
	gui.DisplayOrder = 45
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = playerGui
	for _, top in { true, false } do
		local bar = Instance.new("Frame")
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = Color3.new(0, 0, 0)
		bar.AnchorPoint = Vector2.new(0, if top then 0 else 1)
		bar.Position = UDim2.fromScale(0, if top then 0 else 1)
		bar.Size = UDim2.fromScale(1, 0.08)
		bar.Parent = gui
	end
	local flash = Instance.new("Frame")
	flash.BorderSizePixel = 0
	flash.BackgroundColor3 = color.white
	flash.BackgroundTransparency = 1
	flash.Size = UDim2.fromScale(1, 1)
	flash.ZIndex = 8
	flash.Parent = gui
	local caption = C.text({ text = "", font = font.display, size = 34, color = color.white, parent = gui })
	caption.AnchorPoint = Vector2.new(0.5, 1)
	caption.Position = UDim2.new(0.5, 0, 0.9, 0)
	caption.Size = UDim2.new(0.8, 0, 0, 0)
	caption.TextXAlignment = Enum.TextXAlignment.Center
	caption.TextStrokeTransparency = 0.2
	caption.TextStrokeColor3 = color.ink
	caption.ZIndex = 9
	local skipped = false
	local skipSlot = Instance.new("Frame")
	skipSlot.BackgroundTransparency = 1
	skipSlot.AnchorPoint = Vector2.new(1, 1)
	skipSlot.Position = UDim2.new(1, -20, 1, -20)
	skipSlot.Size = UDim2.fromOffset(130, 0)
	skipSlot.AutomaticSize = Enum.AutomaticSize.Y
	skipSlot.ZIndex = 12
	skipSlot.Parent = gui
	local skipButton = C.button(skipSlot, "PASSER", color.ink, 1)
	skipButton.ZIndex = 13
	skipButton.Activated:Connect(function()
		skipped = true
	end)
	local function flashOnce(strength: number)
		flash.BackgroundTransparency = 1 - strength
		TweenService:Create(flash, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 })
			:Play()
	end
	local function say(text: string)
		caption.Text = text
		caption.TextTransparency = 1
		TweenService:Create(caption, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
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
	local dof = Instance.new("DepthOfFieldEffect")
	dof.FarIntensity = 0.35
	dof.NearIntensity = 0
	dof.InFocusRadius = 12
	dof.Enabled = false
	dof.Parent = game:GetService("Lighting")
	setFloods(0.6, ink)

	-- ─── Lecture ───────────────────────────────────────────────────────────
	local camera = workspace.CurrentCamera
	local fps = RecruitData.FPS
	local step = RecruitData.STEP
	local celebrateKey = rarity :: string
	local celebration = RecruitData.POSES[celebrateKey]
	local done: { [string]: boolean } = {}
	local cardReached = false
	local started = os.clock()

	local function at(name: string, frameNow: number): boolean
		local f = markers[name]
		if f == nil or done[name] or frameNow < f then
			return false
		end
		done[name] = true
		return true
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

		if at("Blackout", frameNow) then
			setFloods(0)
			grade.Brightness = -0.5
		end
		if at("Ambience", frameNow) then
			setFloods(0.8, ink)
			grade.Brightness = 0
		end
		if at("Country", frameNow) then
			tifo.Size = Vector3.new(tifoWidth, 0.1, 0.4)
			TweenService:Create(
				tifo,
				TweenInfo.new(1.2, Enum.EasingStyle.Quad),
				{ Size = Vector3.new(tifoWidth, tifoHeight, 0.4) }
			):Play()
			say(if country then "PAYS · " .. country.displayName else "PAYS")
		end
		if at("Position", frameNow) then
			setFloods(0.15, ink)
			decalGui.Enabled = true
			say("POSTE · " .. (ROLE_CODE[def.role] or ""))
		end
		if at("Club", frameNow) then
			setFloods(0.8, ink)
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
		end
		if at("Walkout", frameNow) then
			smoke.Enabled = true
			setFloods(0.25, ink)
			caption.Text = ""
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
			rim.Brightness = 3
			setFloods(0.7)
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
		end
	end)

	while not cardReached and not skipped do
		task.wait()
	end
	skipSlot.Visible = false
	caption.Text = ""
	if skipped then
		-- Passé : on saute directement au plan final (joueur en place, lumière sur lui).
		started = os.clock() - (markers.Card or shot.frames) / fps
		keyLight.Brightness = 4
		rim.Brightness = 3
		smoke.Enabled = false
		decalGui.Enabled = true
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
