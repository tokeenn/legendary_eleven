--!strict
-- Recrutement ×5 : le défilé (docs/design/PROMPTS_BLENDER_RECRUTEMENT.md § 7 bis), au Grand Stade de nuit.
-- 1. Ouverture commune (plan Multi_Open) : vue du tunnel, la porte s'éclaire.
-- 2. Chaque recrue Commun → Épique sort du tunnel à la suite (Multi_Walk décalé vers sa place) : porte à la couleur de
--    sa rareté, bandeau nom / poste / étoiles, puis elle reste à sa place dans la ligne de 5.
-- 3. Avant un Légendaire+ : alerte (Multi_Alert : la porte vacille puis surgit, secousse, projecteurs coupés), puis la
--    grande animation de sa rareté (RecruitCinematic, Normal ou Rapide selon « vu une fois par session ») et sa fiche.
-- 4. Photo d'équipe (Multi_Lineup), puis le récapitulatif (PackOpening).
-- Toucher = recrue suivante ; PASSER = jusqu'à la prochaine grande animation (jamais de Légendaire+ sauté) ;
-- maintenir PASSER 1 s = récapitulatif (les grandes animations restantes sont quand même jouées).
-- Tout est local au joueur. Valeurs visuelles regroupées dans PARADE (en tête), pour être retouchées facilement.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName"))
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RecruitData = require(Shared:WaitForChild("Recruit"):WaitForChild("RecruitData"))
local StadiumMap = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumMap"))
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local Recruitment = require(Shared:WaitForChild("Recruitment"))

local Client = script.Parent.Parent
local ZoneLighting = require(Client:WaitForChild("ZoneLighting"))
local RecruitCinematic = require(script.Parent:WaitForChild("RecruitCinematic"))
local UI = Client:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))

local color = Theme.Color
local font = Theme.Font
local player = Players.LocalPlayer

type Rarity = Rarities.Rarity
export type Result = { playerId: string, rarity: Rarity, uid: string? }

local RecruitParade = {}

-- ─── Réglages visuels (à retoucher avec la nouvelle direction artistique) ──
local PARADE = {
	bigFrom = "Legendary" :: Rarity, -- à partir de cette rareté : alerte + grande animation
	doorBrightness = 4, -- SurfaceLight de la porte au maximum
	doorFlicker = 6, -- vacillements pendant l'alerte (avant Surge)
	shake = 0.35, -- secousse de caméra au surgissement (studs)
	holdToRecap = 1, -- s de pression sur PASSER pour aller au récapitulatif
	floodsWalk = 0.35, -- niveau des projecteurs pendant les sorties
	floodsLineup = 0.9, -- niveau pendant la photo d'équipe
	faceLight = 5, -- projecteur accroché à la caméra : éclaire le visage des recrues
	faceRange = 50,
	faceAngle = 40,
	bannerHold = 1.4, -- s d'affichage du bandeau
	shirtNeutral = Color3.fromRGB(46, 74, 125), -- maillot des recrues sur la ligne (couleur du club à venir)
	night = {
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
	},
}

-- Bouche du tunnel : 8 m × 4 m (assets/blender/stade/build_stade.py l. 314-325) ; lueur posée au repère
-- TunnelDoorGlow de Blender (RecruitData.MULTI.doorGlow). Mètres, repère scène.
local DOOR = { width = 7.8, height = 3.9, depth = 0.3 }

-- Mannequin R6 (mêmes proportions que RecruitCinematic).
local BONE_LENGTH = { 0.4, 0.72, 0.432, 0.684, 0.684, 0.72, 0.72 }
local BONE_SIZE = {
	Vector3.new(1, 1, 1),
	Vector3.new(2.6, 2.6, 1.3),
	Vector3.new(1.5, 1.5, 1.5),
	Vector3.new(1.25, 2.45, 1.25),
	Vector3.new(1.25, 2.45, 1.25),
	Vector3.new(1.25, 2.6, 1.25),
	Vector3.new(1.25, 2.6, 1.25),
}
local SKIN = Color3.fromRGB(214, 166, 126)
local SHORTS = Color3.fromRGB(30, 34, 48)
local ROLE_CODE = { GK = "GB", DF = "DÉF", MF = "MIL", FW = "ATT" }

local function rank(rarity: Rarity): number
	return table.find(Rarities.ORDER, rarity) or 1
end

local function isBig(rarity: Rarity): boolean
	return rank(rarity) >= rank(PARADE.bigFrom)
end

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

type Body = { parts: { BasePart }, offsets: { CFrame } }

local function buildBody(parent: Instance, origin: Vector3, scale: number, shirt: Color3): Body
	local parts, offsets = {}, {}
	for i in RecruitData.BONES do
		local rest = sampleCFrame(RecruitData.REST[i], 1, origin, scale)
		local center = rest.Position + rest.UpVector * (BONE_LENGTH[i] * scale / 2)
		local partRest = CFrame.new(center) * CFrame.Angles(0, math.pi, 0)
		local part = localPart(RecruitData.BONES[i], BONE_SIZE[i], partRest, parent)
		part.Material = Enum.Material.SmoothPlastic
		part.Color = if i == 2 then shirt elseif i >= 6 then SHORTS else SKIN
		part.Transparency = if i == 1 then 1 else 0
		part.CastShadow = true
		parts[i] = part
		offsets[i] = rest:Inverse() * partRest
	end
	return { parts = parts, offsets = offsets }
end

local function poseBody(body: Body, row: { number }, origin: Vector3, scale: number, shift: Vector3)
	for i, part in body.parts do
		part.CFrame = (sampleCFrame(row, (i - 1) * 7 + 1, origin, scale) * body.offsets[i]) + shift
	end
end

-- Joue le défilé des recrues `results` (triées de la moins rare à la plus rare : place 1 → 5).
-- `play(playerGui, results)` joue le défilé puis renvoie `finish()` (rend caméra, éclairage et interface).
function RecruitParade.play(playerGui: PlayerGui, results: { Result }): () -> ()
	local map = StadiumMap.find()
	local frame = if map then StadiumMap.frame(map) else nil
	local multi = RecruitData.MULTI
	if not map or not frame or not multi then
		return function() end
	end
	local origin, scale = frame.origin, frame.scale
	local fps, step = RecruitData.FPS, RecruitData.STEP
	local toWorld = function(p: Vector3): Vector3
		return origin + p * scale
	end
	local sorted = table.clone(results)
	table.sort(sorted, function(a, b)
		return rank(a.rarity) < rank(b.rarity)
	end)

	-- ─── Décor local ───────────────────────────────────────────────────────
	local folder = Instance.new("Folder")
	folder.Name = "RecruitParade"
	folder.Parent = map
	local floods: { { light: SpotLight, brightness: number, color: Color3 } } = {}
	local lights = map:FindFirstChild(StadiumMap.LIGHTS_FOLDER)
	if lights then
		for _, light in lights:GetDescendants() do
			if light:IsA("SpotLight") then
				table.insert(floods, { light = light, brightness = light.Brightness, color = light.Color })
			end
		end
	end
	local function setFloods(level: number, tint: Color3?)
		for _, f in floods do
			f.light.Brightness = f.brightness * level
			f.light.Color = tint or f.color
		end
	end

	local doorAt = toWorld(multi.doorGlow)
	local door = localPart(
		"ParadeDoor",
		Vector3.new(DOOR.width, DOOR.height, DOOR.depth) * scale,
		CFrame.lookAt(doorAt, doorAt + Vector3.new(0, 0, 1)),
		folder
	)
	door.Material = Enum.Material.Neon
	door.Transparency = 1
	local doorLight = Instance.new("SurfaceLight")
	doorLight.Face = Enum.NormalId.Front
	doorLight.Angle = 120
	doorLight.Range = 60
	doorLight.Brightness = 0
	doorLight.Parent = door
	local function setDoor(tint: Color3, level: number)
		door.Color = tint
		door.Transparency = 1 - 0.8 * math.clamp(level, 0, 1)
		doorLight.Color = tint
		doorLight.Brightness = PARADE.doorBrightness * level
	end

	-- Lumière de face sur la ligne.
	local slotCenter = toWorld(multi.slots[3])
	local keyHolder = localPart(
		"LineupKey",
		Vector3.one,
		CFrame.lookAt(slotCenter + Vector3.new(0, 26, 46), slotCenter),
		folder
	)
	keyHolder.Transparency = 1
	local keyLight = Instance.new("SpotLight")
	keyLight.Face = Enum.NormalId.Front
	keyLight.Angle = 45
	keyLight.Range = 60
	keyLight.Brightness = 5
	keyLight.Color = Color3.fromRGB(255, 244, 228)
	keyLight.Parent = keyHolder

	-- Projecteur accroché à la caméra : garantit un visage éclairé pendant les sorties et la photo.
	local faceHolder = localPart("FaceLight", Vector3.one, CFrame.new(), folder)
	faceHolder.Transparency = 1
	local faceLight = Instance.new("SpotLight")
	-- La face « Back » émet vers l'avant de la caméra (la face Front émet derrière).
	faceLight.Face = Enum.NormalId.Back
	faceLight.Angle = PARADE.faceAngle
	faceLight.Range = PARADE.faceRange
	faceLight.Brightness = PARADE.faceLight
	faceLight.Color = Color3.fromRGB(255, 244, 228)
	faceLight.Parent = faceHolder

	-- ─── Interface : bandes cinéma, bandeau, PASSER ────────────────────────
	local gui = Instance.new("ScreenGui")
	gui.Name = "RecruitParade"
	gui.DisplayOrder = 44
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = playerGui
	-- Charte Arène (REC-004) : bandeaux penchés + filet, bandeau de recrue en ruban penché couleur de rareté.
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local setBarsTint = C.cinemaBars(gui, color.cyan, 1)
	local banner = Instance.new("Frame")
	banner.Name = "Banner"
	banner.AnchorPoint = Vector2.new(0, 1)
	banner.Position = UDim2.new(0, 72, 0.86, 0)
	banner.Size = UDim2.fromOffset(520, 104)
	banner.BackgroundTransparency = 1
	banner.Visible = false
	banner.ZIndex = 5
	banner.Parent = gui
	local bannerScale = Instance.new("UIScale")
	bannerScale.Parent = banner
	local function fitBanner()
		local area = gui.AbsoluteSize
		if area.Y > 0 then
			bannerScale.Scale = math.clamp(area.Y / 720, 0.6, 1.5)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitBanner)
	fitBanner()
	local nameRibbon = C.ribbon(banner, Vector2.new(480, 58), color.cyan, 32)
	nameRibbon.label.TextXAlignment = Enum.TextXAlignment.Left
	nameRibbon.label.Position = UDim2.fromOffset(34, 0)
	nameRibbon.label.Size = UDim2.new(1, -44, 1, 0)
	local bannerRole = C.text({ text = "", font = font.ui, size = 16, color = color.white, parent = banner })
	bannerRole.AutomaticSize = Enum.AutomaticSize.None
	bannerRole.Position = UDim2.fromOffset(24, 64)
	bannerRole.Size = UDim2.fromOffset(300, 22)
	bannerRole.TextWrapped = false
	bannerRole.ZIndex = 6
	local starsSlot = Instance.new("Frame")
	starsSlot.BackgroundTransparency = 1
	starsSlot.Position = UDim2.fromOffset(330, 64)
	starsSlot.Size = UDim2.fromOffset(160, 22)
	starsSlot.ZIndex = 6
	starsSlot.Parent = banner

	local function showBanner(result: Result)
		local def = PlayerCatalog.get(result.playerId)
		if not def then
			return
		end
		local glow = Theme.rarityGlow(def.rarity)
		nameRibbon.set(def.displayName, glow)
		setBarsTint(glow)
		bannerRole.Text = ClubName.upper(Recruitment.ROLE_NAME[def.role] or ROLE_CODE[def.role] or "")
			.. " · "
			.. ClubName.upper(def.origin)
		for _, child in starsSlot:GetChildren() do
			child:Destroy()
		end
		C.stars(starsSlot, Theme.RARITY_STARS[def.rarity] or 1, glow, 20)
		banner.Visible = true
		banner.Position = UDim2.new(0, 48, 0.86, 0)
		Theme.tween(banner, Theme.Tween.open, { Position = UDim2.new(0, 72, 0.86, 0) })
	end

	-- Entrées : toucher = suivant ; PASSER = jusqu'à la prochaine grande animation ; maintenir = récapitulatif.
	local advance = false
	local skipToBig = false
	local skipAll = false
	local catcher = Instance.new("TextButton")
	catcher.Size = UDim2.fromScale(1, 1)
	catcher.BackgroundTransparency = 1
	catcher.Text = ""
	catcher.ZIndex = 5
	catcher.Parent = gui
	catcher.Activated:Connect(function()
		advance = true
	end)
	local skipSlot = Instance.new("Frame")
	skipSlot.BackgroundTransparency = 1
	skipSlot.AnchorPoint = Vector2.new(1, 1)
	skipSlot.Position = UDim2.new(1, -20, 1, -20)
	skipSlot.Size = UDim2.fromOffset(150, 0)
	skipSlot.AutomaticSize = Enum.AutomaticSize.Y
	skipSlot.ZIndex = 12
	skipSlot.Parent = gui
	local skipButton = C.secondaryButton(skipSlot, "PASSER", 1)
	skipButton.ZIndex = 13
	local pressedAt: number? = nil
	skipButton.MouseButton1Down:Connect(function()
		pressedAt = os.clock()
	end)
	skipButton.Activated:Connect(function()
		local held = pressedAt and os.clock() - pressedAt >= PARADE.holdToRecap
		pressedAt = nil
		if held then
			skipAll = true
		end
		skipToBig = true
		advance = true
	end)
	-- Maintien sans relâcher : le récapitulatif part au bout d'1 s.
	local holdWatch = RunService.Heartbeat:Connect(function()
		if
			pressedAt
			and os.clock() - pressedAt >= PARADE.holdToRecap
			and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
		then
			skipAll = true
			skipToBig = true
			advance = true
		end
	end)

	setCoreGui(false)
	local hiddenGuis: { ScreenGui } = {}
	for _, other in playerGui:GetChildren() do
		if other:IsA("ScreenGui") and other ~= gui and other.Enabled and other.Name ~= "PackOpening" then
			other.Enabled = false
			table.insert(hiddenGuis, other)
		end
	end
	local restoreLighting = ZoneLighting.override(PARADE.night :: any)
	setFloods(PARADE.floodsWalk)
	local camera = workspace.CurrentCamera

	-- ─── Lecture d'un plan Multi_* ─────────────────────────────────────────
	-- `shift(frameNow)` décale caméra et joueur (vers la place visée) ; `onMarker(name)` aux repères du plan.
	local function playShot(
		key: string,
		shift: (number) -> Vector3,
		onMarker: ((string) -> ())?,
		onFrame: ((number) -> ())?
	)
		local shot = RecruitData.SHOTS[key]
		local samples = RecruitData.CAMERAS[key]
		if not shot or not samples then
			return
		end
		local fired: { [string]: boolean } = {}
		local started = os.clock()
		advance = false
		local done = false
		local shake = 0
		RunService:BindToRenderStep("RecruitParade", Enum.RenderPriority.Camera.Value + 3, function()
			local frameNow = (os.clock() - started) * fps
			local position = math.min(frameNow / step + 1, #samples)
			local index = math.floor(position)
			local nextIndex = math.min(index + 1, #samples)
			local alpha = position - index
			local a, b = samples[index], samples[nextIndex]
			local offset = shift(frameNow) * scale
			local cf = sampleCFrame(a, 1, origin, scale):Lerp(sampleCFrame(b, 1, origin, scale), alpha)
				+ offset
			if shake > 0 then
				cf = cf * CFrame.new((math.random() - 0.5) * shake, (math.random() - 0.5) * shake, 0)
				shake = math.max(0, shake - 0.02)
			end
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = cf
			camera.FieldOfView = a[8] + (b[8] - a[8]) * alpha
			faceHolder.CFrame = camera.CFrame * CFrame.new(0, 0, -1.5)
			for name, f in shot.markers do
				if not fired[name] and frameNow >= f then
					fired[name] = true
					if name == "Surge" then
						shake = PARADE.shake
					end
					if onMarker then
						onMarker(name)
					end
				end
			end
			if onFrame then
				onFrame(frameNow)
			end
			if frameNow >= shot.frames then
				done = true
			end
		end)
		while not done and not advance do
			task.wait()
		end
		RunService:UnbindFromRenderStep("RecruitParade")
	end

	local noShift = function(_f: number): Vector3
		return Vector3.zero
	end

	-- Place d'une recrue sur la ligne : la marche Walk_Multi cadre la place 3, on décale vers la place n.
	local walk = RecruitData.POSES.Multi
	local walkShot = RecruitData.SHOTS.Multi_Walk
	local exitFrame = if walkShot then walkShot.markers.Exit or 10 else 10
	local slotFrame = if walkShot then walkShot.markers.Slot or 55 else 55
	local function slotShift(n: number): Vector3
		local target = multi.slots[n] or multi.slots[multi.walkSlot]
		return Vector3.new(target.X - multi.slots[multi.walkSlot].X, 0, 0)
	end
	local function easedShift(n: number): (number) -> Vector3
		local full = slotShift(n)
		return function(f: number): Vector3
			local t = math.clamp((f - exitFrame) / math.max(1, slotFrame - exitFrame), 0, 1)
			t = t * t * (3 - 2 * t)
			return full * t
		end
	end

	local bodies: { Body } = {}
	local function placeAtSlot(n: number, result: Result)
		local body = bodies[n]
		if not body then
			local def = PlayerCatalog.get(result.playerId)
			body = buildBody(
				folder,
				origin,
				scale,
				if def then Theme.rarityGlow(def.rarity) else PARADE.shirtNeutral
			)
			bodies[n] = body
		end
		if walk then
			poseBody(body, walk[#walk], origin, scale, slotShift(n) * scale)
		end
	end

	-- ─── Déroulé ───────────────────────────────────────────────────────────
	if not skipAll and not skipToBig then
		playShot("Multi_Open", noShift, function(name)
			if name == "DoorGlow" then
				setDoor(color.gold, 0.5)
			end
		end)
	end

	for n, result in sorted do
		local glow = Theme.rarityGlow(result.rarity)
		if isBig(result.rarity) then
			-- Alerte : la porte vacille puis surgit dans la couleur de la rareté, projecteurs coupés.
			skipToBig = false
			if not skipAll then
				playShot("Multi_Alert", noShift, function(name)
					if name == "Alert" then
						setFloods(0)
					elseif name == "Surge" then
						setDoor(glow, 1)
						C.colorSweep(gui, glow, 9) -- bande de la rareté qui balaie l'écran (REC-004)
					end
				end, function(f)
					local surge = RecruitData.SHOTS.Multi_Alert
							and RecruitData.SHOTS.Multi_Alert.markers.Surge
						or 30
					if f < surge then
						local flick = math.floor(f / (surge / PARADE.doorFlicker)) % 2
						setDoor(glow, if flick == 0 then 0.15 else 0.6)
					end
				end)
			end
			-- Grande animation de sa rareté (la cinématique nomme déjà la recrue), puis le défilé reprend.
			gui.Enabled = false
			faceLight.Enabled = false
			local ok, _, finishBig = pcall(RecruitCinematic.play, playerGui, result.playerId)
			if ok and finishBig then
				finishBig()
			end
			faceLight.Enabled = true
			gui.Enabled = true
			setCoreGui(false)
			restoreLighting()
			restoreLighting = ZoneLighting.override(PARADE.night :: any)
			setFloods(PARADE.floodsWalk)
			placeAtSlot(n, result)
		elseif skipAll or skipToBig then
			placeAtSlot(n, result)
		else
			-- Sortie du tunnel vers sa place.
			local def = PlayerCatalog.get(result.playerId)
			local body = buildBody(folder, origin, scale, if def then glow else PARADE.shirtNeutral)
			bodies[n] = body
			local shift = easedShift(n)
			setDoor(glow, 0.9)
			playShot("Multi_Walk", shift, function(name)
				if name == "Banner" then
					showBanner(result)
				elseif name == "Close" then
					setDoor(glow, 0.25)
				end
			end, function(f)
				if walk then
					local pose = walk[math.clamp(math.floor(f / step) + 1, 1, #walk)]
					poseBody(body, pose, origin, scale, shift(f) * scale)
				end
			end)
			banner.Visible = false
			placeAtSlot(n, result)
		end
	end

	-- Photo d'équipe.
	if not skipAll then
		setDoor(color.gold, 0.2)
		setFloods(PARADE.floodsLineup)
		playShot("Multi_Lineup", noShift, nil)
	end

	local finished = false
	return function()
		if finished then
			return
		end
		finished = true
		holdWatch:Disconnect()
		RunService:UnbindFromRenderStep("RecruitParade")
		restoreLighting()
		setFloods(1)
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

-- Pour les tests : la grande animation suit les règles de RecruitCinematic (Normal une fois par session).
RecruitParade.isBig = isBig

return RecruitParade
